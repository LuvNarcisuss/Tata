import StoreKit
import SwiftUI

@MainActor
final class DiamondWallet: NSObject, ObservableObject, SKPaymentTransactionObserver {
    @Published private(set) var ledger: WalletLedger?
    @Published private(set) var environment: WalletEnvironment?
    @Published private(set) var busy = false
    @Published private(set) var status: String?
    @Published private(set) var needsRetry = false

    private let queue = SKPaymentQueue.default()
    private let receiptRefresh = WalletReceiptRefresh()
    private var observing = false
    private var account: UUID?
    private var file: URL?
    private var sessionID = UUID()
    private var submitted: UUID?
    private var delivering: Set<UUID> = []
    private var finishing: Set<UUID> = []
    private var finishingTokens: [String: UUID] = [:]
    private var removed: Set<UUID> = []
    private var failedDeliveries: Set<UUID> = []
    private var recovering: Set<String> = []
    private var failedRecoveries: Set<String> = []
    private var recovered: [String: WalletTransactionBinding] = [:]
    private var environmentRead = UUID()
    private var reportedIssue: String?

    var balance: Int? {
        guard let ledger else { return nil }
        guard let environment else { return ledger.credits.isEmpty ? 0 : nil }
        return try? ledger.balance(in: environment)
    }

    var activity: [WalletActivity] {
        guard let ledger, let environment else { return [] }
        let credits = ledger.credits.filter { $0.environment == environment }.map {
            WalletActivity(id: $0.token.uuidString, title: "Diamonds added", diamonds: $0.diamonds, date: $0.date)
        }
        let spending = ledger.unlocks.filter { $0.environment == environment }.map {
            WalletActivity(id: $0.templateID, title: $0.title, diamonds: -$0.diamonds, date: $0.date)
        }
        return (credits + spending).sorted { $0.date > $1.date }
    }

    func owns(_ template: DrawingTemplate) -> Bool {
        guard signedIn, let environment, let ledger else { return false }
        return ledger.owns(template, in: environment)
    }

    func templatePriceLabel(_ template: DrawingTemplate) -> String {
        if template.price == 0 { return "Free" }
        return owns(template) ? "Unlocked" : "\(template.price) Diamonds"
    }

    func unlock(_ template: DrawingTemplate, account owner: UUID, confirmedIn: WalletEnvironment) throws -> Int? {
        guard signedIn, account == owner, let environment, var next = ledger else {
            throw Notice("Open your wallet to verify your Diamond balance.")
        }
        guard confirmedIn == environment else { throw Notice("Your wallet changed. Choose the template again.") }
        guard template.price > 0, !next.owns(template, in: environment) else { return nil }
        try next.unlock(template, in: environment)
        let remaining = try next.balance(in: environment)
        try save(next)
        return remaining
    }

    private var signedIn: Bool {
        guard let account, let session = CommunityService.client.auth.currentSession else { return false }
        return session.user.id == account && !session.isExpired && !session.user.isAnonymous
    }

    func observe() {
        guard !observing else { return }
        observing = true
        queue.add(self)
    }

    func open(account: UUID, folder: URL) {
        guard self.account != account else { return }
        reset()
        self.account = account
        file = folder.appendingPathComponent("DiamondWallet.json")
        observe()
        readLedger()
        process(queue.transactions)
    }

    func close(account: UUID) {
        if self.account == account { reset() }
    }

    private func reset() {
        sessionID = UUID()
        environmentRead = UUID()
        receiptRefresh.cancel()
        account = nil
        file = nil
        ledger = nil
        environment = nil
        submitted = nil
        delivering.removeAll()
        finishing.removeAll()
        finishingTokens.removeAll()
        removed.removeAll()
        failedDeliveries.removeAll()
        recovering.removeAll()
        failedRecoveries.removeAll()
        recovered.removeAll()
        reportedIssue = nil
        status = nil
        needsRetry = false
        busy = false
    }

    private func readLedger() {
        guard let file, let account, signedIn else { return }
        do { ledger = try WalletLedger.load(from: file, account: account) }
        catch { report(WalletLedger.readError.message) }
    }

    func refresh(userInitiated: Bool) async {
        guard signedIn else { return }
        reportedIssue = nil
        failedDeliveries.removeAll()
        failedRecoveries.removeAll()
        needsRetry = false
        if ledger == nil { readLedger() }
        process(queue.transactions)
        guard let ledger, !ledger.credits.isEmpty else { return }
        let read = UUID()
        environmentRead = read
        do {
            let proof: WalletProof
            do { proof = try await WalletProof.read() }
            catch {
                guard userInitiated, signedIn, environmentRead == read else { throw error }
                try await receiptRefresh.refresh()
                proof = try await WalletProof.read()
            }
            guard signedIn, environmentRead == read else { return }
            environment = proof.environment
        } catch {
            guard signedIn, environmentRead == read else { return }
            environment = nil
            report("Your wallet balance could not be verified. Refresh to try again.")
        }
    }

    func buy(_ product: SKProduct, tier: WalletTier) {
        guard signedIn else { Alerts.show("Sign in again to make a purchase."); return }
        guard SKPaymentQueue.canMakePayments() else { Alerts.show("Purchases are restricted on this iPhone."); return }
        updateBusy()
        guard !busy, var next = ledger, product.productIdentifier == tier.id,
              product.walletPrice != nil else { return }
        let token = UUID()
        next.pending[token] = tier.id
        do { try save(next) }
        catch { report("Your wallet could not be saved. Try again before purchasing."); return }

        let payment = SKMutablePayment(product: product)
        payment.applicationUsername = token.uuidString
        payment.quantity = 1
        submitted = token
        busy = true
        status = nil
        queue.add(payment)
    }

    private func save(_ next: WalletLedger) throws {
        guard signedIn, let file, next.account == account else { throw CancellationError() }
        try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        ledger = next
    }

    private func token(of transaction: SKPaymentTransaction) -> UUID? {
        transaction.payment.applicationUsername.flatMap(UUID.init(uuidString:)) ??
            transaction.transactionIdentifier.flatMap { recovered[$0]?.token }
    }

    private func owns(_ token: UUID) -> Bool {
        submitted == token || finishing.contains(token) || ledger?.pending[token] != nil ||
            ledger?.credits.contains(where: { $0.token == token }) == true
    }

    private func updateBusy() {
        busy = submitted != nil || !delivering.isEmpty || !finishing.isEmpty || !recovering.isEmpty ||
            queue.transactions.contains { transaction in
                guard let token = token(of: transaction) else { return false }
                return !removed.contains(token) && owns(token)
            }
    }

    private func process(_ transactions: [SKPaymentTransaction]) {
        guard signedIn, let ledger else { return }
        for transaction in transactions {
            let productID = transaction.payment.productIdentifier
            guard let token = token(of: transaction) else {
                if transaction.transactionState == .purchased, let id = transaction.transactionIdentifier,
                   ledger.pending.values.contains(productID) ||
                    ledger.credits.contains(where: { $0.transactionID == id && $0.productID == productID }) {
                    recover(transaction, id: id)
                }
                continue
            }
            guard owns(token), !removed.contains(token),
                  !finishing.contains(token) else { continue }
            guard ledger.pending[token] == productID ||
                    ledger.credits.contains(where: { $0.token == token && $0.productID == productID }) else {
                report(WalletProof.invalid.message)
                continue
            }
            switch transaction.transactionState {
            case .purchasing: break
            case .deferred: status = "Awaiting approval"
            case .failed:
                guard !failedDeliveries.contains(token) else { continue }
                do {
                    if var next = self.ledger, next.pending.removeValue(forKey: token) != nil { try save(next) }
                    let cancelled = (transaction.error as? SKError)?.code == .paymentCancelled
                    status = cancelled ? "Purchase canceled" : nil
                    if !cancelled { Alerts.show("The purchase could not be completed. Try again.") }
                    finish(transaction, token: token)
                } catch {
                    failedDeliveries.insert(token)
                    report("Your wallet could not be saved. Refresh to try again.")
                }
            case .purchased:
                guard !failedDeliveries.contains(token), !delivering.contains(token) else { continue }
                deliver(transaction, token: token)
            case .restored:
                // Consumables have no restorable entitlement.
                finish(transaction, token: token)
            @unknown default: break
            }
        }
        updateBusy()
    }

    private func recover(_ transaction: SKPaymentTransaction, id: String) {
        guard !failedRecoveries.contains(id), recovering.insert(id).inserted else { return }
        let session = sessionID
        let productID = transaction.payment.productIdentifier
        Task {
            do {
                let binding = try await WalletTransactionBinding.recover(id: id, productID: productID)
                guard session == sessionID, signedIn else { return }
                recovering.remove(id)
                recovered[id] = binding
                process([transaction])
            } catch {
                guard session == sessionID, signedIn else { return }
                recovering.remove(id)
                failedRecoveries.insert(id)
                status = "Awaiting delivery"
                report("Your pending purchase could not be matched to a wallet. Refresh to try again.")
                updateBusy()
            }
        }
    }

    private func deliver(_ transaction: SKPaymentTransaction, token: UUID) {
        guard transaction.payment.quantity == 1,
              let id = transaction.transactionIdentifier, !id.isEmpty,
              let tier = WalletTier.catalog.first(where: { $0.id == transaction.payment.productIdentifier }) else {
            failedDeliveries.insert(token)
            report(WalletProof.invalid.message)
            return
        }
        delivering.insert(token)
        let session = sessionID
        Task {
            defer {
                if session == sessionID {
                    delivering.remove(token)
                    updateBusy()
                }
            }
            do {
                let credit: WalletCredit
                do {
                    credit = try await WalletProof.read().credit(transactionID: id, tier: tier, token: token)
                } catch {
                    guard session == sessionID, signedIn else { return }
                    try await receiptRefresh.refresh()
                    credit = try await WalletProof.read().credit(transactionID: id, tier: tier, token: token)
                }
                guard session == sessionID, signedIn, var next = ledger else { return }
                if let binding = recovered[id] {
                    guard binding.token == token, binding.environment == credit.environment else { throw WalletProof.invalid }
                }
                if let prior = next.credits.first(where: { $0.token == token }) {
                    guard prior.transactionID == id, prior.productID == tier.id,
                          prior.environment == credit.environment else { throw WalletProof.invalid }
                    finish(transaction, token: token)
                    return
                }
                try next.record(credit)
                do { try save(next) }
                catch { throw Notice("Your purchase is awaiting delivery. Refresh to save it again.") }
                environmentRead = UUID()
                environment = credit.environment
                status = "\(credit.diamonds.formatted()) Diamonds added"
                finish(transaction, token: token)
            } catch {
                guard session == sessionID, signedIn else { return }
                failedDeliveries.insert(token)
                status = "Awaiting delivery"
                report((error as? Notice)?.message ?? WalletProof.invalid.message)
            }
        }
    }

    private func finish(_ transaction: SKPaymentTransaction, token: UUID) {
        finishing.insert(token)
        if let id = transaction.transactionIdentifier { finishingTokens[id] = token }
        queue.finishTransaction(transaction)
    }

    private func report(_ message: String) {
        needsRetry = true
        guard reportedIssue != message else { return }
        reportedIssue = message
        Alerts.show(message)
    }

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        Task { @MainActor in process(transactions) }
    }

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction]) {
        Task { @MainActor in
            for transaction in transactions {
                let id = transaction.transactionIdentifier
                guard let token = token(of: transaction) ?? id.flatMap({ finishingTokens[$0] }), owns(token) else { continue }
                removed.insert(token)
                finishing.remove(token)
                if token == submitted { submitted = nil }
                if let id {
                    finishingTokens.removeValue(forKey: id)
                    recovered.removeValue(forKey: id)
                }
            }
            updateBusy()
        }
    }
}

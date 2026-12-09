import Foundation
import StoreKit
import TPInAppReceipt

enum WalletEnvironment: String, Codable, CaseIterable {
    case production, sandbox, xcode

    init?(store: AppStore.Environment) {
        switch store {
        case .production: self = .production
        case .sandbox: self = .sandbox
        #if DEBUG
        case .xcode: self = .xcode
        #endif
        default: return nil
        }
    }
}

struct WalletCredit: Identifiable, Codable {
    let token: UUID
    let transactionID: String
    let productID: String
    let environment: WalletEnvironment
    let diamonds: Int
    let date: Date
    var id: UUID { token }
}

struct TemplateUnlock: Codable {
    let templateID: String
    let title: String
    let diamonds: Int
    let environment: WalletEnvironment
    let date: Date
}

struct WalletActivity: Identifiable {
    let id: String
    let title: String
    let diamonds: Int
    let date: Date
}

struct WalletLedger: Codable {
    let account: UUID
    private var version: Int
    var pending: [UUID: String]
    private(set) var credits: [WalletCredit]
    private var templateUnlocks: [TemplateUnlock]?
    var unlocks: [TemplateUnlock] { templateUnlocks ?? [] }

    init(account: UUID) {
        self.account = account
        version = 1
        pending = [:]
        credits = []
    }

    func balance(in environment: WalletEnvironment) throws -> Int {
        let total = try credits.lazy.filter { $0.environment == environment }.reduce(0) { sum, credit in
            let (next, overflow) = sum.addingReportingOverflow(credit.diamonds)
            guard credit.diamonds > 0, !overflow else { throw Self.readError }
            return next
        }
        return try unlocks.lazy.filter { $0.environment == environment }.reduce(total) { remaining, unlock in
            guard unlock.diamonds > 0, remaining >= unlock.diamonds else { throw Self.readError }
            return remaining - unlock.diamonds
        }
    }

    func owns(_ template: DrawingTemplate, in environment: WalletEnvironment) -> Bool {
        unlocks.contains { $0.templateID == template.id && $0.environment == environment }
    }

    mutating func unlock(_ template: DrawingTemplate, in environment: WalletEnvironment) throws {
        guard !owns(template, in: environment), template.price > 0 else { return }
        guard try balance(in: environment) >= template.price else { throw Notice("You need more Diamonds to unlock this template.") }
        templateUnlocks = unlocks + [TemplateUnlock(templateID: template.id, title: template.title,
            diamonds: template.price, environment: environment, date: Date())]
        version = 2
    }

    static func load(from url: URL, account: UUID) throws -> Self {
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return Self(account: account) }
        let ledger = try JSONDecoder().decode(Self.self, from: data)
        let tokens = Set(ledger.credits.map(\.token))
        let validVersion = (ledger.version == 1 && ledger.templateUnlocks == nil) ||
            (ledger.version == 2 && ledger.templateUnlocks != nil)
        guard ledger.account == account, validVersion, tokens.count == ledger.credits.count,
              tokens.isDisjoint(with: ledger.pending.keys) else { throw readError }
        for environment in WalletEnvironment.allCases {
            let templates = ledger.unlocks.filter { $0.environment == environment }.map(\.templateID)
            guard !templates.contains(""), Set(templates).count == templates.count else { throw readError }
            let ids = ledger.credits.filter { $0.environment == environment }.map(\.transactionID)
            guard !ids.contains(""), Set(ids).count == ids.count else { throw readError }
            _ = try ledger.balance(in: environment)
        }
        return ledger
    }

    mutating func record(_ credit: WalletCredit) throws {
        guard pending[credit.token] == credit.productID,
              !credits.contains(where: { $0.environment == credit.environment && $0.transactionID == credit.transactionID }) else {
            throw Notice("This purchase could not be matched to a new wallet entry.")
        }
        credits.append(credit)
        _ = try balance(in: credit.environment)
        pending.removeValue(forKey: credit.token)
    }

    static let readError = Notice("Your wallet could not be read. Try again.")
}

struct WalletProof {
    let receipt: AppReceipt
    let environment: WalletEnvironment

    static func read() async throws -> Self {
        let receipt = try await AppReceipt.local
        guard receipt.hasValidStructure else { throw invalid }
        let environment: WalletEnvironment
        switch receipt.environment {
        case .production: environment = .production
        case .sandbox, .productionSandbox: environment = .sandbox
        #if DEBUG
        case .xcode: environment = .xcode
        #endif
        default: throw invalid
        }
        guard receipt.bundleIdentifier == Bundle.main.bundleIdentifier,
              (await receipt.validate()).isValid else { throw invalid }
        return Self(receipt: receipt, environment: environment)
    }

    func credit(transactionID: String, tier: WalletTier, token: UUID) throws -> WalletCredit {
        let matches = receipt.purchases.filter { $0.transactionIdentifier == transactionID }
        guard matches.count == 1, let purchase = matches.first,
              purchase.productIdentifier == tier.id, purchase.quantity == 1,
              purchase.cancellationDate == nil, purchase.subscriptionExpirationDate == nil,
              purchase.productType == .consumable || purchase.productType == .unknown else { throw Self.invalid }
        // Older app receipts omit the product type. The explicit catalog contains only consumables.
        return WalletCredit(token: token, transactionID: transactionID, productID: tier.id,
                            environment: environment, diamonds: tier.diamonds, date: purchase.purchaseDate)
    }

    static let invalid = Notice("Your purchase could not be verified. Refresh your wallet to try again.")
}

struct WalletTransactionBinding {
    let token: UUID
    let environment: WalletEnvironment

    static func recover(id: String, productID: String) async throws -> Self {
        // StoreKit preserves a UUID applicationUsername as the signed appAccountToken.
        for await result in StoreKit.Transaction.unfinished {
            guard case .verified(let purchase) = result, String(purchase.id) == id else { continue }
            guard purchase.appBundleID == Bundle.main.bundleIdentifier, purchase.productID == productID,
                  purchase.productType == .consumable, purchase.purchasedQuantity == 1,
                  purchase.revocationDate == nil, let environment = WalletEnvironment(store: purchase.environment),
                  let token = purchase.appAccountToken else { throw WalletProof.invalid }
            return Self(token: token, environment: environment)
        }
        throw WalletProof.invalid
    }
}

@MainActor
final class WalletReceiptRefresh: NSObject, SKRequestDelegate {
    private var request: SKReceiptRefreshRequest?
    private var waiters: [CheckedContinuation<Void, Error>] = []
    private var timeout: Task<Void, Never>?

    func refresh() async throws {
        try await withCheckedThrowingContinuation { continuation in
            waiters.append(continuation)
            guard request == nil else { return }
            let current = SKReceiptRefreshRequest()
            request = current
            current.delegate = self
            timeout = Task {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                guard self.request === current else { return }
                end(.failure(WalletProof.invalid), cancelRequest: true)
            }
            current.start()
        }
    }

    func cancel() { end(.failure(CancellationError()), cancelRequest: true) }

    private func end(_ result: Result<Void, Error>, cancelRequest: Bool = false) {
        request?.delegate = nil
        if cancelRequest { request?.cancel() }
        request = nil
        timeout?.cancel()
        timeout = nil
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume(with: result) }
    }

    nonisolated func requestDidFinish(_ request: SKRequest) {
        Task { @MainActor in
            guard request === self.request else { return }
            end(.success(()))
        }
    }

    nonisolated func request(_ request: SKRequest, didFailWithError error: Error) {
        Task { @MainActor in
            guard request === self.request else { return }
            end(.failure(WalletProof.invalid))
        }
    }
}

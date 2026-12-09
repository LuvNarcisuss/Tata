import OSLog
import StoreKit
import SwiftUI

struct WalletTier: Identifiable {
    let id: String
    let diamonds: Int
    let usdCents: Int

    static let catalog = [
        WalletTier(id: "dklyamfqhdzzaxto", diamonds: 400, usdCents: 99),
        WalletTier(id: "lerduponpyottsjm", diamonds: 800, usdCents: 199),
        WalletTier(id: "mfamchzujhofhxzc", diamonds: 2450, usdCents: 499),
        WalletTier(id: "sswgczfcuropsvbh", diamonds: 5150, usdCents: 999),
        WalletTier(id: "gsexvzesijevnrss", diamonds: 10800, usdCents: 1999),
        WalletTier(id: "yzwhxybzsdmahoex", diamonds: 29400, usdCents: 4999),
        WalletTier(id: "wcuqchyoaasrntzn", diamonds: 63700, usdCents: 9999)
    ]

    var referencePrice: String {
        (Decimal(usdCents) / 100).formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }
}

extension SKProduct {
    var walletPrice: String? {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = priceLocale
        return formatter.string(from: price)
    }
}

@MainActor
final class WalletCatalog: NSObject, ObservableObject, SKProductsRequestDelegate {
    enum Phase { case idle, loading, ready, partial, unavailable, failed, timedOut }

    @Published private(set) var products: [String: SKProduct] = [:]
    @Published private(set) var phase: Phase = .idle
    private var request: SKProductsRequest?
    private var timeout: Task<Void, Never>?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Tata", category: "WalletCatalog")

    func load() async {
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
            guard request == nil else { return }
            let request = SKProductsRequest(productIdentifiers: Set(WalletTier.catalog.map(\.id)))
            self.request = request
            products = [:]
            phase = .loading
            request.delegate = self
            timeout = Task {
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                guard self.request === request else { return }
                finish(.timedOut)
            }
            request.start()
        }
    }

    func cancel() { finish(.idle) }

    private func finish(_ next: Phase) {
        let current = request
        request = nil
        current?.delegate = nil
        if next == .idle || next == .timedOut { current?.cancel() }
        timeout?.cancel()
        timeout = nil
        phase = next
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume() }
    }

    nonisolated func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        Task { @MainActor in
            guard request === self.request else { return }
            let ids = Set(WalletTier.catalog.map(\.id))
            for product in response.products where ids.contains(product.productIdentifier) && product.walletPrice != nil {
                products[product.productIdentifier] = product
            }
            if products.count != ids.count {
                let missing = ids.subtracting(products.keys).sorted().joined(separator: ", ")
                let invalid = response.invalidProductIdentifiers.sorted().joined(separator: ", ")
                log.notice("Missing store products: \(missing, privacy: .public). Invalid identifiers: \(invalid, privacy: .public).")
            }
            if products.isEmpty { finish(.unavailable) }
            else { finish(products.count == ids.count ? .ready : .partial) }
        }
    }

    nonisolated func request(_ request: SKRequest, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.request === request else { return }
            let cause = error as NSError
            log.error("Product request failed: \(cause.domain, privacy: .public) (\(cause.code)).")
            finish(.failed)
        }
    }
}

import StoreKit
import SwiftUI

/// Apple consumable identifiers are supplied after the catalog is approved.
struct WalletTier: Identifiable {
    let id: Int
    var productIdentifier: String?
    static let catalog = (1...7).map { WalletTier(id: $0, productIdentifier: nil) }
}

@MainActor
final class WalletCatalog: NSObject, ObservableObject, SKProductsRequestDelegate {
    @Published private(set) var products: [String: SKProduct] = [:]
    private var request: SKProductsRequest?

    func load() {
        request?.cancel()
        let identifiers = Set(WalletTier.catalog.compactMap(\.productIdentifier))
        guard !identifiers.isEmpty else { request = nil; products = [:]; return }
        let request = SKProductsRequest(productIdentifiers: identifiers)
        self.request = request
        request.delegate = self
        request.start()
    }

    nonisolated func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        Task { @MainActor in
            guard request === self.request else { return }
            products = Dictionary(uniqueKeysWithValues: response.products.map { ($0.productIdentifier, $0) })
            self.request = nil
        }
    }

    nonisolated func request(_ request: SKRequest, didFailWithError error: Error) {
        Task { @MainActor in
            guard request === self.request else { return }
            self.request = nil
            Alerts.show("The App Store catalog could not be loaded.")
        }
    }
}

struct WalletView: View {
    @StateObject private var catalog = WalletCatalog()
    var body: some View {
        VStack(spacing: 8) {
            PageHeader(title: "Wallet")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("My wallet").font(.editorial(47))
                    Rule(dark: true)
                    Text("Credit packs").font(.editorial(28))
                    Text("Purchases are currently unavailable.").font(.label(14)).foregroundStyle(Paint.secondary)
                    ForEach(WalletTier.catalog) { tier in
                        let product = tier.productIdentifier.flatMap { catalog.products[$0] }
                        HStack {
                            Text(product?.localizedTitle ?? "Pack \(tier.id)").font(.label(17))
                            Spacer()
                            if let product {
                                Text(product.price, formatter: priceFormatter(for: product))
                            } else {
                                Text("—").accessibilityLabel("Unavailable").foregroundStyle(Paint.secondary)
                            }
                        }.padding(.vertical, 7)
                        Rule()
                    }
                }.padding(20)
            }
        }.paperPage().onAppear { catalog.load() }
    }

    private func priceFormatter(for product: SKProduct) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = product.priceLocale
        return formatter
    }
}

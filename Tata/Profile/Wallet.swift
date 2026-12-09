import StoreKit
import SwiftUI

struct WalletView: View {
    @EnvironmentObject private var wallet: DiamondWallet
    @StateObject private var catalog = WalletCatalog()
    @State private var selection: String?
    @State private var confirmation: SKProduct?
    @State private var showingActivity = false
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 70
    private let horizontalInset: CGFloat = 20

    private var selectedTier: WalletTier? {
        WalletTier.catalog.first { $0.id == selection && catalog.products[$0.id] != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Wallet")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    balanceCard
                    HStack {
                        Text("Diamond packs").font(.editorial(29)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        if catalog.phase == .loading {
                            ProgressView().accessibilityLabel("Loading prices")
                        } else {
                            Button("Refresh") { Task { await reload() } }
                                .font(.label(14)).foregroundStyle(Paint.blue).frame(minHeight: 44)
                        }
                    }
                    VStack(spacing: 9) {
                        ForEach(WalletTier.catalog) { tier in offer(tier) }
                    }
                    .padding(.horizontal, -horizontalInset)
                    Button {
                        showingActivity = true
                    } label: {
                        HStack {
                            Text("Recent activity").font(.label(16))
                            Spacer()
                            Glyph(name: "next", size: 17)
                        }.frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .disabled(wallet.balance == nil)
                }
                .padding(.horizontal, horizontalInset).padding(.vertical, 12)
            }
            .refreshable { await reload() }

            VStack(spacing: 6) {
                Rule()
                if let status = wallet.status {
                    Text(status).font(.label(13)).foregroundStyle(Paint.secondary)
                }
                if wallet.needsRetry {
                    Button("Retry wallet") { Task { await reload() } }
                        .foregroundStyle(Paint.blue).frame(minHeight: 44)
                }
                Pill(title: wallet.busy ? "Purchase pending" : "Buy", enabled: selectedTier != nil && wallet.ledger != nil && !wallet.busy) {
                    if let selectedTier { confirmation = catalog.products[selectedTier.id] }
                }
                .accessibilityIdentifier("wallet.buy")
                .padding(.horizontal, 20).padding(.bottom, 8)
            }.background(Paint.paper)
        }
        .paperPage()
        .task { await reload(userInitiated: false) }
        .onDisappear { catalog.cancel() }
        .onChange(of: catalog.phase) { _, phase in
            switch phase {
            case .ready, .partial:
                if selectedTier == nil {
                    selection = WalletTier.catalog.first { catalog.products[$0.id] != nil }?.id
                }
                if phase == .partial { Alerts.show("Some packs are unavailable. Choose an available pack or refresh prices.") }
            case .unavailable: Alerts.show("The App Store returned no packs. Refresh prices to try again.")
            case .failed: Alerts.show("Prices could not be loaded. Check your connection and refresh.")
            case .timedOut: Alerts.show("The App Store took too long to respond. Refresh prices to try again.")
            case .idle, .loading: break
            }
        }
        .alert("Confirm purchase", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
               presenting: confirmation) { product in
            Button("Buy") {
                guard let tier = selectedTier, catalog.products[tier.id] === product else {
                    Alerts.show("The offer changed. Select a pack again.")
                    return
                }
                wallet.buy(product, tier: tier)
            }
            Button("Cancel", role: .cancel) {}
        } message: { product in
            if let tier = WalletTier.catalog.first(where: { $0.id == product.productIdentifier }), let price = product.walletPrice {
                Text("Buy \(tier.diamonds.formatted()) Diamonds for \(price)?")
            }
        }
        .sheet(isPresented: $showingActivity) {
            VStack(alignment: .leading, spacing: 16) {
                SheetTitle(title: "Recent activity")
                if wallet.activity.isEmpty { EmptyNote(title: "No activity yet.") }
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(wallet.activity) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.title).font(.label(16))
                                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.label(13)).foregroundStyle(Paint.secondary)
                                }
                                Spacer()
                                Text(entry.diamonds.formatted(.number.sign(strategy: .always())))
                                    .font(.label(18)).bold().foregroundStyle(Paint.blue)
                            }
                            Rule()
                        }
                    }
                }
            }
            .padding(20).background(Paint.paper).presentationDragIndicator(.visible)
        }
    }

    private var balanceCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("My Diamonds").font(.label(16))
                Text(wallet.balance?.formatted() ?? "—")
                    .font(.editorial(46)).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("wallet.balance")
                    .accessibilityLabel("Diamond balance")
                    .accessibilityValue(wallet.balance.map { String($0) } ?? "Unavailable")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ArtImage(asset: "poppy-study").frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
        }
        .padding(18).foregroundStyle(.white).background(Paint.blue, in: RoundedRectangle(cornerRadius: 17))
    }

    private func offer(_ tier: WalletTier) -> some View {
        let price = catalog.products[tier.id]?.walletPrice
        let selected = selection == tier.id && price != nil
        return Button { selection = tier.id } label: {
            HStack(spacing: 14) {
                Image(systemName: "diamond.fill")
                    .font(.title3).foregroundStyle(Paint.blue).frame(width: 38, height: 38)
                    .background(Paint.wash, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tier.diamonds.formatted()).font(.editorial(27))
                    Text(price ?? "US price \(tier.referencePrice)").font(.label(14)).foregroundStyle(Paint.secondary)
                }
                Spacer(minLength: 4)
                if selected {
                    Glyph(name: "check", size: 15).foregroundStyle(.white)
                        .frame(width: 25, height: 25).background(Paint.blue, in: Circle())
                } else {
                    Circle().strokeBorder(Paint.rule, lineWidth: 1.3).frame(width: 25, height: 25)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: rowHeight)
            .background(Paint.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Paint.blue : Paint.rule, lineWidth: selected ? 2 : 1) }
            .padding(.horizontal, horizontalInset)
            .contentShape(.interaction, Rectangle())
        }
        .disabled(price == nil || wallet.busy)
        .accessibilityLabel("\(tier.diamonds.formatted()) Diamonds")
        .accessibilityValue(price ?? "Unavailable, US price \(tier.referencePrice)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("wallet.package.\(tier.diamonds)")
    }

    private func reload(userInitiated: Bool = true) async {
        async let prices: Void = catalog.load()
        await wallet.refresh(userInitiated: userInitiated)
        await prices
    }
}

import SwiftUI

struct NewCanvasView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @EnvironmentObject private var wallet: DiamondWallet
    @State private var format = CanvasFormat.portrait
    @State private var stock = Stock.warm
    @State private var template: DrawingTemplate?
    @State private var choosingTemplate = false
    @State private var pendingTemplate: DrawingTemplate?
    @State private var reopenPickerAfterWallet = false
    @State private var remainingAfterUnlock: Int?
    @State private var prompt: TemplatePrompt?

    private enum TemplatePrompt: Identifiable {
        case purchase(DrawingTemplate, UUID, WalletEnvironment, Int)
        case shortfall(DrawingTemplate, Int)
        case unavailable(DrawingTemplate)
        case failure(String)

        var id: String {
            switch self {
            case .purchase(let item, _, _, _): return "purchase-" + item.id
            case .shortfall(let item, _): return "shortfall-" + item.id
            case .unavailable(let item): return "unavailable-" + item.id
            case .failure(let message): return message
            }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "New canvas")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Start a drawing").font(.editorial(39))
                    Rule(dark: true)
                    Button { choosingTemplate = true } label: {
                        HStack(spacing: 14) {
                            if let template, let preview = DrawingTemplate.previews[template.id] {
                                Image(uiImage: preview).resizable().scaledToFit().frame(width: 62, height: 52)
                                    .background(Color(rgb: Stock.warm.hex)).clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Drawing templates").bold()
                                Text(template.map { $0.title + " · " + wallet.templatePriceLabel($0) } ?? "Blank canvas")
                                    .font(.label(14)).foregroundStyle(Paint.secondary)
                                if let template, let remainingAfterUnlock {
                                    Text("\(template.price) Diamonds spent · \(remainingAfterUnlock) remaining")
                                        .font(.label(13)).foregroundStyle(Paint.blue)
                                }
                            }
                            Spacer()
                            Glyph(name: "next", size: 17).foregroundStyle(Paint.blue)
                        }
                        .padding(14).background(Paint.white, in: RoundedRectangle(cornerRadius: 7))
                        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Paint.rule) }
                    }.accessibilityIdentifier("studio.chooseTemplate")
                    Text("Canvas format").bold().padding(.top, 12)
                    HStack(spacing: 8) {
                        ForEach(CanvasFormat.allCases, id: \.self) { option in
                            Button {
                                format = option
                            } label: {
                                VStack(spacing: 8) {
                                    Rectangle().fill(Paint.white)
                                        .overlay { Rectangle().stroke(format == option ? Paint.blue : Paint.secondary) }
                                        .aspectRatio(option.ratio, contentMode: .fit).frame(width: 56, height: 58)
                                    Text(option.rawValue).font(.label(14))
                                    Text(option.notation).font(.meta(9))
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(
                                    format == option ? Paint.wash : Paint.white, in: RoundedRectangle(cornerRadius: 7)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7).strokeBorder(
                                        format == option ? Paint.blue : Paint.rule)
                                }
                            }.accessibilityLabel(option.rawValue).accessibilityAddTraits(format == option ? .isSelected : [])
                        }
                    }
                    Text("Paper").bold().padding(.top, 12)
                    HStack(spacing: 30) {
                        ForEach(Stock.allCases, id: \.self) { paper in
                            Button {
                                stock = paper
                            } label: {
                                VStack {
                                    Circle().fill(Color(rgb: paper.hex)).frame(width: 46, height: 46)
                                        .overlay {
                                            Circle().strokeBorder(
                                                stock == paper ? Paint.blue : Paint.rule,
                                                lineWidth: stock == paper ? 2 : 1)
                                        }
                                        .overlay {
                                            if stock == paper {
                                                Glyph(name: "check", size: 16).foregroundStyle(Paint.blue)
                                            }
                                        }
                                    Text(paper.rawValue)
                                }
                            }.accessibilityAddTraits(stock == paper ? .isSelected : [])
                        }
                    }
                    Rule().padding(.top, 12)
                    HStack {
                        Text("Resolution")
                        Spacer()
                        Text("\(Int(format.pixels.width)) × \(Int(format.pixels.height)) PX").font(.meta())
                    }
                }.padding(20)
            }
            Pill(title: "Create canvas", icon: "plus") {
                if store.perform({ try store.createDrawing(format: format, paper: stock, template: template, wallet: wallet) }) {
                    route.select(.studio)
                }
            }.padding(.horizontal, 20).padding(.bottom, 12)
        }
        .paperPage()
        .task { if wallet.environment == nil { await wallet.refresh(userInitiated: false) } }
        .onAppear {
            if reopenPickerAfterWallet {
                reopenPickerAfterWallet = false
                choosingTemplate = true
            }
        }
        .sheet(isPresented: $choosingTemplate, onDismiss: presentPendingUnlock) {
            TemplatePicker(selected: template) { option in
                if let option, option.price > 0, !wallet.owns(option) {
                    pendingTemplate = option
                } else {
                    apply(option)
                }
                choosingTemplate = false
            }
        }
        .alert(item: $prompt) { prompt in
            switch prompt {
            case .purchase(let item, let owner, let environment, let balance):
                return Alert(title: Text("Unlock \(item.title)?"),
                             message: Text("Spend \(item.price) Diamonds once to use this template on this iPhone. Your balance will be \(balance - item.price) Diamonds."),
                             primaryButton: .default(Text("Spend \(item.price) Diamonds")) {
                                 do {
                                     let remaining = try wallet.unlock(item, account: owner, confirmedIn: environment)
                                     apply(item, remaining: remaining)
                                 } catch {
                                     self.prompt = .failure(error.localizedDescription)
                                 }
                             }, secondaryButton: .cancel { choosingTemplate = true })
            case .shortfall(let item, let balance):
                return walletAlert("More Diamonds needed", "\(item.title) costs \(item.price) Diamonds. Your balance is \(balance). You need \(item.price - balance) more.")
            case .unavailable(let item):
                return walletAlert("Balance unavailable", "\(item.title) costs \(item.price) Diamonds. Open your wallet to verify your balance.")
            case .failure(let message):
                return Alert(title: Text("Template unavailable"), message: Text(message),
                             dismissButton: .default(Text("OK")) { choosingTemplate = true })
            }
        }
    }

    private func presentPendingUnlock() {
        guard let item = pendingTemplate else { return }
        pendingTemplate = nil
        if wallet.owns(item) {
            apply(item)
        } else if DrawingTemplate.previews[item.id] == nil {
            prompt = .failure("This template could not be opened.")
        } else if let balance = wallet.balance, balance < item.price {
            prompt = .shortfall(item, balance)
        } else if let owner = store.service.account, let environment = wallet.environment, let balance = wallet.balance {
            prompt = .purchase(item, owner, environment, balance)
        } else {
            prompt = .unavailable(item)
        }
    }

    private func apply(_ item: DrawingTemplate?, remaining: Int? = nil) {
        if let item, item != template { format = item.format }
        template = item
        remainingAfterUnlock = remaining
    }

    private func walletAlert(_ title: String, _ message: String) -> Alert {
        Alert(title: Text(title), message: Text(message), primaryButton: .default(Text("Open wallet")) {
            reopenPickerAfterWallet = true
            route.open(.wallet)
        }, secondaryButton: .cancel { choosingTemplate = true })
    }
}

struct PublishView: View {
    @EnvironmentObject private var easel: Easel
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var thumbnail: Data?
    private var doc: Drawing { easel.document }

    private func field(_ key: WritableKeyPath<Drawing, String>, limit: Int) -> Binding<String> {
        Binding(
            get: { easel.document[keyPath: key] },
            set: { text in
                easel.edit(history: false) { $0[keyPath: key] = String(text.prefix(limit)) }
            })
    }

    var body: some View {
        VStack(spacing: 8) {
            PageHeader(title: "Publish artwork")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 18) {
                        ArtImage(asset: "", data: thumbnail, fit: true).frame(width: 108, height: 134).clipShape(
                            RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ARTWORK").font(.meta()).foregroundStyle(Paint.secondary)
                            Text(doc.title).font(.editorial(28))
                            Text("\(doc.format.rawValue) canvas · \(doc.format.notation)").font(.label(13))
                                .foregroundStyle(Paint.secondary)
                        }
                    }.padding(.vertical, 9)
                    Rule(dark: true)
                    Text("Title").bold()
                    TextField("Artwork title", text: field(\.title, limit: 120)).inputBox()
                    Text("Caption").bold()
                    VStack(alignment: .trailing) {
                        TextField("Write a caption", text: field(\.caption, limit: 500), axis: .vertical).lineLimit(
                            3...6)
                        Text("\(doc.caption.count) / 500").font(.meta(9)).foregroundStyle(Paint.secondary)
                    }.inputBox()
                    Text("Category").bold()
                    Chips(names: ["Painting", "Manga", "Portraits"], selected: doc.category ?? "Painting") { category in
                        easel.edit(history: false) { $0.category = category }
                    }
                    Text("Medium").bold()
                    Chips(names: ["Gouache", "Graphite", "Watercolor", "Ink"], selected: doc.medium) { value in
                        easel.edit(history: false) { $0.medium = value }
                    }
                    Rule()
                    HStack {
                        Text("Visibility")
                        Spacer()
                        Text("Community").foregroundStyle(Paint.secondary)
                    }
                }.padding(.horizontal, 20).padding(.bottom)
            }.scrollDismissesKeyboard(.interactively)
            Pill(
                title: store.publishing ? "Publishing…" : "Publish artwork",
                icon: "up-right",
                enabled: !store.publishing && easel.hasVisibleArtwork && !doc.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                Task {
                    do {
                        let work = try await store.publish()
                        if route.path.last == .publish { route.path[route.path.count - 1] = .art(work) }
                    } catch { Alerts.show(error.localizedDescription) }
                }
            }.padding(.horizontal, 20).padding(.bottom, 12)
        }.paperPage()
            .disabled(store.publishing)
            .onAppear { thumbnail = doc.preview }
            .onDisappear { if easel.dirty { store.perform { try store.saveDrawing() } } }
    }
}

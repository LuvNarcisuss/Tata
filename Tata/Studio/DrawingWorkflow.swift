import SwiftUI

struct NewCanvasView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var format = CanvasFormat.portrait
    @State private var stock = Stock.warm

    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "New canvas")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Start a drawing").font(.editorial(39))
                    Rule(dark: true)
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
                if store.perform({ try store.createDrawing(format: format, paper: stock) }) {
                    route.select(.studio)
                }
            }.padding(.horizontal, 20).padding(.bottom, 12)
        }.paperPage()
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

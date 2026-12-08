import SwiftUI

private let categories = ["Painting", "Manga", "Portraits"]

private struct PrinterStar: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0..<16 {
            let angle = CGFloat(index) * .pi / 8
            let radius = rect.width * (index.isMultiple(of: 2) ? 0.5 : 0.21)
            let point = CGPoint(x: rect.midX + cos(angle) * radius, y: rect.midY + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct Wordmark: View {
    var body: some View {
        Text("Tata").font(.custom("Baskerville-Bold", size: 71)).tracking(-3.6)
            .fixedSize().overlay(alignment: .topTrailing) {
                PrinterStar().fill(Paint.red).frame(width: 17, height: 17).offset(x: -6, y: 8)
            }.accessibilityLabel("Tata")
    }
}

struct WorkGrid: View {
    let works: [Artwork]
    var compact = false
    var byArtist = false
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible())], alignment: .leading, spacing: 24
        ) {
            ForEach(works) { work in
                Button {
                    route.open(.art(work))
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        ArtImage(asset: work.image, data: work.preview)
                            .aspectRatio(compact ? 171 / 108 : 171 / 180, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Text(work.title).font(.label(15)).fontWeight(.medium)
                        Text(byArtist ? store.artist(work.artist).name : work.medium).font(.label(12)).foregroundStyle(
                            Paint.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.accessibilityIdentifier("artwork." + work.id)
            }
        }
    }
}

struct GalleryView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var filter = "For you"
    private var collection: [Artwork] { store.works.filter { filter == "For you" || $0.category == filter } }
    private var focus: Artwork? { collection.first(where: { $0.id == "red-collar" }) ?? collection.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Wordmark().frame(height: 66)
                    Spacer()
                    IconButton(icon: "search", label: "Search works") { route.open(.discover(filter)) }
                }
                Rule(dark: true)
                Chips(names: ["For you"] + categories, selected: filter) { filter = $0 }
                    .padding(.vertical, 3)
                if let work = focus {
                    ZStack(alignment: .top) {
                        Button {
                            route.open(.art(work))
                        } label: {
                            ArtImage(
                                asset: work.image, data: work.preview,
                                anchor: UnitPoint(x: 0.5, y: work.id == "red-collar" ? 0.35 : 0.5)
                            ).aspectRatio(353 / 276, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }.accessibilityLabel("Open " + work.title)
                        HStack(alignment: .top) {
                            Text("IN FOCUS").font(.meta()).padding(.horizontal, 18).padding(.vertical, 6)
                                .background(Paint.paper, in: RoundedRectangle(cornerRadius: 3)).allowsHitTesting(false)
                            Spacer()
                            IconButton(
                                icon: store.library.saved.contains(work.id) ? "saved" : "bookmark",
                                label: "Save " + work.title, circle: false, fill: Paint.paper
                            ) { store.toggle(work.id, saved: true) }
                        }.padding(10)
                    }
                    Button {
                        route.open(.art(work))
                    } label: {
                        HStack {
                            Text(work.title).font(.editorial(49))
                            Spacer()
                            Glyph(name: "up-right").frame(width: 39, height: 39).overlay {
                                Circle().strokeBorder(Paint.rule)
                            }
                        }
                    }
                    HStack {
                        Portrait(artist: store.artist(work.artist), size: 25)
                        Text(store.artist(work.artist).name).font(.label(13))
                        Spacer()
                        Text(work.medium.uppercased()).font(.meta()).foregroundStyle(Paint.secondary)
                    }.padding(.bottom, 12)
                    Rule(dark: true)
                    HStack {
                        Text("On the easel").font(.editorial(27))
                        Spacer()
                        Button("View all") { route.open(.discover(filter)) }.foregroundStyle(Paint.blue).frame(
                            minHeight: 44)
                    }
                    WorkGrid(works: Array(collection.filter { $0.id != work.id }.prefix(4)), compact: true)
                }
            }.padding(.horizontal, 20).padding(.bottom, 16)
        }.refreshable { do { try await store.refreshCommunity() } catch { Alerts.show(error.localizedDescription) } }.paperPage()
    }
}

struct DiscoverView: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var query = ""
    @State private var filter: String
    init(initial: String) { _filter = State(initialValue: categories.contains(initial) ? initial : "All") }

    private var results: [Artwork] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.works.filter {
            let artist = store.artist($0.artist)
            return (filter == "All" || $0.category == filter)
                && (term.isEmpty
                    || [$0.title, artist.name, "@" + artist.handle, $0.medium].contains {
                        $0.localizedCaseInsensitiveContains(term)
                    })
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            PageHeader(title: "Discover")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SearchBox(hint: "Search works or artists", text: $query)
                    Chips(names: ["All"] + categories, selected: filter) { filter = $0 }
                    Text("Explore works").font(.editorial(27))
                    if results.isEmpty { EmptyNote(title: "No matching works.") } else { WorkGrid(works: results) }
                }.padding(.horizontal, 20).padding(.bottom)
            }.scrollDismissesKeyboard(.interactively)
        }.paperPage()
    }
}

struct ArtworkView: View {
    let work: Artwork
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    private var artist: Artist { store.artist(work.artist) }
    private var saved: Bool { store.library.saved.contains(work.id) }
    private var liked: Bool { store.library.liked.contains(work.id) }
    private var listed: Bool { store.works.contains { $0.id == work.id } }

    @State private var fullImage: Data?
    @State private var total: Int?

    private var shareImage: Image {
        let artwork = (fullImage ?? work.preview).flatMap { UIImage(data: $0) } ?? UIImage(named: work.image)
        return Image(uiImage: artwork ?? UIImage())
    }

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(
                title: work.receipt != nil && work.artist == store.library.profile.id ? "Your artwork" : "Artwork",
                trailingIcon: listed ? (saved ? "saved" : "bookmark") : nil,
                trailingLabel: saved ? "Remove from Saved" : "Save artwork"
            ) { store.toggle(work.id, saved: true) }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ArtImage(asset: work.image, data: fullImage ?? work.preview, fit: work.sourceDrawing != nil || work.remoteImage != nil)
                        .aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6))
                    Text(work.title).font(.editorial(50))
                    Text(work.medium.uppercased() + " ON PAPER").font(.meta()).foregroundStyle(Paint.secondary)
                    HStack {
                        Button { route.open(.artist(artist.id)) } label: {
                            HStack {
                                Portrait(artist: artist)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(artist.name).bold()
                                    Text("@" + artist.handle).font(.label(12)).foregroundStyle(Paint.secondary)
                                }
                            }
                        }
                        Spacer()
                        if listed { CommunityMenu(kind: "work", subject: work.id, author: artist.id) }
                        if store.canSend(to: artist.id) {
                            IconButton(icon: "comment", label: "Message " + artist.name) {
                                route.open(.chat(artist.id))
                            }
                        }
                    }.padding(.vertical, 9)
                    Rule()
                    Text(work.caption).font(.label(15)).lineSpacing(5).padding(.vertical, 6)
                }.padding(.horizontal, 20)
            }
            VStack(spacing: 8) {
                Rule()
                if work.receipt != nil && work.artist == store.library.profile.id {
                    HStack {
                        Label("Published to the community", systemImage: "checkmark").foregroundStyle(Paint.blue)
                        Spacer()
                        shareButton
                    }.padding(.horizontal, 14).background(Paint.wash)
                } else {
                    HStack(spacing: 20) {
                        if listed {
                            Button {
                                store.toggle(work.id, saved: false)
                            } label: {
                                HStack {
                                    Glyph(name: liked ? "heart-filled" : "heart")
                                    Text(total.map(String.init) ?? (liked ? "Liked" : "Like"))
                                }
                            }.frame(minHeight: 44)
                            Button {
                                store.toggle(work.id, saved: true)
                            } label: {
                                HStack {
                                    Glyph(name: saved ? "saved" : "bookmark")
                                    Text(saved ? "Saved" : "Save")
                                }
                            }.frame(minHeight: 44)
                        }
                        Spacer()
                        shareButton
                    }
                }
            }.padding(.horizontal, 20).padding(.bottom, 6)
        }.paperPage()
            .task(id: work.artist) { try? await store.refreshMessageRelationship(with: work.artist) }
            .task(id: liked) {
                guard listed else { return }
                do { total = try await store.service.likeCount(work.id) } catch { total = nil }
            }
            .task(id: work.id) {
                guard let path = work.remoteImage else { return }
                do { fullImage = try await store.service.fullImage(path) }
                catch is CancellationError {}
                catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
            }
    }

    private var shareButton: some View {
        ShareLink(item: shareImage, preview: SharePreview(work.title, image: shareImage)) {
            Glyph(name: "share").frame(width: 44, height: 44)
        }.accessibilityLabel("Share artwork")
    }
}

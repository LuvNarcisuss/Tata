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
    var films: [Film] = []
    var compact = false
    var byArtist = false
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation

    private enum Item: Identifiable {
        case work(Artwork)
        case film(Film)

        var id: String {
            switch self {
            case .work(let work): return "artwork." + work.id
            case .film(let film): return "profile.film." + film.id
            }
        }

        var publishedAt: Date? {
            switch self {
            case .work(let work): return work.publishedAt
            case .film(let film): return film.publishedAt
            }
        }
    }

    private var items: [Item] {
        let drawings = works.map(Item.work)
        guard !films.isEmpty else { return drawings }
        return (drawings + films.map(Item.film)).sorted {
            if $0.publishedAt == $1.publishedAt { return $0.id < $1.id }
            return ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }
    }

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible())], alignment: .leading, spacing: 24
        ) {
            ForEach(items) { item in
                Group {
                    switch item {
                    case .work(let work):
                        Button { route.open(.art(work)) } label: {
                            tile(work.title, subtitle: byArtist ? store.artist(work.artist).name : work.medium,
                                 asset: work.image, preview: work.preview)
                        }
                    case .film(let film):
                        Button {
                            route.filmID = film.id
                            route.select(.films)
                        } label: {
                            tile(film.title, subtitle: "Process film", asset: film.poster,
                                 preview: film.thumbnail, film: true)
                        }
                    }
                }.accessibilityIdentifier(item.id)
            }
        }
    }

    private func tile(_ title: String, subtitle: String, asset: String, preview: Data?, film: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ArtImage(asset: asset, data: preview)
                .aspectRatio(compact ? 171 / 108 : 171 / 180, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    if film {
                        Image(systemName: "film").font(.caption.bold()).foregroundStyle(.white)
                            .padding(6).background(.black.opacity(0.7), in: Circle()).padding(6)
                            .accessibilityHidden(true)
                    }
                }
            Text(title).font(.label(15)).fontWeight(.medium)
            Text(subtitle).font(.label(12)).foregroundStyle(Paint.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

struct GalleryView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var filter = "For you"
    private var collection: [Artwork] { store.works.filter { filter == "For you" || $0.category == filter } }
    private var focus: Artwork? {
        collection.first { $0.receipt != nil } ?? collection.first { $0.id == "red-collar" } ?? collection.first
    }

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
                                .contentShape(Rectangle())
                        }.accessibilityLabel("Open " + work.title)
                        HStack(alignment: .top) {
                            Text("IN FOCUS").font(.meta()).padding(.horizontal, 18).padding(.vertical, 6)
                                .background(Paint.paper, in: RoundedRectangle(cornerRadius: 3)).allowsHitTesting(false)
                            Spacer()
                            IconButton(
                                icon: store.library.saved.contains(work.id) ? "saved" : "bookmark",
                                label: (store.library.saved.contains(work.id) ? "Unsave " : "Save ") + work.title,
                                circle: false, fill: Paint.paper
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
    private var discussion: [CommunityComment] { store.comments(for: work.id) }

    @State private var fullImage: Data?
    @Environment(\.scenePhase) private var phase

    private var shareImage: Image {
        let artwork = (fullImage ?? work.preview).flatMap { UIImage(data: $0) } ?? UIImage(named: work.image)
        return Image(uiImage: artwork ?? UIImage())
    }

    var body: some View {
        ScrollViewReader { reader in
            let scrollToComments = { withAnimation { reader.scrollTo(work.id, anchor: .top) } }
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
                        if work.receipt != nil && work.artist == store.library.profile.id {
                            Label("Published to the community", systemImage: "checkmark").font(.label(13)).foregroundStyle(Paint.blue)
                        }
                        Rule()
                        Text(work.caption).font(.label(15)).lineSpacing(5).padding(.vertical, 6)
                        if listed {
                            Rule()
                            CommentsView(itemID: work.id, placement: .artwork(scrollToComposer: scrollToComments))
                                .id(work.id)
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 12)
                }
                .accessibilityIdentifier("artwork.detail.scroll")
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await refreshDiscussion() }
                VStack(spacing: 8) {
                    Rule()
                    HStack(spacing: 12) {
                        if listed {
                            ReactionButton(icon: liked ? "heart-filled" : "heart", count: store.reactions[work.id]?.likes,
                                           label: liked ? "Unlike artwork" : "Like artwork") {
                                store.toggle(work.id, saved: false)
                            }
                            .accessibilityAddTraits(liked ? .isSelected : [])
                            .disabled(store.savingReactions.contains(work.id))
                            ReactionButton(icon: "comment", count: discussion.count, label: "Artwork comments", action: scrollToComments)
                            ReactionButton(icon: saved ? "saved" : "bookmark", count: store.reactions[work.id]?.saves,
                                           label: saved ? "Unsave artwork" : "Bookmark artwork") {
                                store.toggle(work.id, saved: true)
                            }
                            .accessibilityAddTraits(saved ? .isSelected : [])
                            .disabled(store.savingReactions.contains(work.id))
                        }
                        Spacer(minLength: 0)
                        shareButton
                    }
                }.padding(.horizontal, 20).padding(.bottom, 6)
            }
        }.paperPage()
            .task(id: work.artist) { try? await store.refreshMessageRelationship(with: work.artist) }
            .task(id: listed && phase == .active ? work.id : nil) {
                if phase == .active { await refreshDiscussion() }
            }
            .task(id: work.id) {
                guard let path = work.remoteImage else { return }
                do { fullImage = try await store.service.fullImage(path) }
                catch is CancellationError {}
                catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
            }
    }

    private func refreshDiscussion() async {
        guard listed else { return }
        do { try await store.refreshInteractions(for: work.id) }
        catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
    }

    private var shareButton: some View {
        ShareLink(item: shareImage, preview: SharePreview(work.title, image: shareImage)) {
            Glyph(name: "share").frame(width: 44, height: 44)
        }.accessibilityLabel("Share artwork")
    }
}

import SwiftUI
import UniformTypeIdentifiers

struct FilmsView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @Environment(\.scenePhase) private var phase
    @StateObject private var playback = FilmPlayback()
    @State private var comments: Film?
    @State private var blockedFromComments = false
    @State private var picker = false
    @State private var importing = false
    @State private var searching = false
    @State private var searchSelection: String?
    @State private var rotation = 0
    @State private var playAttempt = 0
    @State private var failedFilmID: String?
    @State private var publishingFilm: Film?
    @State private var activity: FilmActivity?
    @State private var preparingShare = false
    private var orderedFilms: [Film] {
        let films = store.films
        guard !films.isEmpty else { return [] }
        let pivot = rotation % films.count
        return Array(films[pivot...]) + Array(films[..<pivot])
    }
    private var selected: Film? { store.films.first { $0.id == route.filmID } }
    private var hasPresentation: Bool {
        picker || searching || comments != nil || publishingFilm != nil || activity != nil
    }

    private func pager(size: CGSize, topInset: CGFloat) -> some View {
        let films = orderedFilms
        let index = films.firstIndex { $0.id == route.filmID } ?? 0
        return FilmPager(filmCount: films.count, selection: index, didSelect: { page in
            guard !hasPresentation, films.indices.contains(page) else { return }
            route.filmID = films[page].id
        }, refresh: refreshFeed) {
            VStack(spacing: 0) {
                if films.isEmpty {
                    VStack(spacing: 16) {
                        Text("No films to show.").font(.editorial(32))
                        Button("Import a film") { picker = true }.disabled(importing)
                    }.frame(width: size.width, height: size.height)
                }
                ForEach(Array(films.enumerated()), id: \.element.id) { offset, film in
                    // Every scroll destination has a stable frame, including distant search results.
                    Color.clear.frame(width: size.width, height: size.height)
                        .overlay {
                            if abs(index - offset) <= 1 { page(film, topInset: topInset) }
                        }
                        .clipped().accessibilityHidden(film.id != route.filmID)
                        .allowsHitTesting(film.id == route.filmID)
                }
                if films.count > 1, let first = films.first {
                    Color.clear.frame(width: size.width, height: size.height)
                        .overlay {
                            if index == films.count - 1 { page(first, topInset: topInset, isLoopPreview: true) }
                        }.clipped()
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            .environmentObject(store).environmentObject(route)
            .font(.label()).buttonStyle(.plain).tint(Paint.blue)
            .foregroundStyle(.white).background(Paint.film)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: store.films.map(\.id)) { old, ids in
            if !ids.contains(route.filmID ?? "") || (old == [Film.coast.id] && route.filmID == Film.coast.id) {
                route.filmID = ids.first
            }
        }
    }

    private func refreshFeed() async {
        do {
            try await store.refreshCommunity()
            let films = orderedFilms
            if films.count > 1, let current = films.firstIndex(where: { $0.id == route.filmID }) {
                let next = films[(current + 1) % films.count].id
                rotation = store.films.firstIndex(where: { $0.id == next }) ?? 0
                route.filmID = next
            }
        } catch { Alerts.show(error.localizedDescription) }
    }

    private var playingFeed: some View {
        GeometryReader { safe in
            GeometryReader { viewport in
                pager(size: viewport.size, topInset: safe.safeAreaInsets.top)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .task(id: (selected?.id ?? "") + "/" + String(playAttempt)) {
            syncSuspension()
            playback.clear()
            failedFilmID = nil
            guard let film = selected else { return }
            do {
                let source = try await store.playableSource(for: film)
                guard !Task.isCancelled, selected?.id == film.id else { return }
                await playback.load(source, for: film.id)
            }
            catch {
                if !Task.isCancelled { failedFilmID = film.id; Alerts.show(error.localizedDescription) }
            }
        }
        .onChange(of: phase) { _, _ in syncSuspension() }
        .onChange(of: comments?.id) { _, _ in syncSuspension() }
        .onChange(of: picker) { _, _ in syncSuspension() }
        .onChange(of: searching) { _, _ in syncSuspension() }
        .task(id: phase == .active ? route.filmID : nil) {
            if phase == .active, let film = selected, film.filename == nil {
                try? await store.refreshInteractions(for: film.id)
            }
        }
        .onAppear {
            if route.filmID == nil { route.filmID = store.films.first?.id }
        }
        .onDisappear { playback.clear() }
    }

    var body: some View {
        playingFeed
        .sheet(isPresented: $searching, onDismiss: {
            if let searchSelection, store.films.contains(where: { $0.id == searchSelection }) {
                route.filmID = searchSelection
            }
            searchSelection = nil
        }) {
            FilmSearchView { film in
                searchSelection = film.id
                searching = false
            }
            .preferredColorScheme(.light)
            .presentationBackground(Paint.paper)
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $comments, onDismiss: {
            if blockedFromComments {
                blockedFromComments = false
                route.moderationReceipt = .blocked
            }
        }) { film in
            CommentsView(itemID: film.id, privateFilm: film.filename != nil, onBlocked: {
                if comments != nil && route.tab == .films {
                    blockedFromComments = true
                    comments = nil
                } else {
                    route.moderationReceipt = .blocked
                }
            }).preferredColorScheme(.light).presentationDetents([.fraction(0.62), .large])
                .presentationBackground(Paint.paper).presentationDragIndicator(.visible)
        }
        .sheet(item: $publishingFilm) { film in
            FilmPublicationView(film: film) { route.filmID = film.id.lowercased() }
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $activity) { item in
            item.presentationDetents([.medium, .large])
        }
        .onChange(of: publishingFilm?.id) { _, _ in syncSuspension() }
        .onChange(of: activity?.id) { _, _ in syncSuspension() }
        .fileImporter(isPresented: $picker, allowedContentTypes: [.movie]) { result in
            switch result {
            case .success(let url):
                Task {
                    importing = true
                    defer { importing = false }
                    do {
                        let film = try await store.importFilm(url)
                        route.filmID = film.id
                    } catch { Alerts.show(error.localizedDescription) }
                }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { Alerts.show(error.localizedDescription) }
            }
        }
    }

    private func syncSuspension() { playback.suspend(phase != .active || hasPresentation) }

    private func page(_ film: Film, topInset: CGFloat, isLoopPreview: Bool = false) -> some View {
        let current = !isLoopPreview && selected?.id == film.id
        let playable = current && playback.readyFilmID == film.id
        let artist = store.artist(film.author)
        let reaction = store.reactions[film.id]
        let liked = store.library.liked.contains(film.id)
        let saved = store.library.saved.contains(film.id)
        let likes = reaction?.likes ?? (film.filename != nil ? (liked ? 1 : 0) : nil)
        let saves = reaction?.saves ?? (film.filename != nil ? (saved ? 1 : 0) : nil)
        let discussion = store.comments(for: film.id, localOnly: film.filename != nil)
        return ZStack {
            ArtImage(asset: film.poster, data: film.thumbnail)
            if playable { FilmSurface(player: playback.player).allowsHitTesting(false) }
            if playable {
                Color.clear.contentShape(Rectangle()).onTapGesture { playback.toggle() }
                    .accessibilityHidden(true)
            }
            VStack(spacing: 0) {
                Image("film-scrim-top").resizable().frame(height: 165 + topInset)
                Spacer(minLength: 0)
                Image("film-scrim-bottom").resizable().frame(maxHeight: 355)
            }.allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 2) {
                    Text("Process films").font(.editorial(42)).lineLimit(1).minimumScaleFactor(0.65)
                    Spacer(minLength: 2)
                    if playable {
                        IconButton(
                            icon: playback.muted ? "muted" : "sound", label: playback.muted ? "Unmute" : "Mute",
                            circle: false, color: .white, fill: Paint.film.opacity(0.85)
                        ) { playback.muted.toggle() }
                    }
                    IconButton(
                        icon: "plus", label: "Import a process film", circle: false,
                        color: .white, fill: Paint.film.opacity(0.85)
                    ) { picker = true }.disabled(importing)
                    IconButton(
                        icon: "search", label: "Search films", circle: false,
                        color: .white, fill: Paint.film.opacity(0.85)
                    ) { searching = true }
                }
                Rectangle().fill(.white.opacity(0.7)).frame(height: 1)
                Spacer()
                HStack(alignment: .bottom, spacing: 6) {
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            route.open(.artist(film.author))
                        } label: {
                            HStack(spacing: 8) {
                                Portrait(artist: artist, size: 32)
                                Text(artist.name).bold()
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.accessibilityLabel("View " + artist.name + "'s profile")
                        Text(film.title).font(.editorial(24)).lineLimit(2)
                            .accessibilityIdentifier("film.title")
                        if !film.caption.isEmpty {
                            Text(film.caption).font(.label(13)).lineLimit(3)
                                .accessibilityIdentifier("film.caption")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 8) {
                        ReactionButton(icon: liked ? "heart-filled" : "heart", count: likes,
                                       label: liked ? "Unlike film" : "Like film", onFilm: true) { store.toggle(film.id, saved: false) }
                            .accessibilityAddTraits(liked ? .isSelected : [])
                            .disabled(store.savingReactions.contains(film.id))
                        ReactionButton(icon: "comment", count: discussion.count, label: "Comments", onFilm: true) { comments = film }
                        ReactionButton(icon: saved ? "saved" : "bookmark", count: saves,
                                       label: saved ? "Remove saved film" : "Save film", onFilm: true) { store.toggle(film.id, saved: true) }
                            .accessibilityAddTraits(saved ? .isSelected : [])
                            .disabled(store.savingReactions.contains(film.id))
                        Button {
                            Task { await share(film) }
                        } label: {
                            Glyph(name: "share").frame(width: 44, height: 44).contentShape(Rectangle())
                        }.accessibilityLabel("Share film").disabled(preparingShare)
                        if film.filename != nil {
                            Button("Publish") { publishingFilm = film }.font(.label(12))
                        } else {
                            CommunityMenu(kind: "film", subject: film.id, author: film.author)
                                .accessibilityIdentifier("film.more." + film.id)
                        }
                    }
                }
                if playable {
                    HStack {
                        IconButton(
                            icon: playback.playing ? "pause" : "play", label: playback.playing ? "Pause" : "Play",
                            circle: false, color: .white
                        ) { playback.toggle() }
                        Text(clock(playback.elapsed) + " / " + clock(playback.duration)).font(.meta())
                        Slider(
                            value: Binding(get: { playback.elapsed }, set: { playback.seek($0) }),
                            in: 0...max(0.1, playback.duration)
                        )
                        .tint(.white).accessibilityLabel("Film progress")
                    }
                } else {
                    HStack {
                        Text(
                            current && (playback.unavailable || failedFilmID == film.id)
                                ? "Video unavailable"
                                : (film.objectPath == nil && store.source(for: film) == nil ? "Poster only" : "Opening film…")
                        ).font(.meta())
                        Spacer()
                        if current && (playback.unavailable || failedFilmID == film.id) {
                            Button("Retry playback") { playAttempt += 1 }.font(.label(13)).frame(minHeight: 44)
                        } else if film.objectPath == nil {
                            Button(importing ? "Importing…" : "Import a film") { picker = true }
                                .font(.label(13)).disabled(importing).frame(minHeight: 44)
                        }
                    }
                }
            }.padding(.horizontal, 20).padding(.top, topInset + 8).padding(.bottom, 14)
        }
    }

    private func share(_ film: Film) async {
        guard !preparingShare else { return }
        preparingShare = true
        defer { preparingShare = false }
        do {
            let local = try await store.playableSource(for: film)
            guard selected?.id == film.id, route.tab == .films, route.path.isEmpty, !hasPresentation,
                  store.visible(film.author, film.id) else { return }
            if let local, FileManager.default.fileExists(atPath: local.path) {
                activity = FilmActivity(item: local)
            } else if let poster = film.thumbnail.flatMap({ UIImage(data: $0) }) ?? UIImage(named: film.poster) {
                activity = FilmActivity(item: poster)
            } else { throw Notice("There is no media to share.") }
        } catch { Alerts.show(error.localizedDescription) }
    }

    private func clock(_ seconds: Double) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }
}

// The film route changes after a user's page gesture. Keyboard and sheet layouts only realign the viewport.
private struct FilmPager<Pages: View>: UIViewControllerRepresentable {
    let filmCount: Int
    let selection: Int
    let didSelect: (Int) -> Void
    let refresh: () async -> Void
    @ViewBuilder let pages: () -> Pages

    func makeUIViewController(context: Context) -> FilmPagerController<Pages> {
        FilmPagerController(self)
    }

    func updateUIViewController(_ controller: FilmPagerController<Pages>, context: Context) {
        controller.update(self)
    }
}

private final class FilmPagingScrollView: UIScrollView {
    var advance: ((Int) -> Bool)?

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        switch direction {
        case .down, .next: return advance?(1) ?? false
        case .up, .previous: return advance?(-1) ?? false
        default: return super.accessibilityScroll(direction)
        }
    }
}

private final class FilmPagerController<Pages: View>: UIViewController, UIScrollViewDelegate {
    private var pager: FilmPager<Pages>
    private let scroll = FilmPagingScrollView()
    private let host: UIHostingController<Pages>
    private var page: Int
    private var swiping = false

    init(_ pager: FilmPager<Pages>) {
        self.pager = pager
        page = pager.selection
        host = UIHostingController(rootView: pager.pages())
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    override func loadView() { view = scroll }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.accessibilityIdentifier = "films.pager"
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.isPagingEnabled = true
        scroll.alwaysBounceVertical = true
        scroll.showsVerticalScrollIndicator = false
        scroll.scrollsToTop = false
        scroll.delegate = self
        scroll.advance = { [weak self] step in
            guard let self, pager.filmCount > 1 else { return false }
            select((page + step + pager.filmCount) % pager.filmCount)
            UIAccessibility.post(notification: .pageScrolled, argument: nil)
            return true
        }
        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.pager.refresh()
                self.scroll.refreshControl?.endRefreshing()
                self.view.setNeedsLayout()
            }
        }, for: .valueChanged)
        scroll.refreshControl = refresh

        addChild(host)
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        scroll.addSubview(host.view)
        host.didMove(toParent: self)
    }

    func update(_ newPager: FilmPager<Pages>) {
        if pager.filmCount != newPager.filmCount || pager.selection != newPager.selection {
            swiping = false
            page = newPager.selection
            view.setNeedsLayout()
        }
        pager = newPager
        host.rootView = newPager.pages()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = scroll.bounds.size
        let slots = max(1, pager.filmCount + (pager.filmCount > 1 ? 1 : 0))
        let content = CGSize(width: size.width, height: CGFloat(slots) * size.height)
        host.view.frame = CGRect(origin: .zero, size: content)
        if scroll.contentSize != content { scroll.contentSize = content }
        alignPage()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { swiping = true }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { finishSwipe() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { finishSwipe() }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { alignPage() }

    private func finishSwipe() {
        guard swiping else { return }
        swiping = false
        guard pager.filmCount > 0, scroll.bounds.height > 0, scroll.refreshControl?.isRefreshing != true else { return }
        let slot = Int((scroll.contentOffset.y / scroll.bounds.height).rounded())
        let lastSlot = pager.filmCount > 1 ? pager.filmCount : 0
        select(min(max(0, slot), lastSlot) % pager.filmCount)
    }

    private func select(_ index: Int) {
        page = index
        alignPage()
        pager.didSelect(index)
    }

    private func alignPage() {
        guard !swiping, scroll.refreshControl?.isRefreshing != true, scroll.bounds.height > 0 else { return }
        let offset = CGPoint(x: 0, y: CGFloat(page) * scroll.bounds.height)
        guard offset.y + scroll.bounds.height <= scroll.contentSize.height + 0.5 else { return }
        if abs(scroll.contentOffset.y - offset.y) > 0.25 { scroll.setContentOffset(offset, animated: false) }
    }
}

struct FilmRow: View {
    let film: Film
    let subtitle: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                ArtImage(asset: film.poster, data: film.thumbnail)
                    .frame(width: 64, height: 78).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 5) {
                    Text(film.title).font(.editorial(25))
                    Text(subtitle).font(.label(13)).foregroundStyle(Paint.secondary)
                }
                Spacer()
                Glyph(name: "next", size: 16)
            }.multilineTextAlignment(.leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct FilmSearchView: View {
    let select: (Film) -> Void
    @EnvironmentObject private var store: PortfolioStore
    @State private var query = ""

    private var results: [Film] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.films.filter { film in
            let artist = store.artist(film.author)
            return term.isEmpty || [film.title, film.caption, artist.name, "@" + artist.handle].contains {
                $0.localizedStandardContains(term)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetTitle(title: "Search films")
            SearchBox(hint: "Search films or artists", text: $query)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(results) { film in
                        FilmRow(film: film, subtitle: store.artist(film.author).name) { select(film) }
                        Rule()
                    }
                    if results.isEmpty { EmptyNote(title: "No matching films.") }
                }
            }.scrollDismissesKeyboard(.interactively)
        }.padding(20).padding(.top, 8).foregroundStyle(Paint.ink)
    }
}

struct CommentsView: View {
    enum Placement {
        case sheet
        case artwork(scrollToComposer: () -> Void)
    }

    let itemID: String
    var privateFilm = false
    var placement: Placement = .sheet
    var onBlocked: (() -> Void)?
    @FocusState private var composing: Bool
    @EnvironmentObject private var store: PortfolioStore
    @State private var text = ""
    @State private var submitting = false
    @State private var commentID = UUID()
    @State private var postedCommentID: UUID?
    @State private var replying: CommunityComment?
    @State private var reportTarget: CommunityComment?
    @State private var reportSent = false
    @State private var showingReportReceipt = false
    private var localOnly: Bool { privateFilm || !store.service.available }
    private var comments: [CommunityComment] { store.comments(for: itemID, localOnly: localOnly) }

    var body: some View {
        discussion.sheet(item: $reportTarget, onDismiss: {
            if reportSent {
                reportSent = false
                showingReportReceipt = true
            }
        }) { comment in
            CommentReportForm(comment: comment) {
                if replying?.id == comment.id { replying = nil }
                reportSent = true
                reportTarget = nil
            }
            .presentationDetents([.medium, .large])
            .presentationBackground(Paint.paper)
        }
        .alert(Navigation.ModerationReceipt.reported.rawValue, isPresented: $showingReportReceipt) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var discussion: some View {
        switch placement {
        case .artwork:
            VStack(alignment: .leading, spacing: 16) {
                Text("Comments").font(.editorial(27)).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("artwork.comments.heading")
                composer
                commentList
            }
        case .sheet:
            VStack(alignment: .leading, spacing: 12) {
                SheetTitle(title: "Comments")
                ScrollViewReader { reader in
                    ScrollView { commentList }
                        .accessibilityIdentifier("film.comments.list")
                        .scrollDismissesKeyboard(.interactively)
                        .refreshable { await reload() }
                        .onChange(of: postedCommentID) { _, id in
                            if let id { reader.scrollTo(id, anchor: .bottom) }
                        }
                }
                composer
            }.padding(20).padding(.top, 4).foregroundStyle(Paint.ink)
                .task(id: itemID) { await reload() }
        }
    }

    private var commentList: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(comments) { comment in
                HStack(alignment: .top, spacing: 12) {
                    Portrait(artist: store.artist(comment.author), size: 37)
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(store.artist(comment.author).name).bold()
                            Spacer()
                            if comment.local {
                                Text("ON THIS IPHONE").font(.meta(9)).foregroundStyle(Paint.secondary)
                            }
                            if case .sheet = placement { commentActions(for: comment) }
                        }
                        if let parent = comment.parentID.flatMap({ id in comments.first { $0.id == id } }) {
                            Text("Reply to " + store.artist(parent.author).name).font(.meta()).foregroundStyle(Paint.secondary)
                        }
                        Text(comment.text)
                        HStack {
                            if let date = comment.createdAt { Text(date, style: .relative).font(.meta()) }
                            if case .artwork = placement {
                                Spacer(minLength: 4)
                                commentActions(for: comment)
                            }
                        }
                        Rule().padding(.top, 10)
                    }
                }.id(comment.id)
            }
            if comments.isEmpty { EmptyNote(title: "No comments yet.") }
        }
    }

    @ViewBuilder
    private func commentActions(for comment: CommunityComment) -> some View {
        Button {
            replying = comment
            if case let .artwork(scrollToComposer) = placement {
                scrollToComposer()
                composing = true
            }
        } label: {
            Text("Reply").font(.label(12))
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        if !localOnly && !comment.local {
            CommunityMenu(kind: "comment", subject: comment.id.uuidString, author: comment.author, onReport: {
                composing = false
                reportTarget = comment
            }, onBlocked: onBlocked)
            .tint(Paint.ink)
            .accessibilityIdentifier("comment.more." + comment.id.uuidString.lowercased())
        }
    }

    @ViewBuilder
    private var composer: some View {
        if let replying {
            HStack {
                Text("Replying to " + store.artist(replying.author).name).font(.label(13))
                Spacer()
                Button("Cancel") { self.replying = nil }
            }
        }
        HStack {
            TextField(localOnly ? "Add a local comment…" : "Add a comment…", text: $text, axis: .vertical).lineLimit(1...3).focused($composing).inputBox()
                .onChange(of: text) { _, _ in commentID = UUID() }
                .onChange(of: replying?.id) { _, _ in commentID = UUID() }
            IconButton(icon: "send", label: localOnly ? "Save local comment" : "Post comment", circle: false, color: .white, fill: Paint.blue) {
                let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !message.isEmpty else { return }
                guard !submitting else { return }
                submitting = true
                let row = CommunityComment(id: commentID, itemID: itemID, author: store.library.profile.id, text: message, createdAt: Date(), parentID: replying?.id, local: localOnly)
                Task {
                    defer { submitting = false }
                    do {
                        try await store.addComment(row)
                        if case .sheet = placement { postedCommentID = row.id }
                        guard commentID == row.id else { return }
                        text = ""
                        replying = nil
                        commentID = UUID()
                    } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                }
            }
            .disabled(submitting || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func reload() async {
        guard !localOnly else { return }
        do { try await store.refreshComments(for: itemID) }
        catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
    }
}

private struct CommentReportForm: View {
    let comment: CommunityComment
    let submitted: () -> Void
    @EnvironmentObject private var store: PortfolioStore
    @State private var reason = ""
    @State private var sending = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetTitle(title: comment.parentID == nil ? "Report comment" : "Report reply")
                Text(store.artist(comment.author).name).bold()
                Text(comment.text).lineLimit(3).foregroundStyle(Paint.secondary)
                TextField("Reason", text: $reason, axis: .vertical)
                    .lineLimit(1...4).inputBox()
                    .onChange(of: reason) { _, value in
                        if value.count > 500 { reason = String(value.prefix(500)) }
                    }
                Pill(title: sending ? "Sending…" : "Send report", enabled: !sending && !trimmedReason.isEmpty) {
                    let message = trimmedReason
                    guard !sending, !message.isEmpty else { return }
                    sending = true
                    Task {
                        defer { sending = false }
                        do {
                            try await store.report(kind: "comment", subject: comment.id.uuidString, reason: message)
                            submitted()
                        } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                    }
                }
            }.padding(20)
        }
        .foregroundStyle(Paint.ink)
        .disabled(sending)
        .interactiveDismissDisabled(sending)
    }

    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }
}


private struct FilmActivity: UIViewControllerRepresentable, Identifiable {
    let id = UUID()
    let item: Any
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [item], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct FilmPublicationView: View {
    let film: Film
    let published: () -> Void
    @EnvironmentObject private var store: PortfolioStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var caption = ""
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(title: "Publish film")
            TextField("Title", text: $title).inputBox()
            TextField("Caption", text: $caption, axis: .vertical).inputBox()
            Pill(title: busy ? "Publishing…" : "Publish film", enabled: !busy && !title.isEmpty) {
                guard let file = store.source(for: film) else { return }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        try await store.service.shareFilm(film, file: file, title: title, caption: caption)
                        try await store.refreshCommunity(afterPublication: true)
                        dismiss()
                        published()
                    } catch { Alerts.show(error.localizedDescription) }
                }
            }
            Spacer()
        }.padding(20).background(Paint.paper).onAppear { title = film.title; caption = film.caption }
            .interactiveDismissDisabled(busy)
    }
}

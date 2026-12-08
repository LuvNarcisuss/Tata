import SwiftUI
import UniformTypeIdentifiers

struct FilmsView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @Environment(\.scenePhase) private var phase
    @StateObject private var playback = FilmPlayback()
    @State private var comments: Film?
    @State private var picker = false
    @State private var importing = false
    @State private var searching = false
    @State private var rotation = 0
    @State private var playAttempt = 0
    @State private var failedFilmID: String?
    @State private var publishingFilm: Film?
    @State private var shareURL: URL?
    @State private var showingShare = false
    @State private var preparingShare = false
    private var orderedFilms: [Film] {
        let films = store.films
        guard !films.isEmpty else { return [] }
        let pivot = rotation % films.count
        return Array(films[pivot...]) + Array(films[..<pivot])
    }
    private var selected: Film? { store.films.first { $0.id == route.filmID } }

    private var pager: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                if orderedFilms.isEmpty {
                    VStack(spacing: 16) {
                        Text("No films to show.").font(.editorial(32))
                        Button("Import a film") { picker = true }.disabled(importing)
                    }.containerRelativeFrame([.horizontal, .vertical])
                }
                ForEach(orderedFilms) { film in
                    page(film)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .clipped().id(film.id)
                }
                if orderedFilms.count > 1 {
                    Color.clear.containerRelativeFrame([.horizontal, .vertical]).id("next-lap")
                }
            }.scrollTargetLayout()
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.paging)
        .scrollPosition(id: $route.filmID)
        .background(Paint.film.ignoresSafeArea()).foregroundStyle(.white)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            do {
                try await store.refreshCommunity()
                if let current = orderedFilms.firstIndex(where: { $0.id == route.filmID }), orderedFilms.count > 1 {
                    let next = orderedFilms[(current + 1) % orderedFilms.count].id
                    rotation = store.films.firstIndex(where: { $0.id == next }) ?? 0
                    route.filmID = next
                }
            } catch { Alerts.show(error.localizedDescription) }
        }
        .onChange(of: route.filmID) { _, id in
            if id == "next-lap" { route.filmID = orderedFilms.first?.id }
        }
        .onChange(of: store.films.map(\.id)) { old, ids in
            if !ids.contains(route.filmID ?? "") || (old == [Film.coast.id] && route.filmID == Film.coast.id) {
                route.filmID = ids.first
            }
        }
    }

    private var playingFeed: some View {
        pager
        .task(id: (selected?.id ?? "") + "/" + String(playAttempt)) {
            syncSuspension()
            playback.clear()
            failedFilmID = nil
            guard let film = selected else { return }
            do {
                let source = try await store.playableSource(for: film)
                guard !Task.isCancelled, selected?.id == film.id else { return }
                await playback.load(source)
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
            if phase == .active, let film = selected { await store.refreshFilmLikes(film) }
        }
        .onAppear {
            if route.filmID == nil { route.filmID = store.films.first?.id }
        }
        .onDisappear { playback.clear() }
    }

    var body: some View {
        playingFeed
        .sheet(isPresented: $searching) {
            FilmSearchView { film in
                route.filmID = film.id
                searching = false
            }
            .preferredColorScheme(.light)
            .presentationBackground(Paint.paper)
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $comments) { film in
            CommentsView(film: film).preferredColorScheme(.light).presentationDetents([.fraction(0.62), .large])
                .presentationBackground(Paint.paper).presentationDragIndicator(.visible)
        }
        .sheet(item: $publishingFilm) { film in
            FilmPublicationView(film: film) { route.filmID = film.id.lowercased() }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingShare, onDismiss: {
            if let shareURL, shareURL.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL {
                try? FileManager.default.removeItem(at: shareURL)
            }
            shareURL = nil
        }) {
            if let shareURL { FilmActivity(url: shareURL).presentationDetents([.medium, .large]) }
        }
        .onChange(of: publishingFilm?.id) { _, _ in syncSuspension() }
        .onChange(of: showingShare) { _, _ in syncSuspension() }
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

    private func syncSuspension() { playback.suspend(phase != .active || picker || searching || comments != nil || publishingFilm != nil || showingShare) }

    private func page(_ film: Film) -> some View {
        let current = selected?.id == film.id
        let playable = current && playback.ready
        let artist = store.artist(film.author)
        let reaction = store.filmLikes[film.id]
        let liked = reaction?.liked ?? store.library.liked.contains(film.id)
        let total = reaction?.total ?? (film.filename != nil ? (liked ? 1 : 0) : nil)
        let saved = store.library.saved.contains(film.id)
        return ZStack {
            ArtImage(asset: film.poster, data: film.thumbnail)
            if playable { FilmSurface(player: playback.player).allowsHitTesting(false) }
            if playable {
                Color.clear.contentShape(Rectangle()).onTapGesture { playback.toggle() }
                    .accessibilityHidden(true)
            }
            VStack(spacing: 0) {
                Image("film-scrim-top").resizable().frame(height: 165)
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
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            route.open(.artist(film.author))
                        } label: {
                            HStack(spacing: 8) {
                                Portrait(artist: artist, size: 32)
                                Text(artist.name).bold()
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.accessibilityLabel("View " + artist.name + "'s profile")
                        Text(film.title).font(.editorial(53)).lineLimit(3).minimumScaleFactor(0.7)
                        Text(film.caption).font(.label(14))
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 13) {
                        rail(
                            liked ? "heart-filled" : "heart", total.map(String.init) ?? (liked ? "Liked" : "Like"),
                            label: liked ? "Unlike film" : "Like film"
                        ) { store.toggleFilmLike(film) }
                        .accessibilityValue(total.map { "\($0) " + ($0 == 1 ? "like" : "likes") } ?? "")
                        .accessibilityAddTraits(liked ? .isSelected : [])
                        .disabled(store.savingFilmLikes.contains(film.id))
                        rail(
                            "comment", "\(store.allComments.filter { $0.film == film.id }.count)",
                            label: "Comments"
                        ) { comments = film }
                        rail(saved ? "saved" : "bookmark", saved ? "Saved" : "Save") {
                            store.toggle(film.id, saved: true)
                        }
                        Button {
                            Task { await share(film) }
                        } label: {
                            Glyph(name: "share").frame(width: 44, height: 44)
                        }.accessibilityLabel("Share film").disabled(preparingShare)
                        if film.filename != nil {
                            Button("Publish") { publishingFilm = film }.font(.label(12))
                        } else {
                            CommunityMenu(kind: "film", subject: film.id, author: film.author)
                        }
                    }.padding(.bottom, 12)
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
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 14)
        }
    }

    private func share(_ film: Film) async {
        guard !preparingShare else { return }
        preparingShare = true
        defer { preparingShare = false }
        do {
            let local = try await store.playableSource(for: film)
            guard selected?.id == film.id, route.tab == .films, route.path.isEmpty,
                  store.visible(film.author, film.id) else { return }
            if let local, FileManager.default.fileExists(atPath: local.path) {
                shareURL = local
            } else if let poster = UIImage(named: film.poster)?.jpegData(compressionQuality: 0.9) {
                let destination = FileManager.default.temporaryDirectory.appendingPathComponent("Tata-" + film.id + ".jpg")
                try poster.write(to: destination, options: .atomic)
                shareURL = destination
            } else { throw Notice("There is no media to share.") }
            showingShare = true
        } catch { Alerts.show(error.localizedDescription) }
    }

    private func rail(_ icon: String, _ text: String, label: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Glyph(name: icon).frame(width: 36, height: 36).background(Paint.film.opacity(0.9), in: Circle())
                Text(text).font(.label(11))
            }.frame(minWidth: 44, minHeight: 50)
        }.accessibilityLabel(label ?? text)
    }

    private func clock(_ seconds: Double) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }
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
    let film: Film
    @EnvironmentObject private var store: PortfolioStore
    @State private var text = ""
    @State private var submitting = false
    @State private var commentID = UUID()
    @State private var replying: FilmComment?
    private var localOnly: Bool { !store.service.available || film.filename != nil }
    private var comments: [FilmComment] { store.allComments.filter { $0.film == film.id } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetTitle(title: "Comments")
            ScrollViewReader { reader in
                ScrollView {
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
                                    }
                                    if let parent = comment.parentID.flatMap({ id in comments.first { $0.id == id } }) {
                                        Text("Reply to " + store.artist(parent.author).name).font(.meta()).foregroundStyle(Paint.secondary)
                                    }
                                    Text(comment.text)
                                    HStack {
                                        if let date = comment.createdAt { Text(date, style: .relative).font(.meta()) }
                                        Button("Reply") { replying = comment }.font(.label(12))
                                        Spacer()
                                        if !localOnly { CommunityMenu(kind: "comment", subject: comment.id.uuidString, author: comment.author) }
                                    }
                                    Rule().padding(.top, 10)
                                }
                            }.id(comment.id)
                        }
                        if comments.isEmpty { EmptyNote(title: "No comments yet.") }
                    }
                }.scrollDismissesKeyboard(.interactively)
                    .onChange(of: comments.count) { _, _ in
                        if let last = comments.last { reader.scrollTo(last.id, anchor: .bottom) }
                    }
            }
            if let replying {
                HStack {
                    Text("Replying to " + store.artist(replying.author).name).font(.label(13))
                    Spacer()
                    Button("Cancel") { self.replying = nil }
                }
            }
            HStack {
                TextField(localOnly ? "Add a local comment…" : "Add a comment…", text: $text, axis: .vertical).lineLimit(1...3).inputBox()
                    .onChange(of: text) { _, _ in commentID = UUID() }
                IconButton(icon: "send", label: localOnly ? "Save local comment" : "Post comment", circle: false, color: .white, fill: Paint.blue) {
                    let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !message.isEmpty else { return }
                    guard !submitting else { return }
                    submitting = true
                    let row = FilmComment(id: commentID, film: film.id, author: store.library.profile.id, text: message, createdAt: Date(), parentID: replying?.id, local: localOnly)
                    Task {
                        defer { submitting = false }
                        do {
                            try await store.addComment(row)
                            if text.trimmingCharacters(in: .whitespacesAndNewlines) == message { text = "" }
                            replying = nil
                            commentID = UUID()
                        } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                    }
                }
            }
        }.padding(20).padding(.top, 4).foregroundStyle(Paint.ink)
    }
}


private struct FilmActivity: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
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

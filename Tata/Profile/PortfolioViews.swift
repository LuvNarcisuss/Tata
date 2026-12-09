import ImageIO
import PhotosUI
import SwiftUI

enum PortfolioSection: String, CaseIterable {
    case works = "Works"
    case saved = "Saved"
    case liked = "Liked"
    case drafts = "Drafts"
}

struct ProfileView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    private let horizontalInset: CGFloat = 20
    private var owner: Artist { store.library.profile }
    private var publishedFilms: [Film] { store.films.filter { $0.author == owner.id && $0.objectPath != nil } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("My portfolio").font(.editorial(44))
                    Spacer()
                    IconButton(icon: "edit", label: "Edit profile") { route.open(.editProfile) }
                    Button {
                        store.showingSettings = true
                    } label: {
                        Image(systemName: "gearshape").font(.system(size: 19, weight: .regular))
                            .frame(width: 38, height: 38)
                            .overlay { Circle().strokeBorder(Paint.rule, lineWidth: 0.8) }
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("Settings")
                }
                ZStack(alignment: .bottomLeading) {
                    VStack(spacing: 8) {
                        ArtImage(asset: "lemon-check", anchor: UnitPoint(x: 0.5, y: 0.53)).aspectRatio(
                            353 / 148, contentMode: .fit
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .allowsHitTesting(false).accessibilityHidden(true)
                        Text("@" + owner.handle.uppercased()).font(.meta()).foregroundStyle(Paint.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 4)
                    }
                    Portrait(artist: owner, size: 70).overlay { Circle().stroke(Paint.paper, lineWidth: 4) }.padding(
                        .leading, 8)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(owner.name).font(.editorial(48))
                    if !owner.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(owner.bio).foregroundStyle(Paint.secondary).padding(.top, 4)
                    }
                    HStack {
                        WorkCount(count: store.ownWorks.count + publishedFilms.count)
                        Spacer()
                        ConnectionsButton(artistID: owner.id, list: .followers)
                        Spacer()
                        ConnectionsButton(artistID: owner.id, list: .following)
                    }.font(.label(13))
                    Rule(dark: true)
                }
                Button { route.open(.wallet) } label: {
                    HStack {
                        Label("Wallet", systemImage: "wallet.pass")
                        Spacer()
                        Glyph(name: "next", size: 16)
                    }
                    .padding(.horizontal, horizontalInset)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .padding(.horizontal, -horizontalInset)
                .foregroundStyle(Paint.blue)
                Chips(names: PortfolioSection.allCases.map(\.rawValue), selected: route.portfolioSection.rawValue) { name in
                    if let section = PortfolioSection(rawValue: name) {
                        route.portfolioSection = section
                    }
                }
                switch route.portfolioSection {
                case .works: publishedPortfolio
                case .saved: MarkedWorks(liked: false)
                case .liked: MarkedWorks(liked: true)
                case .drafts: PortfolioDrafts()
                }
            }.padding(.horizontal, horizontalInset).padding(.vertical, 6)
        }.refreshable {
            do { try await store.refreshCommunity() } catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
        }.paperPage()
    }
    @ViewBuilder private var publishedPortfolio: some View {
        if let lead = store.ownWorks.first {
            GeometryReader { geometry in
                HStack(spacing: 9) {
                    tile(lead).frame(width: geometry.size.width * 0.565)
                    VStack(spacing: 9) {
                        ForEach(Array(store.ownWorks.dropFirst().prefix(2))) { work in tile(work) }
                    }
                }
            }.aspectRatio(353 / 222, contentMode: .fit)
            HStack {
                Text(lead.title).bold()
                Spacer()
                Text(lead.medium.uppercased()).font(.meta(9))
            }
            WorkGrid(works: Array(store.ownWorks.dropFirst(3)))
        }
        ProfileFilms(films: publishedFilms)
        ProfileFilms(films: store.films.filter { $0.author == owner.id && $0.filename != nil }, title: "Private films")
    }

    private func tile(_ work: Artwork) -> some View {
        Button {
            route.open(.art(work))
        } label: {
            ArtImage(asset: work.image, data: work.preview).clipShape(RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.accessibilityLabel(work.title)
    }
}

struct ArtistProfileView: View {
    let artistID: String
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation

    var body: some View {
        let artist = store.artist(artistID)
        let works = store.works.filter { $0.artist == artistID }
        let films = store.films.filter { $0.author == artistID && $0.filename == nil }
        VStack(spacing: 6) {
            PageHeader(title: "Artist profile")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        Portrait(artist: artist, size: 66)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(artist.name).font(.editorial(38))
                            Text("@" + artist.handle).font(.label(14)).foregroundStyle(Paint.secondary)
                        }
                    }
                    HStack(spacing: 16) {
                        WorkCount(count: works.count + films.count)
                        ConnectionsButton(artistID: artistID, list: .followers)
                        ConnectionsButton(artistID: artistID, list: .following)
                    }.font(.label(13))
                    if artistID != store.library.profile.id {
                        let following = store.follows.contains { $0.target == artistID && $0.owner == store.library.profile.id }
                        HStack {
                            Button(store.relationshipsLoaded ? (following ? "Unfollow" : "Follow") : "Loading…") {
                                Task {
                                    do { try await store.setRelationship(artistID, blocking: false, enabled: !following) }
                                    catch { Alerts.show(error.localizedDescription) }
                                }
                            }.disabled(!store.relationshipsLoaded || store.socialWrites.contains(artistID))
                            if store.canSend(to: artistID) {
                                Button("Message") { route.open(.chat(artistID)) }
                            }
                            Spacer()
                            CommunityMenu(kind: "artist", subject: artistID, author: artistID)
                        }.foregroundStyle(Paint.blue)
                    }
                    if !artist.bio.isEmpty { Text(artist.bio).font(.label(15)) }
                    Rule(dark: true)
                    Text("Works").font(.editorial(28))
                    if works.isEmpty && films.isEmpty {
                        EmptyNote(title: "No published works yet.")
                    } else {
                        WorkGrid(works: works, films: films)
                    }
                }.padding(.horizontal, 20).padding(.vertical, 12)
            }.refreshable {
                do { try await store.refreshCommunity() }
                catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
            }
        }.paperPage()
            .task(id: artistID) { try? await store.refreshCommunity() }
    }
}

private struct WorkCount: View {
    let count: Int
    var body: some View {
        Text(count == 1 ? "1 work" : "\(count) works")
            .accessibilityIdentifier("profile.workCount")
    }
}

private struct ProfileFilms: View {
    let films: [Film]
    var title = "Process films"
    @EnvironmentObject private var route: Navigation

    var body: some View {
        if !films.isEmpty {
            Text(title).font(.editorial(28))
            ForEach(films) { film in
                FilmRow(film: film, subtitle: film.caption) {
                    route.filmID = film.id
                    route.select(.films)
                }.accessibilityIdentifier("profile.film." + film.id)
            }
        }
    }
}

enum RelationshipList: String, Hashable {
    case followers = "Followers"
    case following = "Following"

    @MainActor
    func artists(for id: String, in store: PortfolioStore) -> [Artist] {
        let ids = store.follows.compactMap { edge in
            self == .followers ? (edge.target == id ? edge.owner : nil) : (edge.owner == id ? edge.target : nil)
        }
        return Set(ids).filter { store.visible($0, $0) }.map { store.artist($0) }.sorted {
            $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

private struct ConnectionsButton: View {
    let artistID: String
    let list: RelationshipList
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation

    var body: some View {
        let count = list.artists(for: artistID, in: store).count
        let label = store.relationshipsLoaded
            ? (list == .followers && count == 1 ? "1 follower" : "\(count) \(list.rawValue.lowercased())")
            : "— " + list.rawValue.lowercased()
        Button { route.open(.connections(artistID, list)) } label: {
            Text(label)
                .frame(minHeight: 44)
        }.accessibilityLabel(store.relationshipsLoaded ? label : list.rawValue + ", count unavailable")
            .accessibilityIdentifier("connections." + list.rawValue)
    }
}

struct ConnectionsView: View {
    let artistID: String
    let list: RelationshipList
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var loadError: String?

    var body: some View {
        let artists = list.artists(for: artistID, in: store)
        VStack {
            PageHeader(title: list.rawValue)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(artists) { artist in
                        ContactRow(artist: artist, subtitle: "@" + artist.handle) { route.open(.artist(artist.id)) }
                    }
                    if !store.relationshipsLoaded {
                        if let loadError {
                            Text(loadError)
                            Button("Retry") { Task { await load() } }
                        } else {
                            ProgressView("Loading artists")
                        }
                    } else if artists.isEmpty {
                        EmptyNote(title: list == .followers ? "No followers yet." : "Not following any artists yet.")
                    }
                }.padding(.horizontal, 20)
            }
        }.paperPage().task { if !store.relationshipsLoaded { await load() } }
    }

    private func load() async {
        loadError = nil
        do { try await store.refreshSocial() }
        catch { if !Task.isCancelled { loadError = error.localizedDescription } }
    }
}

private struct MarkedWorks: View {
    let liked: Bool
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    var body: some View {
        let marks = liked ? store.library.liked : store.library.saved
        let works = store.works.filter { marks.contains($0.id) }.sorted {
            if $0.id == "red-collar" { return $1.id != $0.id }
            if $1.id == "red-collar" { return false }
            return false
        }
        let films = store.films.filter { marks.contains($0.id) }
        return VStack(alignment: .leading, spacing: 16) {
            if works.isEmpty && films.isEmpty {
                EmptyNote(title: liked ? "No liked works yet." : "Works and films you save appear here.")
            } else {
                WorkGrid(works: works, byArtist: true)
                ForEach(films) { film in
                    FilmRow(film: film, subtitle: "Process film") {
                        route.filmID = film.id
                        route.select(.films)
                    }
                }
            }
        }
    }
}

private struct PortfolioDrafts: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            HStack {
                let count = store.drawings.count
                Text(count == 1 ? "1 draft" : "\(count) drafts").font(.meta()).foregroundStyle(Paint.secondary)
                Spacer()
                Button { route.open(.newCanvas) } label: {
                    HStack(spacing: 5) {
                        Glyph(name: "plus", size: 16)
                        Text("New canvas")
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.foregroundStyle(Paint.blue)
            }
            ForEach(store.drawings) { drawing in
                Button {
                    if store.perform({ try store.openDrawing(drawing) }) { route.select(.studio) }
                } label: {
                    HStack(spacing: 15) {
                        ArtImage(asset: drawing.layers.compactMap(\.base).first ?? "", data: drawing.preview)
                            .frame(width: 120, height: 150).clipShape(RoundedRectangle(cornerRadius: 6))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(drawing.medium.uppercased()).font(.meta())
                            Text(drawing.title).font(.editorial(27)).multilineTextAlignment(.leading)
                            Text(drawing.changed, style: .relative).font(.label(13)).foregroundStyle(Paint.secondary)
                            Spacer()
                            HStack {
                                Text("Open in Studio")
                                Spacer()
                                Glyph(name: "up-right", size: 16)
                            }.foregroundStyle(Paint.blue)
                        }.padding(.vertical, 10)
                    }.frame(minHeight: 150).contentShape(Rectangle())
                }.accessibilityIdentifier("draft." + drawing.id.uuidString)
                Rule()
            }
        }
    }
}

struct EditProfileView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var profile = Artist.owner
    @State private var picked: PhotosPickerItem?
    @State private var reading = false
    @State private var saving = false

    var body: some View {
        VStack(spacing: 12) {
            PageHeader(title: "Edit profile")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        VStack(spacing: 10) {
                            Portrait(artist: profile, size: 90)
                            Text("Change portrait").foregroundStyle(Paint.blue)
                        }.frame(maxWidth: .infinity)
                    }
                    Text("Display name").bold()
                    TextField("Display name", text: $profile.name).inputBox()
                    Text("Username").bold()
                    TextField("Username", text: $profile.handle).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().inputBox()
                    Text("Bio").bold()
                    TextField("Bio", text: $profile.bio, axis: .vertical).lineLimit(2...5).inputBox()
                }.padding(20)
            }.scrollDismissesKeyboard(.interactively)
            Pill(title: "Save changes", enabled: !reading && !saving) {
                profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
                profile.handle = profile.handle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !profile.name.isEmpty,
                    profile.handle.range(of: #"^[A-Za-z0-9_]{1,30}$"#, options: .regularExpression) != nil
                else {
                    Alerts.show("Enter a name and a username of up to 30 letters, digits, or underscores.")
                    return
                }
                saving = true
                Task {
                    defer { saving = false }
                    do { try await store.editProfile(profile); route.back() }
                    catch is CancellationError {}
                    catch { Alerts.show(error.localizedDescription) }
                }
            }.padding(.horizontal, 20).padding(.bottom, 12)
        }.paperPage()
            .onAppear { profile = store.library.profile }
            .task(id: picked) {
                guard let picked else { return }
                reading = true
                defer { if !Task.isCancelled { reading = false } }
                do {
                    guard let data = try await picked.loadTransferable(type: Data.self),
                        let source = CGImageSourceCreateWithData(data as CFData, nil),
                        let image = CGImageSourceCreateThumbnailAtIndex(
                            source, 0,
                            [
                                kCGImageSourceCreateThumbnailFromImageAlways: true,
                                kCGImageSourceCreateThumbnailWithTransform: true,
                                kCGImageSourceThumbnailMaxPixelSize: 512,
                            ] as CFDictionary), let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.88)
                    else { throw Notice("The portrait could not be opened.") }
                    if !Task.isCancelled { profile.portraitData = jpeg }
                } catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
            }
    }
}

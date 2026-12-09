import SwiftUI

@MainActor
final class PortfolioStore: ObservableObject {
    @Published private(set) var library = Library()
    @Published private(set) var drawings: [Drawing] = []
    @Published private(set) var sending: Set<UUID> = []
    @Published private(set) var messageDrafts: [String: MessageDraft] = [:]
    private var messageDraftsWritable = true
    @Published private(set) var publishing = false
    let service: CommunityService
    @Published var showingSettings = false
    @Published private(set) var directory: [Artist] = []
    @Published private(set) var publicWorks: [Artwork] = []
    @Published private(set) var messagePreviews: [String: CommunityService.MessagePreview] = [:]
    private var communityRefresh: Task<Void, Error>?
    @Published var follows: [FollowEdge] = []
    @Published var relationshipsLoaded = false
    @Published var blocks: Set<String> = []
    @Published var hiddenItems: Set<String> = []
    @Published private(set) var unread: [String: Int] = [:]
    private var unreadRequest = UUID()
    @Published var socialWrites: Set<String> = []
    var socialReadID = UUID()
    private(set) var markVersions: [String: Int] = [:]
    private var profileVersion = 0
    private var commentVersions: [String: Int] = [:]
    var films: [Film] {
        let shared = library.sharedFilms ?? []
        let ids = Set(shared.map { $0.id.lowercased() })
        return (shared + library.films.filter { !ids.contains($0.id.lowercased()) }).filter { visible($0.author, $0.id) }
    }
    func visible(_ author: String, _ item: String) -> Bool {
        !blocks.contains(author) && !hiddenItems.contains(author.lowercased()) && !hiddenItems.contains(item.lowercased())
    }
    @Published private(set) var savingReactions: Set<String> = []
    @Published private(set) var reactions: [String: CommunityService.Reactions] = [:]
    private var reactionReads: [String: UUID] = [:]
    private var currentDrawingKey: String { service.account.map { "currentDrawing-" + $0.uuidString } ?? "currentDrawing" }
    var contacts: [Artist] { service.available ? directory.filter { $0.id != library.profile.id && visible($0.id, $0.id) } : Artist.contacts }

    var mutualContactIDs: Set<String> {
        guard let owner = service.account?.uuidString.lowercased() else { return [] }
        let following = Set(follows.lazy.filter { $0.owner == owner }.map(\.target))
        let followers = follows.lazy.filter { $0.target == owner }.map(\.owner)
        return following.intersection(followers)
    }

    func canSend(to thread: String) -> Bool {
        thread == "circle" || (visible(thread, thread) && mutualContactIDs.contains(thread))
    }

    let folder: URL
    let easel: Easel
    private var libraryWritable = true
    private var protectedDrawings: Set<String> = []
    private(set) var loadIssue: String?
    private var libraryURL: URL { folder.appendingPathComponent("Library.json") }
    private var messageDraftsURL: URL { folder.appendingPathComponent("MessageDrafts.json") }
    private var draftsURL: URL { folder.appendingPathComponent("Drawings", isDirectory: true) }

    init(account: UUID?) {
        service = CommunityService(account: account)
        let first = Drawing.studies()
        let archive = URL.applicationSupportDirectory.appendingPathComponent("Tata", isDirectory: true)
        folder = account.map { archive.appendingPathComponent("Accounts").appendingPathComponent($0.uuidString) } ?? archive
        easel = Easel(first[0])
        drawings = first
        if let account {
            library.profile = Artist.account(account)
            library.saved = []
            library.messages = []
            library.comments = []
        }
        do {
            try FileManager.default.createDirectory(at: draftsURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: libraryURL.path) {
                let restored = try JSONDecoder().decode(Library.self, from: Data(contentsOf: libraryURL))
                guard restored.version == 1, account == nil || restored.profile.id == account?.uuidString.lowercased() else { throw Notice("This library needs a newer version of Tata.") }
                library = restored
                blocks = restored.blockedIDs ?? []
                hiddenItems = restored.hiddenIDs ?? []
            }
        } catch {
            libraryWritable = false
            loadIssue = "Your library could not be opened. Existing data has been preserved."
        }
        if libraryWritable, FileManager.default.fileExists(atPath: messageDraftsURL.path) {
            do {
                let data = try Data(contentsOf: messageDraftsURL)
                let restored = try JSONDecoder().decode([String: MessageDraft].self, from: data)
                let queued = Set(library.messages.map(\.id))
                messageDrafts = restored.filter { !queued.contains($0.value.id) }
            } catch {
                messageDraftsWritable = false
                loadIssue = "Your message drafts could not be opened. Existing drafts have been preserved."
            }
        }
        do {
            let files = try FileManager.default.contentsOfDirectory(at: draftsURL, includingPropertiesForKeys: nil)
            for url in files where url.pathExtension == "json" {
                do {
                    let value = try JSONDecoder().decode(Drawing.self, from: Data(contentsOf: url))
                    guard url.deletingPathExtension().lastPathComponent == value.id.uuidString,
                        value.layers.contains(where: { $0.id == value.active })
                    else { throw Notice("Invalid drawing.") }
                    drawings.removeAll { $0.id == value.id }
                    drawings.append(value)
                } catch {
                    let key = url.deletingPathExtension().lastPathComponent
                    protectedDrawings.insert(key)
                    drawings.removeAll { $0.id.uuidString == key }
                    loadIssue = "A drawing could not be opened. Its original file has been preserved."
                }
            }
        } catch { loadIssue = "Your drawings could not be opened." }
        drawings.sort { $0.changed > $1.changed }
        let key = UserDefaults.standard.string(forKey: currentDrawingKey)
        easel.open(drawings.first(where: { $0.id.uuidString == key }) ?? drawings.first ?? Drawing())
    }

    var works: [Artwork] {
        let shared = library.cachedWorks ?? publicWorks
        let ids = Set(shared.map(\.id))
        return (library.published.filter { !ids.contains($0.id) } + shared + Artwork.collection).filter { visible($0.artist, $0.id) }
    }
    var ownWorks: [Artwork] {
        if service.available { return works.filter { $0.artist == library.profile.id } }
        let ranks = ["poppy-study", "lemon-check", "red-chair"]
        return library.published + ranks.compactMap { id in Artwork.collection.first { $0.id == id } }
    }

    func artist(_ id: String) -> Artist {
        if id == library.profile.id { return library.profile }
        if let remote = directory.first(where: { $0.id == id }) { return remote }
        if id == Artist.owner.id { return Artist.owner }
        return Artist.contacts.first { $0.id == id } ?? Artist(id: id, name: "Artist", handle: "artist", portrait: "")
    }

    func saveState(_ update: (inout Library) -> Void) throws {
        guard libraryWritable else { throw Notice("Your library is unavailable for changes.") }
        var next = library
        update(&next)
        try JSONEncoder().encode(next).write(to: libraryURL, options: .atomic)
        library = next

    }

    @discardableResult
    func perform(_ block: () throws -> Void) -> Bool {
        do {
            try block()
            return true
        } catch {
            Alerts.show(error.localizedDescription)
            return false
        }
    }

    func toggle(_ id: String, saved: Bool) {
        let kind = saved ? "saved" : "liked"
        let enabled = !(saved ? library.saved : library.liked).contains(id)
        func apply() throws {
            try saveState { state in
                if saved {
                    if enabled { state.saved.insert(id) } else { state.saved.remove(id) }
                } else {
                    if enabled { state.liked.insert(id) } else { state.liked.remove(id) }
                }
            }
        }
        guard service.available, films.first(where: { $0.id == id })?.filename == nil else {
            perform { try apply() }
            return
        }
        guard savingReactions.insert(id).inserted else { return }
        reactionReads[id] = nil
        Task {
            defer { savingReactions.remove(id) }
            do {
                try await service.setMark(id, kind: kind, enabled: enabled)
                markVersions[kind + "/" + id, default: 0] += 1
                try apply()
                reactions[id] = nil
                try? await readReactions(for: id)
            } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
        }
    }

    func refreshInteractions(for id: String) async throws {
        guard service.available else { return }
        async let discussion: Void = refreshComments(for: id)
        if !savingReactions.contains(id) { try? await readReactions(for: id) }
        try await discussion
    }

    private func readReactions(for id: String) async throws {
        let token = UUID()
        reactionReads[id] = token
        let value = try await service.reactions(for: id)
        guard !Task.isCancelled, reactionReads[id] == token else { return }
        let likedChanged = library.liked.contains(id) != value.liked
        let savedChanged = library.saved.contains(id) != value.saved
        if likedChanged || savedChanged {
            try saveState { state in
                if value.liked { state.liked.insert(id) } else { state.liked.remove(id) }
                if value.saved { state.saved.insert(id) } else { state.saved.remove(id) }
            }
            if likedChanged { markVersions["liked/" + id, default: 0] += 1 }
            if savedChanged { markVersions["saved/" + id, default: 0] += 1 }
        }
        reactions[id] = value
    }

    func refreshCommunity(afterPublication: Bool = false) async throws {
        if let communityRefresh {
            if !afterPublication { return try await communityRefresh.value }
            // A feed read started before the publication receipt can still contain the old catalog.
            _ = try? await communityRefresh.value
            try Task.checkCancellation()
            return try await refreshCommunity()
        }
        let refresh = Task {
            defer { communityRefresh = nil }
            try await loadCommunity()
        }
        communityRefresh = refresh
        try await refresh.value
    }

    private func loadCommunity() async throws {
        let versions = markVersions
        let profileStart = profileVersion
        let commentsStart = commentVersions
        if let account = service.account { try await service.ensureProfile(Artist.account(account)) }
        async let artists = service.artists()
        async let feed = service.works()
        async let discussion = service.comments()
        let (people, works, comments) = try await (artists, feed, discussion)
        directory = people
        publicWorks = works
        if !service.available {
            publicComments = comments
            return
        }
        async let saved = service.marks(kind: "saved")
        async let liked = service.marks(kind: "liked")
        let (bookmarks, likes) = try await (saved, liked)
        async let catalog = service.films()
        try await refreshSocial()
        let movies = try await catalog
        let changed = markVersions.filter { versions[$0.key] != $0.value }
        func merged(_ remote: Set<String>, _ local: Set<String>, _ kind: String) -> Set<String> {
            var result = remote
            let prefix = kind + "/"
            for key in changed.keys where key.hasPrefix(prefix) {
                let id = String(key.dropFirst(prefix.count))
                if local.contains(id) { result.insert(id) } else { result.remove(id) }
            }
            return result
        }
        try saveState { state in
            let sharedIDs = Set(movies.map { $0.id.lowercased() })
            let deviceFilms = Set(state.films.filter { $0.filename != nil && !sharedIDs.contains($0.id.lowercased()) }.map(\.id))
            state.cachedWorks = works
            state.sharedFilms = movies
            state.saved = merged(bookmarks, state.saved, "saved").union(state.saved.intersection(deviceFilms))
            state.liked = merged(likes, state.liked, "liked").union(state.liked.intersection(deviceFilms))
            if profileStart == profileVersion, let profile = people.first(where: { $0.id == state.profile.id }) { state.profile = profile }
            let updatedThreads = Set(commentVersions.keys.filter { commentVersions[$0] != commentsStart[$0] })
            state.comments = state.comments.filter { $0.local || updatedThreads.contains($0.itemID) }
                + comments.filter { !updatedThreads.contains($0.itemID) }
        }
    }
    @Published private(set) var publicComments: [CommunityComment] = []
    var allComments: [CommunityComment] { (library.comments + publicComments).filter { visible($0.author, $0.id.uuidString) } }

    func comments(for item: String, localOnly: Bool = false) -> [CommunityComment] {
        allComments.filter { $0.itemID == item && (!service.available || $0.local == localOnly) }
    }

    func editProfile(_ profile: Artist) async throws {
        let value = service.available ? try await service.updateProfile(profile) : profile
        try saveState { $0.profile = value }
        profileVersion += 1
    }

    func refreshComments(for item: String) async throws {
        let version = commentVersions[item]
        let rows = try await service.comments(for: item)
        try Task.checkCancellation()
        guard version == commentVersions[item],
              library.comments.filter({ !$0.local && $0.itemID == item }) != rows else { return }
        try saveState { state in
            state.comments.removeAll { !$0.local && $0.itemID == item }
            state.comments += rows
        }
        commentVersions[item, default: 0] += 1
    }

    func addComment(_ message: CommunityComment) async throws {
        var confirmed = message
        if !message.local {
            if let account = service.account { try await service.ensureProfile(Artist.account(account)) }
            confirmed = try await service.addComment(message)
        }
        try saveState { state in
            state.comments.removeAll { $0.id == confirmed.id }
            state.comments.append(confirmed)
        }
        commentVersions[message.itemID, default: 0] += 1
    }

    @discardableResult
    func saveDrawing() throws -> Drawing {
        let value = try persistDrawing(easel.document)
        easel.saved(value)
        return value
    }

    func createDrawing(format: CanvasFormat, paper: Stock, template: DrawingTemplate?, wallet: DiamondWallet) throws {
        if let template, template.price > 0 {
            guard wallet.ledger?.account == service.account, wallet.owns(template) else {
                throw Notice("Choose this template again to verify its unlock.")
            }
        }
        let document = try template?.drawing(format: format, paper: paper) ?? Drawing(format: format, paper: paper)
        if easel.dirty { try saveDrawing() }
        let value = try persistDrawing(document)
        easel.open(value)
    }

    private func persistDrawing(_ drawing: Drawing) throws -> Drawing {
        var value = drawing
        guard !protectedDrawings.contains(value.id.uuidString) else {
            throw Notice("This drawing is protected from changes.")
        }
        guard let jpeg = Painting.image(value, width: 704).jpegData(compressionQuality: 0.9) else {
            throw Notice("The drawing preview could not be saved.")
        }
        value.preview = jpeg
        value.changed = Date()
        let url = draftsURL.appendingPathComponent(value.id.uuidString + ".json")
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        drawings.removeAll { $0.id == value.id }
        drawings.insert(value, at: 0)
        UserDefaults.standard.set(value.id.uuidString, forKey: currentDrawingKey)
        return value
    }

    func openDrawing(_ drawing: Drawing) throws {
        if easel.dirty { try saveDrawing() }
        easel.open(drawings.first(where: { $0.id == drawing.id }) ?? drawing)
        UserDefaults.standard.set(drawing.id.uuidString, forKey: currentDrawingKey)
    }

    func publish() async throws -> Artwork {
        guard !publishing, service.available else { throw Notice("Community publishing is unavailable.") }
        publishing = true
        defer { publishing = false }
        let drawing = try saveDrawing()
        guard easel.hasVisibleArtwork, !drawing.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let jpeg = Painting.image(drawing, width: drawing.format.pixels.width).jpegData(compressionQuality: 0.92)
        else {
            throw Notice("Add a title and a drawing before publishing.")
        }
        let payload = CommunityService.Publication(
            clientID: drawing.publicationKey, title: drawing.title, caption: drawing.caption, medium: drawing.medium,
            imageJPEG: jpeg, category: drawing.category)
        if let account = service.account { try await service.ensureProfile(Artist.account(account)) }
        let receipt = try await service.post(payload, path: "works", id: drawing.publicationKey, states: ["published"])
        var work = drawing.attachment(owner: library.profile.id)
        work.id = "published-" + receipt.id
        work.receipt = receipt.id
        try saveState {
            $0.published.removeAll { $0.id == work.id }
            $0.published.insert(work, at: 0)
        }
        return work
    }

    func editMessageDraft(_ thread: String, update: (inout MessageDraft) -> Void) throws {
        guard libraryWritable, messageDraftsWritable else { throw Notice("Your message drafts are unavailable for changes.") }
        var draft = messageDrafts[thread] ?? MessageDraft()
        update(&draft)
        let value = draft.text.isEmpty && draft.attachment == nil ? nil : draft
        guard messageDrafts[thread] != value else { return }
        var next = messageDrafts
        next[thread] = value
        try JSONEncoder().encode(next).write(to: messageDraftsURL, options: .atomic)
        messageDrafts = next
    }

    func enqueueMessageDraft(_ thread: String) throws -> UUID {
        guard canSend(to: thread) else { throw DirectMessageRestriction.mutualFollowRequired }
        guard let draft = messageDrafts[thread] else { throw Notice("Add a message or a photo.") }
        let body = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty || draft.attachment != nil else { throw Notice("Add a message or a photo.") }
        let message = ChatEntry(
            id: draft.id, thread: thread, author: library.profile.id, body: body, time: Date(), attachment: draft.attachment, attachmentVersion: 2,
            status: .unsent)
        // The committed outbox ID consumes this draft, even if the app closes before cleanup.
        try saveState { $0.messages.append(message) }
        messageDrafts.removeValue(forKey: thread)
        try? JSONEncoder().encode(messageDrafts).write(to: messageDraftsURL, options: .atomic)
        return message.id
    }

    func send(_ id: UUID) async throws {
        guard !sending.contains(id),
            let message = library.messages.first(where: { $0.id == id && $0.status == .unsent })
        else { return }
        guard canSend(to: message.thread) else { throw DirectMessageRestriction.mutualFollowRequired }
        sending.insert(id)
        defer { sending.remove(id) }
        if let account = service.account { try await service.ensureProfile(Artist.account(account)) }
        var attachment: CommunityService.Attachment?
        if let work = message.attachment {
            guard let data = work.preview ?? UIImage(named: work.image)?.jpegData(compressionQuality: 0.88) else {
                throw Notice("The attachment could not be read.")
            }
            let includeCredit = message.attachmentVersion == 2
            attachment = .init(workID: work.id, title: work.title, medium: work.medium, imageJPEG: data,
                               artist: includeCredit ? work.artist : nil, caption: includeCredit ? work.caption : nil,
                               category: includeCredit ? work.category : nil)
        }
        let payload = CommunityService.Letter(clientID: id, text: message.body, attachment: attachment)
        let receipt = try await service.post(
            payload, path: "threads/\(message.thread)/messages", id: id, states: ["accepted", "delivered"])
        try saveState {
            guard let index = $0.messages.firstIndex(where: { $0.id == id }) else { return }
            $0.messages[index].receipt = receipt.id
            if $0.messages[index].status != .delivered {
                $0.messages[index].status = receipt.status == "delivered" ? .delivered : .accepted
            }
        }
    }

    func refresh(_ thread: String) async throws {
        guard service.available else { return }
        let incoming = try await service.history(thread: thread)
        let knownTimes = library.messages.reduce(into: [String: Date]()) { result, entry in
            if entry.thread == thread, entry.hasServerTime == true, let receipt = entry.receipt {
                result[receipt] = entry.time
            }
        }
        guard incoming.contains(where: { knownTimes[$0.id] != $0.time }) else { return }
        try saveState { state in
            for record in incoming where !record.id.isEmpty && ["accepted", "delivered"].contains(record.status) {
                let status: ChatEntry.State = record.status == "delivered" ? .delivered : .accepted
                if let index = state.messages.firstIndex(where: {
                    $0.thread == thread
                        && ($0.receipt == record.id || ($0.id == record.clientID && $0.author == record.author))
                }) {
                    state.messages[index].receipt = record.id
                    state.messages[index].time = record.time
                    state.messages[index].hasServerTime = true
                    if state.messages[index].status != .delivered { state.messages[index].status = status }
                    continue
                }
                let art = record.attachment.map { attachment -> Artwork in
                    let original = works.first { $0.id == attachment.workID }
                    return Artwork(
                        id: attachment.workID, title: attachment.title, medium: attachment.medium,
                        category: attachment.category ?? original?.category ?? "Painting",
                        artist: attachment.artist ?? original?.artist ?? (attachment.workID.hasPrefix("drawing-") ? record.author : "unknown"),
                        image: "", caption: attachment.caption ?? original?.caption ?? "", preview: attachment.imageJPEG)
                }
                state.messages.append(
                    ChatEntry(
                        thread: thread, author: record.author, body: record.text, time: record.time,
                        attachment: art, status: status, receipt: record.id, hasServerTime: true))
            }
        }
    }

    func refreshInbox() async throws {
        guard service.available else { return }
        async let people = service.artists()
        async let latest = service.conversationPreviews()
        let result = try await (people, latest)
        directory = result.0
        messagePreviews = result.1
        try await refreshUnreadCounts()
    }

    func refreshUnreadCounts() async throws {
        let request = UUID()
        unreadRequest = request
        let counts = try await service.unreadCounts()
        if unreadRequest == request { unread = counts }
    }

    func inboxPreference(for thread: String) -> InboxPreference {
        library.inboxPreferences?[thread] ?? InboxPreference()
    }

    func updateInboxPreference(_ thread: String, _ edit: (inout InboxPreference) -> Void) throws {
        var preference = inboxPreference(for: thread)
        let previous = preference
        edit(&preference)
        guard preference != previous else { return }
        try saveState { state in
            var preferences = state.inboxPreferences ?? [:]
            preferences[thread] = preference == InboxPreference() ? nil : preference
            state.inboxPreferences = preferences
        }
    }

    func markInboxRead(_ thread: String) async throws {
        if service.available, (unread[thread] ?? 0) > 0 {
            let preview = messagePreviews[thread]
            let cached = library.messages.filter { $0.thread == thread && $0.hasServerTime == true && $0.receipt != nil }
                .max { $0.time < $1.time }
            let receipt = (cached?.time ?? .distantPast) > (preview?.created_at ?? .distantPast)
                ? cached?.receipt : preview?.id
            guard let receipt else { throw Notice("Refresh the inbox and try again.") }
            try await readThread(thread, message: receipt)
        }
        try updateInboxPreference(thread) { $0.isMarkedUnread = false }
    }

    func refreshMessageContacts() async throws {
        guard service.available else { return }
        async let people = service.artists()
        try await refreshSocial()
        directory = try await people
    }
}

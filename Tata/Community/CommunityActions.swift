import SwiftUI
import Supabase

struct FollowEdge: Decodable, Equatable {
    let owner: String
    let target: String
}

struct ContentReport: Decodable, Identifiable {
    struct CommentSnapshot: Decodable {
        let text, authorName, authorHandle: String
        let isReply: Bool
        var byline: String { authorName + " (@" + authorHandle + ")" }
        var excerpt: String { text.count > 160 ? String(text.prefix(160)) + "…" : text }
    }
    struct PublicationSnapshot: Decodable {
        let title, authorName, authorHandle: String
        var byline: String { authorName + " (@" + authorHandle + ")" }
    }
    let kind, subject, reason, status: String
    let created_at: String
    let comment_snapshot: CommentSnapshot?
    let publication_snapshot: PublicationSnapshot?
    var isPublication: Bool { kind == "work" || kind == "film" }
    var publication: PublicationSnapshot? {
        if let publication_snapshot { return publication_snapshot }
        let title: String
        let authorID: String
        if kind == "work", let work = Artwork.collection.first(where: { $0.id == subject }) {
            title = work.title
            authorID = work.artist
        } else if kind == "film", subject == Film.coast.id {
            title = Film.coast.title
            authorID = Film.coast.author
        } else { return nil }
        guard let author = ([Artist.owner] + Artist.contacts).first(where: { $0.id == authorID }) else { return nil }
        return PublicationSnapshot(title: title, authorName: author.name, authorHandle: author.handle)
    }
    var unavailablePublication: String {
        kind == "work" ? "The original artwork is unavailable." : "The original film is unavailable."
    }
    var id: String { kind + "/" + subject }
    var date: Date? {
        (try? Date(created_at, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(created_at, strategy: .iso8601))
    }
}

extension CommunityService {
    private struct SharedFilm: Decodable {
        let id, author, title, caption, object_path: String
        let thumbnail: Data
        let created_at: Date
    }

    func films() async throws -> [Film] {
        let rows: [SharedFilm] = try await pages("tata_films", id: \.id)
        return rows.sorted { $0.created_at > $1.created_at }.map {
            Film(id: $0.id, title: $0.title, author: $0.author, caption: $0.caption,
                 poster: "", thumbnail: $0.thumbnail, objectPath: $0.object_path, publishedAt: $0.created_at)
        }
    }

    func filmURL(_ film: Film) async throws -> URL? {
        guard let path = film.objectPath, let account else { return nil }
        guard try await Self.client.auth.session.user.id == account else { throw CancellationError() }
        return try await Self.client.storage.from("tata-films").createSignedURL(path: path, expiresIn: 3600)
    }

    func shareFilm(_ film: Film, file: URL, title: String, caption: String) async throws {
        guard let account, let thumbnail = film.thumbnail, let id = UUID(uuidString: film.id),
              file.pathExtension.lowercased() == "mp4" else { throw Notice("Choose an MP4 movie to publish.") }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard (1...52_428_800).contains(size) else { throw Notice("Choose a movie smaller than 50 MB.") }
        let path = account.uuidString.lowercased() + "/" + id.uuidString.lowercased() + ".mp4"
        guard try await Self.client.auth.session.user.id == account else { throw CancellationError() }
        do {
            _ = try await Self.client.storage.from("tata-films").upload(path, fileURL: file, options: FileOptions(contentType: "video/mp4"))
        } catch let error as StorageError where error.statusCode == "409" || error.error == "Duplicate" {
            // A previous attempt uploaded this immutable file before its publication was acknowledged.
        }
        struct Upload: Encodable { let clientID: UUID; let title, caption: String; let thumbnail: Data }
        _ = try await post(Upload(clientID: id, title: title, caption: caption, thumbnail: thumbnail),
                           path: "films", id: id, states: ["published"])
    }

    private func list<T: Decodable>(_ table: String, columns: String, order: String) async throws -> [T] {
        var result: [T] = []
        while true {
            let page: [T] = try await read(table, [.init(name: "select", value: columns), .init(name: "order", value: order),
                .init(name: "offset", value: String(result.count)), .init(name: "limit", value: "200")])
            result += page
            if page.count < 200 { return result }
        }
    }

    func relationships() async throws -> [FollowEdge] {
        try await list("tata_follows", columns: "owner,target", order: "owner.asc,target.asc")
    }

    func relationships(with peer: UUID) async throws -> [FollowEdge] {
        guard let owner = account?.uuidString.lowercased() else { return [] }
        let target = peer.uuidString.lowercased()
        return try await read("tata_follows", [
            .init(name: "select", value: "owner,target"),
            .init(name: "or", value: "(and(owner.eq.\(owner),target.eq.\(target)),and(owner.eq.\(target),target.eq.\(owner)))")
        ])
    }

    func blocked() async throws -> Set<String> {
        struct Row: Decodable { let target: String }
        let rows: [Row] = try await list("tata_blocks", columns: "target", order: "target.asc")
        return Set(rows.map(\.target))
    }

    func reports() async throws -> Set<String> {
        struct Row: Decodable { let subject: String }
        let rows: [Row] = try await list("rpc/tata_hidden_subjects", columns: "subject", order: "subject.asc")
        return Set(rows.map { $0.subject.lowercased() })
    }

    func reportHistory() async throws -> [ContentReport] {
        try await list("tata_reports", columns: "kind,subject,reason,status,created_at,comment_snapshot,publication_snapshot",
                       order: "created_at.desc,kind.asc,subject.asc")
    }

    func withdraw(_ report: ContentReport) async throws {
        guard let owner = account?.uuidString.lowercased() else { throw Notice("Sign in to manage your reports.") }
        let data = try await request("rest/v1/tata_reports", method: "DELETE", query: [
            .init(name: "owner", value: "eq." + owner), .init(name: "kind", value: "eq." + report.kind),
            .init(name: "subject", value: "eq." + report.subject), .init(name: "status", value: "eq.open"),
            .init(name: "created_at", value: "eq." + report.created_at),
            .init(name: "select", value: "kind,subject")
        ], prefer: "return=representation")
        struct Receipt: Decodable { let kind, subject: String }
        let rows = try JSONDecoder().decode([Receipt].self, from: data)
        guard rows.count == 1, rows[0].kind == report.kind, rows[0].subject == report.subject else {
            throw Notice("This report is no longer available to withdraw.")
        }
    }

    func relationship(_ target: String, blocking: Bool, enabled: Bool) async throws {
        guard let owner = account?.uuidString.lowercased(), owner != target else { throw Notice("Choose another artist.") }
        let table = "rest/v1/" + (blocking ? "tata_blocks" : "tata_follows")
        if enabled {
            _ = try await request(table, method: "POST", body: JSONEncoder().encode(["target":target]), prefer: "resolution=ignore-duplicates")
        } else {
            _ = try await request(table, method: "DELETE", query: [.init(name:"owner",value:"eq." + owner), .init(name:"target",value:"eq." + target)])
        }
    }

    func report(kind: String, subject: String, reason: String) async throws {
        guard let owner = account?.uuidString.lowercased() else { throw Notice("Sign in to report content.") }
        let subject = subject.lowercased()
        _ = try await request("rest/v1/tata_reports", method: "POST",
                              body: JSONEncoder().encode(["kind":kind, "subject":subject, "reason":reason]),
                              prefer: "resolution=ignore-duplicates")
        struct ReportStatus: Decodable { let status: String }
        let rows: [ReportStatus] = try await read("tata_reports", [
            .init(name: "select", value: "status"), .init(name: "owner", value: "eq." + owner),
            .init(name: "kind", value: "eq." + kind), .init(name: "subject", value: "eq." + subject)
        ])
        guard let record = rows.first else { throw Notice("Your report could not be confirmed. Try again.") }
        guard record.status == "open" else { throw Notice("This report has already been reviewed.") }
    }

    @MainActor
    func observeMessages(onChange: @escaping @MainActor () async -> Void) async {
        guard let account, Self.client.auth.currentUser?.id == account else { return }
        let channel = Self.client.channel("inbox-" + UUID().uuidString)
        let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: "tata_messages")
        do {
            try await channel.subscribeWithError()
            if !Task.isCancelled { await onChange() }
            for await _ in inserts {
                guard !Task.isCancelled, Self.client.auth.currentUser?.id == account else { break }
                await onChange()
            }
        } catch {
            // The existing pull-to-refresh and foreground reload remain available during disconnects.
        }
        await Self.client.removeChannel(channel)
    }

    func unreadCounts() async throws -> [String:Int] {
        struct Count: Decodable { let thread: String; let total: Int }
        let rows: [Count] = try await read("rpc/tata_unread", [])
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.thread, $0.total) })
    }

    func acknowledge(_ thread: String, message: String) async throws {
        _ = try await request("rest/v1/rpc/tata_mark_read", method: "POST",
                              body: JSONEncoder().encode(["p_thread":thread, "p_message":message]))
    }

    func deleteAccount(password: String) async throws {
        struct Receipt: Decodable { let deleted: Bool }
        let result = try await request("functions/v1/tata-community/delete-account", method: "POST",
                                       body: JSONEncoder().encode(["password": password]))
        guard try JSONDecoder().decode(Receipt.self, from: result).deleted else { throw Notice("Deletion was not confirmed.") }
    }
}

extension PortfolioStore {
    func refreshMessageRelationship(with thread: String) async throws {
        guard let peer = UUID(uuidString: thread), let account = service.account else { return }
        let revision = socialReadID
        let updated = try await service.relationships(with: peer)
        guard revision == socialReadID, !Task.isCancelled else { return }
        let me = account.uuidString.lowercased()
        let target = peer.uuidString.lowercased()
        let betweenUs: (FollowEdge) -> Bool = {
            ($0.owner == me && $0.target == target) || ($0.owner == target && $0.target == me)
        }
        let previous = follows.filter(betweenUs)
        if previous.count != updated.count || !updated.allSatisfy(previous.contains) {
            follows = follows.filter { !betweenUs($0) } + updated
        }
    }

    func refreshSocial() async throws {
        let readID = UUID()
        socialReadID = readID
        async let relations = service.relationships()
        async let excluded = service.blocked()
        async let reported = service.reports()
        let values = try await (relations, excluded, reported)
        guard socialReadID == readID else { return }
        if library.blockedIDs != values.1 || library.hiddenIDs != values.2 {
            try saveState { state in
                state.blockedIDs = values.1
                state.hiddenIDs = values.2
            }
        }
        follows = values.0
        blocks = values.1
        hiddenItems = values.2
        relationshipsLoaded = true
    }

    func setRelationship(_ target: String, blocking: Bool, enabled: Bool) async throws {
        guard socialWrites.insert(target).inserted else { throw Notice("An update for this artist is already in progress.") }
        defer { socialWrites.remove(target) }
        let displayName = artist(target).name
        try await service.relationship(target, blocking: blocking, enabled: enabled)
        socialReadID = UUID()
        if blocking {
            var updated = blocks
            if enabled { updated.insert(target) } else { updated.remove(target) }
            try saveState { state in
                var names = state.blockedNames ?? [:]
                names[target] = enabled ? displayName : nil
                state.blockedNames = names
                state.blockedIDs = updated
            }
            blocks = updated
        } else {
            let owner = library.profile.id
            follows.removeAll { $0.owner == owner && $0.target == target }
            if enabled { follows.append(FollowEdge(owner: owner, target: target)) }
        }
        if blocking {
            do { try await refreshCommunity(afterPublication: true) }
            catch is CancellationError { throw CancellationError() }
            catch {
                throw Notice(enabled ? "Artist blocked. Community content could not be refreshed."
                                     : "Artist unblocked. Community content could not be refreshed.")
            }
        } else { try await refreshSocial() }
    }

    func report(kind: String, subject: String, reason: String) async throws {
        try await service.report(kind: kind, subject: subject, reason: reason)
        socialReadID = UUID()
        let hidden = hiddenItems.union([subject.lowercased()])
        try saveState { $0.hiddenIDs = hidden }
        hiddenItems = hidden
    }

    func readThread(_ thread: String, message: String) async throws {
        try await service.acknowledge(thread, message: message)
        try await refreshUnreadCounts()
    }
}

struct ReportedContentView: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var rows: [ContentReport]?
    @State private var loadError: String?
    @State private var selection: ContentReport?
    @State private var confirming = false
    @State private var withdrawing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(title: "Reported content")
            if let loadError {
                Text(loadError)
                Button("Retry") { Task { await load() } }
            } else if let rows {
                if rows.isEmpty { Text("No reports yet.") }
                List(rows) { report in
                    VStack(alignment: .leading, spacing: 6) {
                        Text((report.comment_snapshot?.isReply == true ? "Reply" : report.kind.capitalized)
                             + " · " + report.status.capitalized).bold()
                        if report.kind == "comment" {
                            if let comment = report.comment_snapshot {
                                Text(verbatim: comment.byline).font(.subheadline.weight(.semibold))
                                    .accessibilityIdentifier("report.author." + report.id)
                                Text(verbatim: comment.text)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("report.text." + report.id)
                            } else {
                                Text("The original comment is unavailable.").foregroundStyle(.secondary)
                            }
                            Text("Your reason: " + report.reason).font(.subheadline).foregroundStyle(.secondary)
                        } else if report.isPublication {
                            if let publication = report.publication {
                                Text(verbatim: publication.title).font(.headline)
                                    .accessibilityIdentifier("report.title." + report.id)
                                Text(verbatim: publication.byline).font(.subheadline)
                                    .accessibilityIdentifier("report.author." + report.id)
                            } else {
                                Text(report.unavailablePublication).foregroundStyle(.secondary)
                            }
                            Text("Your reason: " + report.reason).font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text(report.subject).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                            Text(report.reason)
                        }
                        if let date = report.date { Text(date, style: .date).foregroundStyle(.secondary) }
                        if report.status == "open" {
                            Button("Withdraw report", role: .destructive) {
                                selection = report
                                confirming = true
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("report.withdraw." + report.id)
                        }
                    }.accessibilityElement(children: .contain)
                }.listStyle(.plain)
            } else {
                ProgressView("Loading reports")
            }
            Spacer(minLength: 0)
        }.padding(20).task { await load() }
            .disabled(withdrawing)
            .alert("Withdraw this report?", isPresented: $confirming) {
                Button("Cancel", role: .cancel) {}
                Button("Withdraw", role: .destructive) {
                    guard let report = selection else { return }
                    withdrawing = true
                    Task {
                        defer { withdrawing = false }
                        do {
                            try await store.service.withdraw(report)
                        } catch {
                            Alerts.show(error.localizedDescription)
                            await load()
                            return
                        }
                        rows?.removeAll { $0.id == report.id && $0.created_at == report.created_at }
                        do {
                            try await store.refreshSocial()
                            try await store.refreshCommunity(afterPublication: true)
                        } catch is CancellationError {
                            return
                        } catch {
                            Alerts.show("Your report was withdrawn. Community content could not be refreshed.")
                        }
                    }
                }
            } message: {
                if let comment = selection?.comment_snapshot {
                    Text(verbatim: comment.byline + "\n\n“" + comment.excerpt + "”")
                } else if let report = selection, report.isPublication {
                    if let publication = report.publication {
                        Text(verbatim: publication.title + "\n" + publication.byline)
                    } else {
                        Text(verbatim: report.unavailablePublication + "\n" + report.reason)
                    }
                }
            }
    }

    private func load() async {
        loadError = nil
        do { rows = try await store.service.reportHistory() }
        catch { if !Task.isCancelled { loadError = error.localizedDescription } }
    }
}

struct CommunityMenu: View {
    let kind: String
    let subject: String
    let author: String
    var onReport: (() -> Void)?
    var onBlocked: (() -> Void)?
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var reporting = false
    @State private var blocking = false
    @State private var reason = ""
    @State private var submitting = false
    private var buttonSize: CGFloat { kind == "comment" ? 48 : 44 }
    var body: some View {
        if author != store.library.profile.id {
            Menu {
                Button("Report", role: .destructive) {
                    if let onReport { onReport() } else { reporting = true }
                }
                Button("Block artist", role: .destructive) { blocking = true }
                    .disabled(store.socialWrites.contains(author))
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: buttonSize, height: buttonSize).contentShape(Rectangle())
            }
            .accessibilityLabel("More options")
            .disabled(submitting)
            .alert("Report this " + kind + "?", isPresented: $reporting) {
                TextField("Reason", text: $reason)
                Button("Cancel", role: .cancel) {}
                Button("Send report") {
                    let message = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !submitting, !message.isEmpty else { return }
                    submitting = true
                    Task {
                        defer { submitting = false }
                        do {
                            try await store.report(kind: kind, subject: subject, reason: String(message.prefix(500)))
                            reason = ""
                            route.moderationReceipt = .reported
                        } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                    }
                }.disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .alert(kind == "comment" ? "Block " + store.artist(author).name + "?" : "Block this artist?",
                   isPresented: $blocking) {
                Button("Cancel", role: .cancel) {}
                Button("Block artist", role: .destructive) {
                    Task {
                        do {
                            try await store.setRelationship(author, blocking: true, enabled: true)
                            route.path.removeAll()
                            if let onBlocked { onBlocked() } else { route.moderationReceipt = .blocked }
                        } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                    }
                }
            }
        }
    }
}

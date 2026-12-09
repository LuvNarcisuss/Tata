import Foundation
import Supabase

struct ServiceReceipt: Decodable {
    var clientID: UUID
    var id: String
    var status: String
}

enum AccountRegistration {
    enum OfferError: LocalizedError {
        case existingAccount
        var errorDescription: String? { "The email or password is incorrect." }
    }

    private struct Result: Decodable {
        var ticket: UUID?
        var id: UUID?
        var code: String?
    }

    static func offer(for email: String) async throws -> UUID {
        let result = try await call(["action": "prepare", "email": email])
        guard let ticket = result.ticket else { throw Notice("Registration is unavailable. Try again.") }
        return ticket
    }

    static func create(email: String, password: String, ticket: UUID) async throws -> UUID {
        let result = try await call(["action": "register", "email": email, "password": password,
                                     "ticket": ticket.uuidString])
        guard let id = result.id else { throw Notice("Registration could not be confirmed. Try signing in.") }
        return id
    }

    private static func call(_ fields: [String: String]) async throws -> Result {
        var request = URLRequest(url: CommunityService.url.appendingPathComponent("functions/v1/tata-account-entry"))
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue(CommunityService.key, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(fields)
        let (data, response) = try await URLSession.shared.data(for: request)
        let result = try? JSONDecoder().decode(Result.self, from: data)
        if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), let result { return result }
        switch result?.code {
        case "invalid_login": throw OfferError.existingAccount
        case "already_registered": throw Notice("This account already exists. Sign in with your password.")
        case "expired": throw Notice("Registration expired. Sign in again to start over.")
        case "limited": throw Notice("Too many attempts. Try again in ten minutes.")
        case "invalid_password": throw Notice("Choose a password with at least six characters and up to 72 bytes.")
        case "registration_rejected": throw Notice("Check your email and try a different password.")
        case "signup_closed": throw Notice("New accounts are currently unavailable.")
        default: throw Notice("The account service could not be reached. Try signing in again.")
        }
    }
}

enum DirectMessageRestriction: LocalizedError {
    case mutualFollowRequired

    var errorDescription: String? { "Follow each other to send direct messages." }
}

struct CommunityService {
    static let url = URL(string: Bundle.main.object(forInfoDictionaryKey: "TataSupabaseURL") as! String)!
    static let key = Bundle.main.object(forInfoDictionaryKey: "TataSupabaseKey") as! String
    static let client = SupabaseClient(supabaseURL: url, supabaseKey: key)
    let account: UUID?
    var available: Bool { account != nil }

    struct Publication: Encodable {
        var clientID: UUID
        var title: String
        var caption: String
        var medium: String
        var imageJPEG: Data
        var category: String?
    }
    struct Attachment: Codable {
        var workID: String
        var title: String
        var medium: String
        var imageJPEG: Data
        var artist: String?
        var caption: String?
        var category: String?
    }
    struct Letter: Encodable {
        var clientID: UUID
        var text: String
        var attachment: Attachment?
    }
    struct Incoming: Decodable {
        var id: String
        var clientID: UUID?
        var author: String
        var text: String
        var time: Date
        var attachment: Attachment?
        var status: String { "accepted" }
        enum CodingKeys: String, CodingKey {
            case id, clientID = "client_id", author, text = "body", time = "created_at", attachment
        }
    }
    struct PublishedWork: Decodable {
        var id: String
        var author: String
        var title: String
        var caption: String
        var medium: String
        var category: String?
        var preview: Data
        var image_path: String
        var created_at: Date
        func artwork() -> Artwork {
            Artwork(id: "published-" + id, title: title, medium: medium, category: category ?? "Painting", artist: author,
                    image: "", caption: caption, preview: preview, receipt: id, remoteImage: image_path, publishedAt: created_at)
        }
    }
    struct MarkRow: Codable { var item: String; var kind: String }

    func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [],
                         body: Data? = nil, prefer: String? = nil, key: UUID? = nil) async throws -> Data {
        let target = Self.url.appendingPathComponent(path)
        var components = URLComponents(url: target, resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            components.queryItems = query
            // PostgREST reads an unescaped plus in a query value as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 25
        request.setValue(Self.key, forHTTPHeaderField: "apikey")
        if let account {
            let session = try await Self.client.auth.session
            guard session.user.id == account else { throw CancellationError() }
            request.setValue("Bearer " + session.accessToken, forHTTPHeaderField: "Authorization")
        }
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let key { request.setValue(key.uuidString, forHTTPHeaderField: "Idempotency-Key") }
        let (bytes, response) = try await URLSession.shared.data(for: request)
        if let account, Self.client.auth.currentUser?.id != account { throw CancellationError() }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            if (response as? HTTPURLResponse)?.statusCode == 401 { throw Notice("Sign in again to continue.") }
            if (response as? HTTPURLResponse)?.statusCode == 403,
               (try? JSONDecoder().decode([String: String].self, from: bytes))?["code"] == "mutual_follow_required" {
                throw DirectMessageRestriction.mutualFollowRequired
            }
            throw Notice("The community request could not be completed. Try again.")
        }
        return bytes
    }

    func read<T: Decodable>(_ table: String, _ query: [URLQueryItem]) async throws -> T {
        let data = try await request("rest/v1/" + table, query: query)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let parser = ISO8601DateFormatter()
            parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = parser.date(from: value) { return date }
            parser.formatOptions = [.withInternetDateTime]
            guard let date = parser.date(from: value) else { throw Notice("A community date could not be read.") }
            return date
        }
        return try decoder.decode(T.self, from: data)
    }

    // UUID keyset traversal also works for a filtered directory or conversation.
    func pages<T: Decodable>(_ table: String, query: [URLQueryItem] = [],
                                     id: KeyPath<T, String>, pageSize: Int = 24) async throws -> [T] {
        var result: [T] = []
        var cursor: String?
        while true {
            var params = query + [.init(name: "order", value: "id.asc"), .init(name: "limit", value: String(pageSize))]
            if let cursor { params.append(.init(name: "id", value: "gt." + cursor)) }
            let rows: [T] = try await read(table, params)
            result.append(contentsOf: rows)
            guard rows.count == pageSize, let last = rows.last else { return result }
            cursor = last[keyPath: id]
        }
    }

    func artists() async throws -> [Artist] { try await pages("tata_artists", id: \.id) }
    func works() async throws -> [Artwork] {
        let rows: [PublishedWork] = try await pages("tata_works", query: [
            .init(name: "select", value: "id,author,title,caption,medium,category,preview,image_path,created_at")
        ], id: \.id)
        return rows.sorted { $0.created_at > $1.created_at }.map { $0.artwork() }
    }

    func ensureProfile(_ profile: Artist) async throws {
        _ = try await request("rest/v1/tata_artists", method: "POST", query: [.init(name: "on_conflict", value: "id")],
                              body: JSONEncoder().encode(profile), prefer: "resolution=ignore-duplicates")
    }
    func updateProfile(_ profile: Artist) async throws -> Artist {
        var fields: [String: Any] = ["name": profile.name, "handle": profile.handle, "bio": profile.bio, "portrait": profile.portrait]
        fields["portraitData"] = profile.portraitData?.base64EncodedString() as Any? ?? NSNull()
        let bytes = try await request("rest/v1/tata_artists", method: "PATCH",
                                      query: [.init(name: "id", value: "eq." + profile.id)],
                                      body: JSONSerialization.data(withJSONObject: fields), prefer: "return=representation")
        guard let updated = try JSONDecoder().decode([Artist].self, from: bytes).first, updated.id == profile.id else {
            throw Notice("Your profile could not be saved.")
        }
        return updated
    }

    func post<T: Encodable>(_ value: T, path: String, id: UUID, states: Set<String>) async throws -> ServiceReceipt {
        guard available else { throw Notice("Sign in to continue.") }
        let data = try await request("functions/v1/tata-community/" + path, method: "POST",
                                     body: JSONEncoder().encode(value), key: id)
        let receipt = try JSONDecoder().decode(ServiceReceipt.self, from: data)
        guard receipt.clientID == id, !receipt.id.isEmpty, states.contains(receipt.status) else {
            throw Notice("The service did not confirm this request.")
        }
        return receipt
    }

    func history(thread: String) async throws -> [Incoming] {
        guard let me = account?.uuidString.lowercased() else { return [] }
        let filter: URLQueryItem
        if thread == "circle" { filter = .init(name: "recipient", value: "is.null") }
        else if let peer = UUID(uuidString: thread)?.uuidString.lowercased() {
            filter = .init(name: "or", value: "(and(author.eq.\(me),recipient.eq.\(peer)),and(author.eq.\(peer),recipient.eq.\(me)))")
        } else { return [] }
        return try await pages("tata_messages", query: [filter, .init(name: "select", value: "id,client_id,author,body,created_at,attachment")], id: \.id)
    }

    struct MessagePreview: Decodable {
        var id: String
        var author: String
        var recipient: String?
        var body: String
        var title: String?
        var created_at: Date
        var text: String { body.isEmpty ? title ?? "Artwork" : body }
    }

    func conversationPreviews() async throws -> [String: MessagePreview] {
        guard let me = account?.uuidString.lowercased() else { return [:] }
        let rows: [MessagePreview] = try await pages("tata_messages", query: [
            .init(name: "select", value: "id,author,recipient,body,created_at,title:attachment->>title")
        ], id: \.id, pageSize: 200)
        var latest: [String: MessagePreview] = [:]
        for row in rows {
            let thread = row.recipient.map { $0 == me ? row.author : $0 } ?? "circle"
            if latest[thread].map({ $0.created_at >= row.created_at }) != true { latest[thread] = row }
        }
        return latest
    }

    struct Reactions: Decodable {
        let liked: Bool
        let saved: Bool
        let likes: Int
        let saves: Int
    }

    func reactions(for item: String) async throws -> Reactions {
        try await read("rpc/tata_item_reactions", [.init(name: "p_item", value: item)])
    }

    func marks(kind: String) async throws -> Set<String> {
        var values: Set<String> = []
        var cursor: String?
        while true {
            var query: [URLQueryItem] = [.init(name: "kind", value: "eq." + kind), .init(name: "order", value: "item.asc"),
                                         .init(name: "limit", value: "500"), .init(name: "select", value: "item,kind")]
            if let cursor { query.append(.init(name: "item", value: "gt." + cursor)) }
            let rows: [MarkRow] = try await read("tata_marks", query)
            values.formUnion(rows.map(\.item))
            guard rows.count == 500 else { return values }
            cursor = rows.last?.item
        }
    }
    func setMark(_ item: String, kind: String, enabled: Bool) async throws {
        if enabled {
            _ = try await request("rest/v1/tata_marks", method: "POST",
                                  body: JSONEncoder().encode(MarkRow(item: item, kind: kind)), prefer: "resolution=ignore-duplicates")
        } else {
            _ = try await request("rest/v1/tata_marks", method: "DELETE", query: [
                .init(name: "item", value: "eq." + item), .init(name: "kind", value: "eq." + kind)
            ])
        }
    }
    struct CommentRow: Decodable {
        var id: String; var author: String; var film: String; var text: String; var created_at: Date; var parent_id: UUID?
    }
    func comments(for item: String? = nil) async throws -> [CommunityComment] {
        let query = item.map { [URLQueryItem(name: "film", value: "eq." + $0)] } ?? []
        let rows: [CommentRow] = try await pages("tata_comments", query: query, id: \.id)
        return rows.sorted { $0.created_at < $1.created_at }.compactMap { row in
            UUID(uuidString: row.id).map { CommunityComment(id: $0, itemID: row.film, author: row.author, text: row.text, createdAt: row.created_at, parentID: row.parent_id) }
        }
    }
    func addComment(_ comment: CommunityComment) async throws -> CommunityComment {
        var value = ["id": comment.id.uuidString, "author": comment.author, "film": comment.itemID, "text": comment.text]
        value["parent_id"] = comment.parentID?.uuidString
        _ = try await request("rest/v1/tata_comments", method: "POST", body: JSONEncoder().encode(value),
                              prefer: "resolution=ignore-duplicates")
        let rows: [CommentRow] = try await read("tata_comments", [.init(name: "id", value: "eq." + comment.id.uuidString)])
        guard let row = rows.first, row.author == comment.author, row.film == comment.itemID,
              row.text == comment.text, row.parent_id == comment.parentID else {
            throw Notice("Your comment could not be confirmed. Try again.")
        }
        var confirmed = comment
        confirmed.createdAt = row.created_at
        return confirmed
    }
    func fullImage(_ path: String) async throws -> Data {
        try await request("storage/v1/object/authenticated/tata-artwork/" + path)
    }
}

import Foundation
import UIKit

struct Artist: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var handle: String
    var portrait: String
    var bio = ""
    var portraitData: Data?

    static func account(_ id: UUID) -> Artist {
        let key = id.uuidString.lowercased()
        let handle = "artist_" + key.replacingOccurrences(of: "-", with: "").prefix(20)
        return Artist(id: key, name: "Artist", handle: handle, portrait: "")
    }

    static let owner = Artist(
        id: "nora", name: "Nora Vale", handle: "noravale", portrait: "nora-vale",
        bio: "Still lifes, bright pigments and a daily sketch.")
    static let contacts = [
        Artist(id: "alma", name: "Alma Reed", handle: "almareed", portrait: "alma-reed"),
        Artist(id: "jun", name: "Jun Park", handle: "junpark", portrait: "jun-park"),
        Artist(id: "theo", name: "Theo Moss", handle: "theomoss", portrait: "theo-moss"),
    ]
}

struct Artwork: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var medium: String
    var category: String
    var artist: String
    var image: String
    var caption: String
    var preview: Data?
    var receipt: String?
    var sourceDrawing: UUID?
    var remoteImage: String?
    var publishedAt: Date?

    static let collection = [
        Artwork(
            id: "the-long-way", title: "The long way", medium: "India ink", category: "Manga", artist: "jun",
            image: "the-long-way", caption: "A quiet lane, drawn one roof tile at a time."),
        Artwork(
            id: "pinewater", title: "Pinewater", medium: "Watercolor", category: "Painting", artist: "theo",
            image: "pinewater", caption: "Pines leaning over the water in the morning mist."),
        Artwork(
            id: "lemon-check", title: "Lemon check", medium: "Gouache", category: "Painting", artist: "nora",
            image: "lemon-check", caption: "Three lemons and a blue checkered cloth."),
        Artwork(
            id: "red-collar", title: "Red Collar", medium: "Gouache", category: "Portraits", artist: "alma",
            image: "red-collar",
            caption: "A portrait in warm reds and cool shadows.\nI left the collar in bare paper to catch the light."),
        Artwork(
            id: "poppy-study", title: "Poppy study", medium: "Gouache", category: "Painting", artist: "nora",
            image: "poppy-study", caption: "Poppies from my desk, in a blue jug."),
        Artwork(
            id: "red-chair", title: "Red chair", medium: "Gouache", category: "Painting", artist: "nora",
            image: "red-chair", caption: "An afternoon shadow under the studio chair."),
        Artwork(
            id: "studio-light", title: "Studio light", medium: "Watercolor", category: "Painting", artist: "jun",
            image: "studio-light", caption: "A sketch of the studio this morning."),
    ]
}

struct MessageDraft: Codable, Equatable {
    var id = UUID()
    var text = ""
    var attachment: Artwork?
}

struct InboxPreference: Codable, Equatable {
    var isPinned = false
    var isMarkedUnread = false
    var hiddenThrough: Date?

    func includes(latest: Date?) -> Bool {
        guard let hiddenThrough else { return true }
        return (latest ?? .distantPast) > hiddenThrough
    }
}

struct ChatEntry: Identifiable, Codable {
    enum State: String, Codable { case archive, unsent, accepted, delivered }
    var id = UUID()
    var thread: String
    var author: String
    var body: String
    var time: Date
    var attachment: Artwork?
    var attachmentVersion: Int?
    var status: State
    var receipt: String?
    var hasServerTime: Bool?

    static let archive: [ChatEntry] = {
        func entry(_ thread: String, _ artist: String, _ text: String, _ minutes: Int, _ attachment: Artwork? = nil)
            -> ChatEntry
        {
            let suffix = String(format: "%012d", minutes)
            let id = UUID(uuidString: "6B1CE090-8C3D-46A5-AC54-" + suffix)!
            return ChatEntry(
                id: id, thread: thread, author: artist, body: text,
                time: Date(timeIntervalSince1970: 1_780_272_000 + Double(minutes * 60)), attachment: attachment,
                status: .archive)
        }
        return [
            entry("alma", "alma", "How are the poppies coming along?", 588),
            entry(
                "alma", "nora", "Trying a warmer red this time.", 616,
                Artwork(
                    id: "poppy-first-pass", title: "Poppy study", medium: "Gouache", category: "Painting",
                    artist: "nora", image: "poppy-underdrawing", caption: "A first pass at the poppies on my desk.")),
            entry("alma", "alma", "That red is perfect for the petals.", 624),
            entry("jun", "jun", "Want to see the next panel?", 552),
            entry("theo", "theo", "I used a flat brush for the cliffs.", 510),
            entry("circle", "jun", "A sketch of the studio this morning.", 555, Artwork.collection.last),
            entry("circle", "alma", "You caught the light on the brushes.", 566),
        ]
    }()
}

struct CommunityComment: Codable, Identifiable, Equatable {
    var id = UUID()
    var itemID: String
    var author: String
    var text: String
    var createdAt: Date?
    var parentID: UUID?
    var local = false

    enum CodingKeys: String, CodingKey {
        case id, author, text, createdAt, parentID, local
        case itemID = "film"
    }
}

struct Film: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var author: String
    var caption: String
    var poster: String
    var thumbnail: Data?
    var objectPath: String?
    var filename: String?
    var publishedAt: Date?
    static let coast = Film(
        id: "cobalt-coast", title: "Cobalt coast", author: "theo",
        caption: "Building the cove in three layers of gouache.", poster: "cobalt-coast")
}

struct Library: Codable {
    var version = 1
    var profile = Artist.owner
    var saved: Set<String> = ["red-collar", "the-long-way", "pinewater"]
    var liked: Set<String> = []
    var blockedIDs: Set<String>?
    var hiddenIDs: Set<String>?
    var blockedNames: [String:String]?
    var cachedWorks: [Artwork]?
    var sharedFilms: [Film]?
    var messages = ChatEntry.archive
    var inboxPreferences: [String: InboxPreference]?
    var published: [Artwork] = []
    var films: [Film] = [.coast]
    var comments = [
        CommunityComment(
            id: UUID(uuidString: "7BFDE822-6EAE-4403-B7B5-000000000001")!, itemID: Film.coast.id, author: "alma",
            text: "That blue against the roof tiles!"),
        CommunityComment(
            id: UUID(uuidString: "7BFDE822-6EAE-4403-B7B5-000000000002")!, itemID: Film.coast.id, author: "jun",
            text: "Love the shape of those shadows."),
        CommunityComment(
            id: UUID(uuidString: "7BFDE822-6EAE-4403-B7B5-000000000003")!, itemID: Film.coast.id, author: "nora",
            text: "The dry brush marks feel like sea foam."),
    ]
}

struct Notice: LocalizedError {
    var errorDescription: String? { message }
    let message: String
    init(_ message: String) { self.message = message }
}

@MainActor
enum Alerts {
    static func show(_ message: String) {
        guard
            let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                $0.activationState == .foregroundActive
            }),
            var controller = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        else { return }
        while let next = controller.presentedViewController { controller = next }
        guard !(controller is UIAlertController) else { return }
        let alert = UIAlertController(title: "Tata", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        controller.present(alert, animated: true)
    }
}

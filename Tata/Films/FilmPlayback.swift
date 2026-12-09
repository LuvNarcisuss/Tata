import AVFoundation
import SwiftUI

@MainActor
final class FilmPlayback: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var readyFilmID: String?
    private var ready: Bool { readyFilmID != nil }
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var playing = false
    @Published private(set) var unavailable = false
    @Published var muted = false { didSet { player.isMuted = muted } }
    private var wantsPlay = true
    private var suspended = false
    private var observer: Any?
    private var completion: NSObjectProtocol?
    private var status: NSKeyValueObservation?
    private var rate: NSKeyValueObservation?
    private var generation = UUID()

    func clear() {
        generation = UUID()
        player.pause()
        status?.invalidate()
        rate?.invalidate()
        if let observer { player.removeTimeObserver(observer) }
        if let completion { NotificationCenter.default.removeObserver(completion) }
        observer = nil
        completion = nil
        player.replaceCurrentItem(with: nil)
        readyFilmID = nil
        unavailable = false
        playing = false
        duration = 0
        elapsed = 0
        wantsPlay = true
    }

    func load(_ url: URL?, for filmID: String) async {
        clear()
        guard let url else { return }
        let token = generation
        do {
            let asset = AVURLAsset(url: url)
            guard try await asset.load(.isPlayable), !(try await asset.loadTracks(withMediaType: .video)).isEmpty else {
                throw Notice("This video cannot be played.")
            }
            let seconds = try await asset.load(.duration).seconds
            guard seconds.isFinite, seconds > 0 else { throw Notice("The film duration is unavailable.") }
            guard token == generation && !Task.isCancelled else { return }
            let item = AVPlayerItem(asset: asset)
            player.replaceCurrentItem(with: item)
            player.isMuted = muted
            status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    switch item.status {
                    case .readyToPlay:
                        self.duration = seconds
                        self.readyFilmID = filmID
                        self.reconcile()
                    case .failed:
                        self.readyFilmID = nil
                        self.unavailable = true
                        self.player.pause()
                    default: break
                    }
                }
            }
            rate = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    self.playing = player.timeControlStatus == .playing
                }
            }
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) {
                [weak self] time in
                Task { @MainActor in
                    guard let self, self.generation == token, time.seconds.isFinite else { return }
                    self.elapsed = min(seconds, max(0, time.seconds))
                }
            }
            completion = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    self.seek(0)
                    self.reconcile()
                }
            }
        } catch {
            if token == generation && !Task.isCancelled { unavailable = true }
        }
    }

    func toggle() {
        wantsPlay.toggle()
        reconcile()
    }
    func suspend(_ value: Bool) {
        suspended = value
        reconcile()
    }
    func seek(_ value: Double) {
        guard ready else { return }
        player.seek(
            to: CMTime(seconds: min(duration, max(0, value)), preferredTimescale: 600), toleranceBefore: .zero,
            toleranceAfter: .zero)
    }

    private func reconcile() {
        if ready && wantsPlay && !suspended { player.play() } else { player.pause() }
    }
}

final class FilmLayer: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var video: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct FilmSurface: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> FilmLayer {
        let view = FilmLayer()
        view.video.videoGravity = .resizeAspectFill
        view.video.player = player
        return view
    }
    func updateUIView(_ view: FilmLayer, context: Context) { view.video.player = player }
    static func dismantleUIView(_ uiView: FilmLayer, coordinator: ()) { uiView.video.player = nil }
}

extension PortfolioStore {
    func playableSource(for film: Film) async throws -> URL? {
        guard film.objectPath != nil else { return source(for: film) }
        guard let id = UUID(uuidString: film.id) else { throw Notice("This film is unavailable.") }
        let directory = folder.appendingPathComponent("PlaybackCache", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var cache = directory
        var metadata = URLResourceValues()
        metadata.isExcludedFromBackup = true
        try cache.setResourceValues(metadata)
        let destination = directory.appendingPathComponent(id.uuidString + ".mp4")
        if FileManager.default.fileExists(atPath: destination.path) { return destination }
        guard let signed = try await service.filmURL(film) else { throw Notice("This film is unavailable.") }
        let (download, response) = try await URLSession.shared.download(from: signed)
        defer { try? FileManager.default.removeItem(at: download) }
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let size = try download.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              (12...52_428_800).contains(size) else { throw Notice("The movie could not be downloaded.") }
        let file = try FileHandle(forReadingFrom: download)
        let header = try file.read(upToCount: 12)
        try file.close()
        guard header?.dropFirst(4).prefix(4) == Data("ftyp".utf8) else { throw Notice("The downloaded movie is invalid.") }
        let entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])
        let sizes = try entries.map { ($0, try $0.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])) }
        var total = sizes.reduce(size) { $0 + ($1.1.fileSize ?? 0) }
        for entry in sizes.sorted(by: { ($0.1.contentModificationDate ?? .distantPast) < ($1.1.contentModificationDate ?? .distantPast) }) {
            if total <= 150 * 1024 * 1024 { break }
            try FileManager.default.removeItem(at: entry.0)
            total -= entry.1.fileSize ?? 0
        }
        if !FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.moveItem(at: download, to: destination)
        }
        return destination
    }

    func source(for film: Film) -> URL? {
        if let filename = film.filename {
            return folder.appendingPathComponent("Films").appendingPathComponent(filename)
        }
        return Bundle.main.url(forResource: film.id, withExtension: "mp4")
    }

    func importFilm(_ source: URL) async throws -> Film {
        let scope = source.startAccessingSecurityScopedResource()
        defer { if scope { source.stopAccessingSecurityScopedResource() } }
        let id = UUID().uuidString
        let directory = folder.appendingPathComponent("Films", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(id).appendingPathExtension(source.pathExtension)
        do {
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.copyItem(at: source, to: file)
            }.value
            let asset = AVURLAsset(url: file)
            guard try await asset.load(.isPlayable), !(try await asset.loadTracks(withMediaType: .video)).isEmpty else {
                throw Notice("Choose a playable video file.")
            }
            let seconds = try await asset.load(.duration).seconds
            guard seconds.isFinite && seconds > 0 else { throw Notice("This video has no playable timeline.") }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 760, height: 1080)
            let frame = try await generator.image(at: CMTime(seconds: min(seconds / 3, 1), preferredTimescale: 600))
            let cover = UIImage(cgImage: frame.image).jpegData(compressionQuality: 0.85)
            let film = Film(
                id: id, title: source.deletingPathExtension().lastPathComponent,
                author: library.profile.id, caption: "From your studio", poster: "", thumbnail: cover,
                filename: file.lastPathComponent)
            try saveState { $0.films.append(film) }
            return film
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }
}

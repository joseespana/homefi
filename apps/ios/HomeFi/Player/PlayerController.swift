import AVFoundation
import MediaPlayer
import UIKit

/// Something the player can play: a file of the library or a Tidal track
/// (fetched to a local file by the core right before it plays).
struct PlayItem: Identifiable, Equatable {
    enum Source: Equatable {
        case file(String)
        case tidal(String)
    }

    let id = UUID()
    let source: Source
    let title: String
    let artist: String
    let album: String
    let genre: String
    let durationMs: UInt64?
    /// `FLAC · 24-bit / 96 kHz`, `Lossless`, ...
    let quality: String?
    let coverURL: URL?

    static func == (a: PlayItem, b: PlayItem) -> Bool { a.id == b.id }
}

extension PlayItem {
    init(_ t: LibraryTrack) {
        self.init(source: .file(t.path), title: t.title, artist: t.artist, album: t.album, genre: t.genre,
                  durationMs: t.durationMs, quality: t.quality, coverURL: nil)
    }

    init(_ h: SearchHit) {
        self.init(source: .tidal(h.id), title: h.title, artist: h.artist, album: h.album, genre: "",
                  durationMs: h.durationMs, quality: h.quality, coverURL: h.coverUrl.flatMap(URL.init(string:)))
    }
}

/// The queue and AVPlayer, plus the lock screen / Control Center controls.
@MainActor
@Observable
final class PlayerController {
    private(set) var queue: [PlayItem] = []
    private(set) var index = -1
    private(set) var isPlaying = false
    private(set) var isLoading = false
    private(set) var positionMs: Double = 0
    private(set) var durationMs: Double = 0
    var error: String?

    var current: PlayItem? { queue.indices.contains(index) ? queue[index] : nil }

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Brought back paused (see `restore`): Play loads the song and starts at this second.
    @ObservationIgnored private var cueMs: Double?
    @ObservationIgnored private var lastSavedMs: Double = 0

    init(engine: HomefiEngine?) {
        self.engine = engine
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, (note.object as? AVPlayerItem) === self.player.currentItem else { return }
                self.next()
            }
        }
        setUpRemoteCommands()
        restore()
    }

    // MARK: - queue

    func play(_ items: [PlayItem], at start: Int = 0, shuffle: Bool = false) {
        guard !items.isEmpty else { return }
        queue = shuffle ? items.shuffled() : items
        load(shuffle ? 0 : min(max(start, 0), items.count - 1))
    }

    /// Adds after the current song (`next`) or at the end.
    func enqueue(_ items: [PlayItem], next: Bool) {
        if current == nil { return play(items) }
        queue.insert(contentsOf: items, at: next ? index + 1 : queue.count)
        saveResume()
    }

    func skip(to i: Int) {
        guard queue.indices.contains(i) else { return }
        load(i)
    }

    func next() {
        if index + 1 < queue.count { load(index + 1) } else { player.pause(); player.seek(to: .zero); isPlaying = false; updateNowPlaying() }
    }

    func previous() {
        if positionMs > 3000 || index == 0 { seek(to: 0) } else { load(index - 1) }
    }

    func toggle() {
        guard current != nil else { return }
        // brought back paused: nothing is loaded yet
        if let cue = cueMs, player.currentItem == nil {
            cueMs = nil
            return load(index, from: cue)
        }
        if isPlaying { player.pause() } else { activate(); player.play() }
        isPlaying.toggle()
        updateNowPlaying()
        saveResume()
    }

    func seek(to ms: Double) {
        if cueMs != nil, player.currentItem == nil {
            cueMs = ms
            positionMs = ms
            return
        }
        player.seek(to: CMTime(seconds: ms / 1000, preferredTimescale: 1000))
        positionMs = ms
        updateNowPlaying()
        saveResume()
    }

    // MARK: - loading

    private func load(_ i: Int, from startMs: Double = 0) {
        index = i
        cueMs = nil
        positionMs = startMs
        durationMs = Double(queue[i].durationMs ?? 0)
        let item = queue[i]
        loadTask?.cancel()
        isLoading = true
        updateNowPlaying()
        loadTask = Task {
            do {
                let url = try await self.resolve(item)
                guard !Task.isCancelled, self.current == item else { return }
                self.player.replaceCurrentItem(with: AVPlayerItem(url: url))
                if startMs > 0 { await self.player.seek(to: CMTime(seconds: startMs / 1000, preferredTimescale: 1000)) }
                self.activate()
                self.player.play()
                self.isPlaying = true
            } catch {
                guard !Task.isCancelled else { return }
                self.error = "\(item.title): \(error.localizedDescription)"
                self.isPlaying = false
            }
            self.isLoading = false
            self.updateNowPlaying()
            self.saveResume()
        }
    }

    private func resolve(_ item: PlayItem) async throws -> URL {
        switch item.source {
        case .file(let path):
            return URL(fileURLWithPath: path)
        case .tidal(let id):
            guard let engine else { throw PlayerError.noCore }
            try FileManager.default.createDirectory(at: Folders.streamCache, withIntermediateDirectories: true)
            let path = try await engine.fetchStream(trackId: id, cacheDir: Folders.streamCache.path, quality: nil)
            // keep the cache bounded (2 GB and the set days, like Android), never the song about to play
            _ = trimStreamCache(
                cacheDir: Folders.streamCache.path, maxBytes: 2 << 30, keep: [path],
                maxAgeDays: UInt32(max(0, SettingsStore.savedStreamCacheDays))
            )
            return URL(fileURLWithPath: path)
        }
    }

    private func activate() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func tick(_ time: CMTime) {
        guard current != nil else { return }
        positionMs = max(0, time.seconds * 1000)
        if isPlaying, abs(positionMs - lastSavedMs) >= Self.saveEveryMs { saveResume() }
        if let d = player.currentItem?.duration.seconds, d.isFinite, d > 0 { durationMs = d * 1000 }
    }

    // MARK: - resume where you left off

    /// While playing, the second is saved this often.
    private static let saveEveryMs: Double = 10_000
    private static var resumeFile: String {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("resume.json").path
    }

    /// What was playing, paused where it was (the core's rule: a gone file falls back to its Tidal song).
    private func restore() {
        guard SettingsStore.savedResumePlayback, let saved = loadResumeQueue(file: Self.resumeFile) else { return }
        let items = saved.songs.compactMap { song -> PlayItem? in
            let source: PlayItem.Source
            if let path = song.path { source = .file(path) } else if let id = song.tidalId { source = .tidal(id) } else { return nil }
            return PlayItem(source: source, title: song.title, artist: song.artist, album: song.album, genre: "",
                            durationMs: song.durationMs, quality: nil, coverURL: song.coverUrl.flatMap(URL.init(string:)))
        }
        guard !items.isEmpty else { return }
        queue = items
        index = min(Int(saved.index), items.count - 1)
        positionMs = Double(saved.positionMs)
        durationMs = Double(items[index].durationMs ?? 0)
        cueMs = positionMs
        updateNowPlaying()
    }

    /// Off the main thread; an empty queue (or the setting off) forgets it.
    private func saveResume() {
        lastSavedMs = positionMs
        let file = Self.resumeFile
        guard SettingsStore.savedResumePlayback else {
            Task.detached(priority: .utility) { try? clearResumeQueue(file: file) }
            return
        }
        let songs = queue.map { item -> ResumeSong in
            var path: String?, tidalId: String?
            switch item.source {
            case .file(let p): path = p
            case .tidal(let id): tidalId = id
            }
            return ResumeSong(path: path, tidalId: tidalId, title: item.title, artist: item.artist, album: item.album,
                              coverUrl: item.coverURL?.absoluteString, durationMs: item.durationMs)
        }
        let saved = ResumeQueue(songs: songs, index: UInt32(max(0, index)), positionMs: UInt64(max(0, positionMs)),
                                shuffle: false, repeat: "off")
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try? saveResumeQueue(file: file, queue: saved)
        }
    }

    // MARK: - lock screen

    private func setUpRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { if self?.isPlaying == false { self?.toggle() } }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { if self?.isPlaying == true { self?.toggle() } }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            MainActor.assumeIsolated { self?.seek(to: e.positionTime * 1000) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let item = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.artist,
            MPMediaItemPropertyAlbumTitle: item.album,
            MPMediaItemPropertyPlaybackDuration: durationMs / 1000,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: positionMs / 1000,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if case .file(let path) = item.source, let image = Covers.local(path) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

enum PlayerError: LocalizedError {
    case noCore
    var errorDescription: String? { String(localized: "The HomeFi core did not start") }
}

/// Embedded covers of local files, read once by the core and kept in memory.
enum Covers {
    private static let cache = NSCache<NSString, UIImage>()

    static func local(_ path: String) -> UIImage? {
        if let hit = cache.object(forKey: path as NSString) { return hit }
        guard let data = readCover(path: path), let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: path as NSString)
        return image
    }
}

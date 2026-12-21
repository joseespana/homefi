import AVFoundation
import MediaPlayer
import SwiftUI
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
    /// Tidal ids of the song's main artist and album, for "Go to artist / album". Only songs that
    /// come from a Tidal list carry them; the player asks the core (`trackLinks`) for the rest.
    let artistId: String?
    let albumId: String?

    init(source: Source, title: String, artist: String, album: String, genre: String, durationMs: UInt64?,
         quality: String?, coverURL: URL?, artistId: String? = nil, albumId: String? = nil) {
        self.source = source
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.durationMs = durationMs
        self.quality = quality
        self.coverURL = coverURL
        self.artistId = artistId
        self.albumId = albumId
    }

    static func == (a: PlayItem, b: PlayItem) -> Bool { a.id == b.id }

    /// The song's stable key, same as Android's media id: `file:<path>` or `tidal:<id>`.
    /// Two queue entries of the same song share it (unlike `id`).
    var mediaId: String {
        switch source {
        case .file(let path): "file:" + path
        case .tidal(let id): "tidal:" + id
        }
    }

    /// The Tidal id when it streams from Tidal.
    var tidalId: String? {
        if case .tidal(let id) = source { id } else { nil }
    }
}

extension PlayItem {
    init(_ t: LibraryTrack) {
        self.init(source: .file(t.path), title: t.title, artist: t.artist, album: t.album, genre: t.genre,
                  durationMs: t.durationMs, quality: t.quality, coverURL: nil)
    }

    /// A playlist (or ride) song: its file in the library when there is one, else its Tidal track;
    /// nil when it has neither. `localCopy` is usually `library.localCopy(path:isrc:)`.
    init?(entry: PlaylistEntry, localCopy: (_ path: String?, _ isrc: String?) -> LibraryTrack?) {
        let cover = entry.coverUrl.flatMap(URL.init(string:))
        if let track = localCopy(entry.localPath, entry.isrc) {
            self.init(source: .file(track.path), title: track.title, artist: track.artist, album: track.album,
                      genre: track.genre, durationMs: track.durationMs, quality: track.quality, coverURL: cover)
        } else if let id = entry.tidalId, !id.isEmpty {
            self.init(source: .tidal(id), title: entry.title, artist: entry.artist, album: entry.album, genre: "",
                      durationMs: entry.durationMs > 0 ? entry.durationMs : nil, quality: nil, coverURL: cover)
        } else {
            return nil
        }
    }

    init(_ h: SearchHit) {
        self.init(source: .tidal(h.id), title: h.title, artist: h.artist, album: h.album, genre: "",
                  durationMs: h.durationMs, quality: h.quality, coverURL: h.coverUrl.flatMap(URL.init(string:)),
                  artistId: h.artistId, albumId: h.albumId)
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
    /// The queue plays in a shuffled order (the songs after the one playing); `toggleShuffle` puts it back.
    private(set) var isShuffled = false
    private(set) var repeatMode: PlayerRepeatMode = .off

    var current: PlayItem? { queue.indices.contains(index) ? queue[index] : nil }

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let notes: Notes
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Brought back paused (see `restore`): Play loads the song and starts at this second.
    @ObservationIgnored private var cueMs: Double?
    @ObservationIgnored private var lastSavedMs: Double = 0
    /// Tidal fetches running or done, by track id: a prefetch and the play of the same song share one fetch.
    @ObservationIgnored private var streams: [String: Task<String, Error>] = [:]
    /// The stream files of the song playing and the ones prefetched after it (never trimmed).
    @ObservationIgnored private var keptStreams: [String: String] = [:]
    /// Whether the song being loaded starts playing when ready (a pause while it loads says no).
    @ObservationIgnored private var playWhenReady = true
    /// The queue's order before shuffling, to put it back; nil when not shuffled (or the shuffle came back from a save).
    @ObservationIgnored private var unshuffled: [PlayItem]?

    /// Tidal songs fetched ahead of the one playing, so the next ones start at once (Android `TidalStreams.AHEAD`).
    private static let prefetchAhead = 2
    /// The stream cache's size cap (same as Android).
    private static let streamCacheMaxBytes: UInt64 = 2 << 30

    /// A monotonic clock in milliseconds (never jumps with the wall clock), for ride timing.
    nonisolated static var nowMs: UInt64 { UInt64(ProcessInfo.processInfo.systemUptime * 1000) }
    nonisolated var nowMs: UInt64 { Self.nowMs }

    /// The key of the song playing (`file:<path>` / `tidal:<id>`), as Android's `currentMediaItem.mediaId`.
    var mediaId: String? { current?.mediaId }

    init(engine: HomefiEngine?, notes: Notes) {
        self.engine = engine
        self.notes = notes
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, (note.object as? AVPlayerItem) === self.player.currentItem else { return }
                self.songEnded()
            }
        }
        setUpRemoteCommands()
        restore()
    }

    // MARK: - queue

    func play(_ items: [PlayItem], at start: Int = 0, shuffle: Bool = false) {
        guard !items.isEmpty else { return }
        queue = shuffle ? items.shuffled() : items
        isShuffled = shuffle
        unshuffled = shuffle ? items : nil
        load(shuffle ? 0 : min(max(start, 0), items.count - 1))
    }

    /// Adds after the current song (`next`) or at the end.
    func enqueue(_ items: [PlayItem], next: Bool) {
        if current == nil { return play(items) }
        queue.insert(contentsOf: items, at: next ? index + 1 : queue.count)
        if var original = unshuffled {
            let at = next ? (current.flatMap { original.firstIndex(of: $0) }.map { $0 + 1 } ?? 0) : original.count
            original.insert(contentsOf: items, at: at)
            unshuffled = original
        }
        prefetch()
        saveResume()
    }

    /// Replaces the queue. `autoplay` false leaves it paused at the start of `start` (Play loads it),
    /// like a ride's preview before Start.
    func setQueue(_ items: [PlayItem], start: Int = 0, autoplay: Bool = true) {
        guard !items.isEmpty else { return stopAll() }
        queue = items
        // a ride (or a preview) plays its songs in order, once: shuffle and repeat are off, as on Android
        isShuffled = false
        unshuffled = nil
        repeatMode = .off
        let first = min(max(start, 0), items.count - 1)
        if autoplay { return load(first) }
        cue(at: first)
    }

    /// Leaves the song at `first` ready and paused at its start (Play loads it).
    private func cue(at first: Int) {
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        index = first
        isPlaying = false
        isLoading = false
        positionMs = 0
        durationMs = Double(queue[first].durationMs ?? 0)
        cueMs = 0
        updateNowPlaying()
        prefetch()
        saveResume()
    }

    /// Swaps one queue entry (a ride's swapped song). The one playing restarts with the new song if it was playing.
    func replace(at i: Int, with item: PlayItem) {
        guard queue.indices.contains(i) else { return }
        if let old = unshuffled?.firstIndex(of: queue[i]) { unshuffled?[old] = item }
        queue[i] = item
        if i == index {
            if isPlaying || isLoading { load(i) } else { player.replaceCurrentItem(with: nil); cueMs = 0; positionMs = 0; updateNowPlaying() }
        }
        prefetch()
        saveResume()
    }

    func play() {
        if !isPlaying { toggle() }
    }

    func pause() {
        if isPlaying { toggle() }
    }

    func skip(to i: Int) {
        guard queue.indices.contains(i) else { return }
        load(i)
    }

    /// The next song; after the last one it starts again with repeat All, else it stops at the start of the last.
    func next() { advance(wrapping: true) }

    private func advance(wrapping: Bool) {
        if index + 1 < queue.count {
            load(index + 1)
        } else if wrapping, repeatMode == .all, !queue.isEmpty {
            load(0)
        } else {
            loadTask?.cancel(); isLoading = false; player.pause(); player.seek(to: .zero); isPlaying = false; updateNowPlaying()
        }
    }

    /// The song reached its end by itself: again with repeat One, else the next one.
    private func songEnded() {
        guard repeatMode == .one else { return next() }
        player.seek(to: .zero)
        activate()
        player.play()
    }

    func previous() {
        if positionMs > 3000 { return seek(to: 0) }
        if index > 0 { return load(index - 1) }
        // the first song: with repeat All, back goes to the last one
        if repeatMode == .all, queue.count > 1 { load(queue.count - 1) } else { seek(to: 0) }
    }

    func toggle() {
        guard current != nil else { return }
        if isLoading {
            playWhenReady.toggle()
            isPlaying = playWhenReady
            return updateNowPlaying()
        }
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
        playWhenReady = true
        isPlaying = true
        updateNowPlaying()
        prefetch()
        loadTask = Task {
            do {
                let url = try await self.resolve(item)
                guard !Task.isCancelled, self.current == item else { return }
                self.player.replaceCurrentItem(with: AVPlayerItem(url: url))
                if startMs > 0 { await self.player.seek(to: CMTime(seconds: startMs / 1000, preferredTimescale: 1000)) }
                if self.playWhenReady {
                    self.activate()
                    self.player.play()
                }
                self.isPlaying = self.playWhenReady
            } catch HomefiError.Unplayable(let message) {
                // Tidal won't stream this one (or only as Dolby Atmos): say so and go on, like Android's SkipUnplayable
                guard !Task.isCancelled, self.current == item else { return }
                self.notes.post(message.isEmpty ? Humane.generic : message)
                self.isLoading = false
                // never wraps: a queue of only unplayable songs must not loop forever
                return self.advance(wrapping: false)
            } catch {
                guard !Task.isCancelled, self.current == item else { return }
                self.error = "\(item.title): \(Humane.message(for: error))"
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
            let path = try await stream(id)
            trimStreams()
            return URL(fileURLWithPath: path)
        }
    }

    /// The local file of a Tidal track, fetched by the core into the stream cache (or found there).
    /// One fetch per id at a time; a failed one is forgotten so it can be tried again.
    private func stream(_ id: String) async throws -> String {
        if let running = streams[id] {
            let path = try await running.value
            // the cache may have been cleared since (Settings → Clear cache)
            if FileManager.default.fileExists(atPath: path) { return path }
            if streams[id] == running { streams[id] = nil }
        }
        guard let engine else { throw PlayerError.noCore }
        let task = Task<String, Error> {
            try FileManager.default.createDirectory(at: Folders.streamCache, withIntermediateDirectories: true)
            return try await engine.fetchStream(trackId: id, cacheDir: Folders.streamCache.path, quality: nil)
        }
        streams[id] = task
        do {
            let path = try await task.value
            // still in the window (not dropped by a newer queue)
            if streams[id] == task { keptStreams[id] = path }
            return path
        } catch {
            if streams[id] == task { streams[id] = nil }
            throw error
        }
    }

    /// The Tidal ids of the song playing and the next `prefetchAhead`.
    private var streamWindow: [String] {
        guard queue.indices.contains(index) else { return [] }
        let last = min(queue.count - 1, index + Self.prefetchAhead)
        return queue[index...last].compactMap(\.tidalId)
    }

    /// Fetches the next Tidal songs in the background so they start at once; failures are left for
    /// their turn (an unplayable one is skipped then).
    private func prefetch() {
        let window = streamWindow
        // forget fetches outside the window: their files may be trimmed now
        let inWindow = Set(window)
        for id in streams.keys where !inWindow.contains(id) {
            streams[id] = nil
            keptStreams[id] = nil
        }
        let ahead = window.filter { $0 != current?.tidalId }
        guard engine != nil, !ahead.isEmpty else { return }
        Task {
            for id in ahead { _ = try? await self.stream(id) }
            self.trimStreams()
        }
    }

    /// Keeps the cache bounded (2 GB and the set days, like Android), never the songs playing or prefetched.
    private func trimStreams() {
        let keep = Array(keptStreams.values)
        let days = UInt32(max(0, SettingsStore.savedStreamCacheDays))
        let maxBytes = Self.streamCacheMaxBytes
        Task.detached(priority: .utility) {
            _ = trimStreamCache(cacheDir: Folders.streamCache.path, maxBytes: maxBytes, keep: keep, maxAgeDays: days)
        }
    }

    private func stopAll() {
        loadTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        queue = []
        index = -1
        isShuffled = false
        unshuffled = nil
        isPlaying = false
        isLoading = false
        positionMs = 0
        durationMs = 0
        cueMs = nil
        updateNowPlaying()
        saveResume()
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
        isShuffled = saved.shuffle
        repeatMode = Self.repeatMode(saved.repeat)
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
                                shuffle: isShuffled, repeat: repeatMode.saved)
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try? saveResumeQueue(file: file, queue: saved)
        }
    }

    // MARK: - queue editing, shuffle and repeat

    func removeFromQueue(at i: Int) {
        guard queue.indices.contains(i) else { return }
        guard queue.count > 1 else { return stopAll() }
        let removed = queue.remove(at: i)
        if let old = unshuffled?.firstIndex(of: removed) { unshuffled?.remove(at: old) }
        if i < index {
            index -= 1
            prefetch()
            saveResume()
        } else if i == index {
            // the song playing goes: the one after it takes its place (the last one's neighbour when it was last)
            let was = isPlaying || isLoading
            if i < queue.count, was { load(i) } else { cue(at: min(i, queue.count - 1)) }
        } else {
            prefetch()
            saveResume()
        }
    }

    /// Same contract as `List.onMove`. The song playing keeps playing and `index` follows it.
    func moveInQueue(from source: IndexSet, to destination: Int) {
        guard let playing = current else { return }
        queue.move(fromOffsets: source, toOffset: destination)
        index = queue.firstIndex(of: playing) ?? index
        prefetch()
        saveResume()
    }

    /// Android semantics: the song playing stays and the rest play in a random order; off puts the queue back.
    func toggleShuffle() {
        guard let playing = current else { return }
        if isShuffled {
            if let original = unshuffled, let at = original.firstIndex(of: playing) {
                queue = original
                index = at
            }
            unshuffled = nil
            isShuffled = false
        } else {
            unshuffled = queue
            queue = [playing] + queue.filter { $0 != playing }.shuffled()
            index = 0
            isShuffled = true
        }
        prefetch()
        saveResume()
    }

    /// Off, then all, then one.
    func cycleRepeat() {
        repeatMode = switch repeatMode {
        case .off: .all
        case .all: .one
        case .one: .off
        }
        saveResume()
    }

    private static func repeatMode(_ saved: String) -> PlayerRepeatMode {
        switch saved {
        case "all": .all
        case "one": .one
        default: .off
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

extension PlayerRepeatMode {
    /// The word the resume file keeps (the same as Android's).
    var saved: String {
        switch self {
        case .off: "off"
        case .all: "all"
        case .one: "one"
        }
    }
}

extension PlayerController: QueueEditing, ShuffleRepeatControlling {}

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

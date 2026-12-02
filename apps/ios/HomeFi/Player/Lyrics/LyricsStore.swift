import Foundation

// MARK: - Public API (the player's lyrics and the ride's karaoke use the same one)
//
//   let store: LyricsStore                       // one per app, in the environment
//   store.request(item.mediaId)                  // looks the song up unless it is cached or being looked up
//   store.state(for: item.mediaId)               // nil = never asked; .loading / .notFound / .failed(text) / .ready(Lyrics)
//   store.retry(item.mediaId)                    // after .failed
//
// A `Lyrics` is ready for the screen: `lineAt(ms)`, `timeOf(i)`, `nextSung`, `previousSung`, `endOf`.
// To draw karaoke anywhere (the ride included) use `KaraokeLinesView` in `LyricsView.swift`:
//
//   KaraokeLinesView(lyrics: lyrics, positionMs: player.positionMs, isPlaying: player.isPlaying,
//                    offsetMs: prefs.lyricsOffsetMs, palette: LyricsPalette.of(.classic), size: prefs.lyricsSize)
//
// It smooths the 4 Hz position the player reports into per-frame time by itself.

/// One line of a song; `timeMs` is when it starts (nil when the lyrics are not synced).
struct LyricsLine: Equatable, Sendable {
    let timeMs: Int64?
    let text: String
    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
}

/// A song's lyrics, ready for the player: line lookups by time are binary searches.
struct Lyrics: Equatable, Sendable {
    let lines: [LyricsLine]
    let synced: Bool
    let provider: String?
    private let times: [Int64]

    init(lines: [LyricsLine], synced: Bool, provider: String?) {
        self.lines = lines
        self.synced = synced
        self.provider = provider
        times = lines.map { $0.timeMs ?? 0 }
    }

    /// Nil when there is nothing to show (all lines blank).
    init?(_ song: SongLyrics) {
        let lines = song.lines.map { LyricsLine(timeMs: $0.timeMs.map { Int64(clamping: $0) }, text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if lines.allSatisfy(\.isBlank) { return nil }
        self.init(lines: lines, synced: song.synced && lines.allSatisfy { $0.timeMs != nil },
                  provider: song.provider.flatMap { $0.isEmpty ? nil : $0 })
    }

    /// The last line that started at or before `ms`; -1 before the first one (or when not synced).
    func lineAt(_ ms: Int64) -> Int {
        guard synced, !lines.isEmpty else { return -1 }
        var lo = 0, hi = times.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if times[mid] <= ms { lo = mid + 1 } else { hi = mid }
        }
        return lo - 1
    }

    func timeOf(_ index: Int) -> Int64 { times[index] }

    /// The first line with words after `index` (-1 searches from the start); -1 when none.
    func nextSung(after index: Int) -> Int {
        var i = max(index + 1, 0)
        while i < lines.count { if !lines[i].isBlank { return i }; i += 1 }
        return -1
    }

    /// The last line with words before `index`; -1 when none.
    func previousSung(before index: Int) -> Int {
        var i = min(index - 1, lines.count - 1)
        while i >= 0 { if !lines[i].isBlank { return i }; i -= 1 }
        return -1
    }

    /// When line `index` is done being sung: when the next line starts, but no later than a guess
    /// from its length, so a line before a long instrumental does not crawl.
    func endOf(_ index: Int) -> Int64 {
        let start = times[index]
        let guess = min(max(1_200 + Int64(lines[index].text.count) * 110, 1_500), 9_000)
        let next = index + 1 < times.count ? times[index + 1] : Int64.max
        return min(next, start + guess)
    }
}

enum LyricsState: Equatable, Sendable {
    case loading
    /// The song has none (or there is no way to look).
    case notFound
    case failed(String)
    case ready(Lyrics)

    var lyrics: Lyrics? { if case .ready(let l) = self { l } else { nil } }
}

/// Lyrics of what plays, by media id, cached in memory: library files read their `.lrc` or lyrics tag
/// (`fileLyrics`, which also tries Tidal by ISRC), Tidal streams ask Tidal (`trackLyrics`).
/// The cache keeps the last `maxSongs` songs.
@MainActor
@Observable
final class LyricsStore {
    private(set) var states: [String: LyricsState] = [:]
    /// Oldest first, to drop the oldest song when the cache is full.
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private var loads: [String: Task<Void, Never>] = [:]

    private static let maxSongs = 60

    init(engine: HomefiEngine?) { self.engine = engine }

    func state(for mediaId: String) -> LyricsState? { states[mediaId] }

    /// Looks the song up unless it is cached (or being looked up); failures are tried again.
    func request(_ mediaId: String) {
        if let known = states[mediaId] {
            if case .failed = known {} else { return }
        }
        put(mediaId, .loading)
        loads[mediaId] = Task { [weak self] in
            let result = await self?.load(mediaId)
            guard let self, !Task.isCancelled, let result else { return }
            self.put(mediaId, result)
            self.loads[mediaId] = nil
        }
    }

    func retry(_ mediaId: String) {
        loads[mediaId]?.cancel()
        loads[mediaId] = nil
        states[mediaId] = nil
        order.removeAll { $0 == mediaId }
        request(mediaId)
    }

    private func load(_ mediaId: String) async -> LyricsState {
        guard let engine else { return .notFound }
        do {
            let found: SongLyrics?
            if mediaId.hasPrefix("tidal:") {
                found = try await engine.trackLyrics(trackId: String(mediaId.dropFirst("tidal:".count)))
            } else if mediaId.hasPrefix("file:") {
                found = try await engine.fileLyrics(path: String(mediaId.dropFirst("file:".count)))
            } else {
                found = nil
            }
            return found.flatMap(Lyrics.init).map(LyricsState.ready) ?? .notFound
        } catch {
            return .failed(Humane.message(for: error))
        }
    }

    private func put(_ mediaId: String, _ state: LyricsState) {
        order.removeAll { $0 == mediaId }
        order.append(mediaId)
        states[mediaId] = state
        while order.count > Self.maxSongs {
            let oldest = order.removeFirst()
            states[oldest] = nil
            loads[oldest]?.cancel()
            loads[oldest] = nil
        }
    }
}

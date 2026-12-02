import Foundation

/// The music in the app's Documents folder (copied in with Finder or the Files app, or downloaded
/// into `Folders.downloads`, which sits inside it).
@MainActor
@Observable
final class LibraryStore {
    private(set) var tracks: [LibraryTrack] = []
    private(set) var scanning = false
    /// The same tracks by file path and by ISRC, to find the local copy of a playlist or ride song.
    @ObservationIgnored private(set) var byPath: [String: LibraryTrack] = [:]
    @ObservationIgnored private(set) var byIsrc: [String: LibraryTrack] = [:]

    @ObservationIgnored private let engine: HomefiEngine?
    /// A scan was asked for while one ran (a download just finished): run once more after it.
    @ObservationIgnored private var rescanAsked = false

    init(engine: HomefiEngine?) {
        self.engine = engine
    }

    struct Album: Identifiable {
        var id: String { "\(artist)\u{1}\(title)" }
        let title: String
        let artist: String
        let tracks: [LibraryTrack]
    }

    var albums: [Album] {
        Dictionary(grouping: tracks) { "\($0.albumArtist.isEmpty ? $0.artist : $0.albumArtist)\u{1}\($0.album)" }
            .map { _, list in
                let first = list[0]
                return Album(title: first.album, artist: first.albumArtist.isEmpty ? first.artist : first.albumArtist,
                             tracks: list.sorted { ($0.discNumber, $0.trackNumber) < ($1.discNumber, $1.trackNumber) })
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var artists: [(name: String, tracks: [LibraryTrack])] {
        Dictionary(grouping: tracks) { $0.albumArtist.isEmpty ? $0.artist : $0.albumArtist }
            .map { ($0.key, $0.value.sorted { ($0.album, $0.trackNumber) < ($1.album, $1.trackNumber) }) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The file of this song in the library: by its path first, else by ISRC. Like Android's
    /// `LibraryRepository.localCopy`.
    func localCopy(path: String?, isrc: String?) -> LibraryTrack? {
        if let path, let track = byPath[path] { return track }
        if let isrc, let track = byIsrc[isrc] { return track }
        return nil
    }

    func localCopy(_ entry: PlaylistEntry) -> LibraryTrack? {
        localCopy(path: entry.localPath, isrc: entry.isrc)
    }

    /// The library as the core matches songs against it (a ride's local songs are found again by
    /// ISRC, artist and title). Android's `LibraryRepository.refs()`.
    func refs() -> [LibraryRef] {
        tracks.map {
            LibraryRef(path: $0.path, title: $0.title, artist: $0.artist, album: $0.album, isrc: $0.isrc,
                       durationMs: $0.durationMs, bpm: $0.bpm, genre: $0.genre)
        }
    }

    /// Reads the library again. Asked while a scan runs (a download finished), it runs once more after.
    func scan() async {
        guard let engine else { return }
        guard !scanning else {
            rescanAsked = true
            return
        }
        scanning = true
        repeat {
            rescanAsked = false
            let found = await engine.scanLibrary(roots: [Folders.music.path])
            apply(found)
        } while rescanAsked
        scanning = false
    }

    private func apply(_ found: [LibraryTrack]) {
        tracks = found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        byPath = Dictionary(tracks.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        byIsrc = Dictionary(tracks.compactMap { t in t.isrc.flatMap { $0.isEmpty ? nil : ($0, t) } },
                            uniquingKeysWith: { first, _ in first })
    }
}

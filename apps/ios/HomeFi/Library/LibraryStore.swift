import Foundation

/// A page of the Library tab's navigation stack (also opened from the player).
enum LibraryRoute: Hashable {
    /// An artist by the name it is filed under (`LibraryStore.artistName`).
    case artist(String)
    /// An album by its `LibraryStore.Album.id`.
    case album(String)
}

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
        var id: String { Self.key(artist: artist, title: title) }
        let title: String
        let artist: String
        /// The release year, when a song of the album has one.
        let year: UInt32?
        let tracks: [LibraryTrack]

        nonisolated static func key(artist: String, title: String) -> String { "\(artist)\u{1}\(title)" }
    }

    /// Who an album or a song is filed under: the album artist, else the song's artist.
    nonisolated static func artistName(_ t: LibraryTrack) -> String {
        t.albumArtist.isEmpty ? t.artist : t.albumArtist
    }

    /// The album a song belongs to (`Album.id`).
    nonisolated static func albumKey(_ t: LibraryTrack) -> String {
        Album.key(artist: artistName(t), title: t.album)
    }

    var albums: [Album] {
        Self.makeAlbums(tracks).sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var artists: [(name: String, tracks: [LibraryTrack])] {
        Dictionary(grouping: tracks, by: Self.artistName)
            .map { ($0.key, $0.value.sorted { ($0.album, $0.trackNumber) < ($1.album, $1.trackNumber) }) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// One album by its `Album.id`; nil when the library no longer has it.
    func album(key: String) -> Album? {
        Self.makeAlbums(tracks.filter { Self.albumKey($0) == key }).first
    }

    /// An artist's songs, album after album, each by disc and track.
    func tracks(byArtist name: String) -> [LibraryTrack] {
        tracks.filter { Self.artistName($0) == name }
            .sorted { ($0.album, $0.discNumber, $0.trackNumber) < ($1.album, $1.discNumber, $1.trackNumber) }
    }

    /// An artist's albums, newest first (unknown years last, then by title).
    func albums(byArtist name: String) -> [Album] {
        Self.makeAlbums(tracks.filter { Self.artistName($0) == name }).sorted { a, b in
            switch (a.year, b.year) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        }
    }

    /// Where the player's "Go to artist / album" lands for a file of the library; nil when it isn't one
    /// (or has no album).
    func route(_ target: PlayerLinkTarget, path: String) -> LibraryRoute? {
        guard let track = byPath[path] else { return nil }
        switch target {
        case .artist: return .artist(Self.artistName(track))
        case .album: return track.album.isEmpty ? nil : .album(Self.albumKey(track))
        }
    }

    private nonisolated static func makeAlbums(_ list: [LibraryTrack]) -> [Album] {
        Dictionary(grouping: list, by: albumKey).map { _, songs in
            let first = songs[0]
            return Album(title: first.album, artist: artistName(first), year: songs.lazy.compactMap(\.year).first,
                         tracks: songs.sorted { ($0.discNumber, $0.trackNumber) < ($1.discNumber, $1.trackNumber) })
        }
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

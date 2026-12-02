import Foundation

/// A song that was played: a library file or a Tidal stream. Like Android's `Recent`.
struct Recent: Codable, Identifiable, Equatable {
    /// `file:<path>` or `tidal:<id>`, the same key the player uses.
    let mediaId: String
    let title: String
    let artist: String
    let album: String
    let artworkUri: String?
    let playedAt: Double

    var id: String { mediaId }
    var tidalId: String? { mediaId.hasPrefix("tidal:") ? String(mediaId.dropFirst("tidal:".count)) : nil }
    var filePath: String? { mediaId.hasPrefix("file:") ? String(mediaId.dropFirst("file:".count)) : nil }
}

/// The last songs played, newest first, kept across launches for Home (Android's `Recents`).
@MainActor
@Observable
final class RecentsStore {
    nonisolated static let max = 60
    private static let key = "recents_items"

    private(set) var items: [Recent]
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        items = data.flatMap { try? JSONDecoder().decode([Recent].self, from: $0) } ?? []
    }

    func record(_ item: PlayItem) {
        let recent = Recent(
            mediaId: item.mediaId,
            title: item.title,
            artist: item.artist,
            album: item.album,
            artworkUri: item.coverURL?.absoluteString,
            playedAt: Date().timeIntervalSince1970 * 1000
        )
        items = Array(([recent] + items.filter { $0.mediaId != recent.mediaId }).prefix(Self.max))
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: Self.key) }
    }
}

/// What Home shows, decided without drawing anything (Android's `HomeRows.kt`).
enum HomeRows {
    static let recentSongsMax = 20
    static let recentAlbumsMax = 12
    static let playlistsMax = 20

    static func songs(_ recents: [Recent]) -> [Recent] { Array(recents.prefix(recentSongsMax)) }

    /// One entry per album, in the order they were last heard.
    static func albums(_ recents: [Recent]) -> [Recent] {
        var seen = Set<String>()
        return recents
            .filter { !$0.album.isEmpty && seen.insert("\($0.artist)\u{0}\($0.album)".lowercased()).inserted }
            .prefix(recentAlbumsMax).map { $0 }
    }

    enum Greeting { case morning, afternoon, evening }

    static func greeting(hour: Int) -> Greeting {
        switch hour {
        case 5...11: .morning
        case 12...18: .afternoon
        default: .evening
        }
    }
}

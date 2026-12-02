import Foundation

/// The playlists HomeFi made (a ride's songs, later chat, party and concert ones), kept as JSON by
/// the core in its own folder. Like Android's `HomePlaylists`; core calls run off the main actor.
@MainActor
@Observable
final class HomePlaylistsStore {
    /// Most recently updated first.
    private(set) var list: [HomePlaylist] = []
    @ObservationIgnored private var engine: HomefiEngine?

    /// The engine the views got from `AppModel`; set once, before the first `refresh()`.
    func use(_ engine: HomefiEngine?) {
        self.engine = engine
    }

    /// Reads the folder again (when the Playlists tab shows).
    func refresh() async {
        guard let engine else { return }
        list = await Task.detached(priority: .userInitiated) { engine.homePlaylists() }.value
    }

    /// Saves `playlist` (new, a rebuild or an undone delete). Returns the error text, or nil.
    func save(_ playlist: HomePlaylist) async -> String? {
        guard let engine else { return Humane.generic }
        do {
            try await Task.detached(priority: .userInitiated) { try engine.homePlaylistSave(playlist: playlist) }.value
            await refresh()
            return nil
        } catch {
            return Humane.message(for: error)
        }
    }

    /// Removes HomeFi's own file for `id`; the music isn't touched. Returns the error text, or nil.
    func delete(_ id: String) async -> String? {
        guard let engine else { return Humane.generic }
        do {
            _ = try await Task.detached(priority: .userInitiated) { try engine.homePlaylistDelete(id: id) }.value
            await refresh()
            return nil
        } catch {
            return Humane.message(for: error)
        }
    }
}

/// The `.m3u` playlist files in the music folders (Files → HomeFi), found with the core.
@MainActor
@Observable
final class FilePlaylistsStore {
    private(set) var list: [LocalPlaylist] = []

    func refresh() async {
        let root = Folders.music.path
        list = await Task.detached(priority: .utility) { findPlaylists(roots: [root]) }.value
    }
}

/// `3:45`, or `1:02:03` from an hour up.
func clockText(ms: UInt64) -> String {
    let seconds = Int(ms / 1000)
    let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

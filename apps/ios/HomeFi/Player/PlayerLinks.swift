import SwiftUI

/// What "Go to …" in the player opens.
enum PlayerLinkTarget: Equatable {
    case artist, album
}

/// The player's "Go to artist / album": a Tidal song opens its Tidal page on the Search tab, a file
/// opens its artist or album in the Library. A Tidal song that came without ids (a restored queue,
/// a ride, a HomeFi playlist, a recent) asks the core first while `resolving` spins; the answer is
/// dropped if the song changed meanwhile. NowPlayingView owns one and hands it to the layouts.
@MainActor
@Observable
final class PlayerLinks {
    /// The link being looked up (its button or name shows a spinner).
    private(set) var resolving: PlayerLinkTarget?

    @ObservationIgnored private var task: Task<Void, Never>?

    /// Whether `target` can open for `item` (a file must have an album to open one).
    func available(_ target: PlayerLinkTarget, for item: PlayItem?) -> Bool {
        guard let item else { return false }
        switch target {
        case .artist: return !item.artist.isEmpty || item.artistId != nil
        case .album: return !item.album.isEmpty || item.albumId != nil
        }
    }

    /// Opens `target` for the song playing, then `close()` (the player sheet goes away).
    func open(_ target: PlayerLinkTarget, model: AppModel, close: @escaping () -> Void) {
        guard resolving == nil, let item = model.player.current else { return }
        switch item.source {
        case .file(let path):
            guard let route = model.library.route(target, path: path) else {
                return model.notes.post(String(localized: "This song is no longer in your library", table: "Player"))
            }
            close()
            model.openLibrary(route)
        case .tidal(let trackId):
            if let route = Self.tidalRoute(target, artistId: item.artistId, albumId: item.albumId) {
                close()
                return model.openTidal(route)
            }
            guard let engine = model.engine else { return model.notes.post(Humane.generic) }
            resolving = target
            task = Task { [weak self] in
                let result: Result<TrackLinks, Error>
                do { result = .success(try await engine.trackLinks(trackId: trackId)) } catch { result = .failure(error) }
                guard let self, !Task.isCancelled else { return }
                self.resolving = nil
                self.task = nil
                // the song moved on while this was asked: its answer is about another song
                guard model.player.current?.id == item.id else { return }
                switch result {
                case .success(let links):
                    if let route = Self.tidalRoute(target, artistId: links.artistId, albumId: links.albumId) {
                        close()
                        model.openTidal(route)
                    } else {
                        model.notes.post(String(localized: "TIDAL has no page for this", table: "Player"))
                    }
                case .failure:
                    model.notes.post(String(localized: "You need a connection to open this on TIDAL", table: "Player"))
                }
            }
        }
    }

    /// Stops waiting (the song changed or the player closed). The core call may still finish; its answer is dropped.
    func cancel() {
        task?.cancel()
        task = nil
        resolving = nil
    }

    private static func tidalRoute(_ target: PlayerLinkTarget, artistId: String?, albumId: String?) -> TidalRoute? {
        switch target {
        case .artist: artistId.map(TidalRoute.artist)
        case .album: albumId.map(TidalRoute.album)
        }
    }
}

private struct PlayerLinksOpenKey: EnvironmentKey {
    static let defaultValue: ((PlayerLinkTarget) -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens the artist or album of the song playing; nil outside the player (names stay plain text).
    var openPlayerLink: ((PlayerLinkTarget) -> Void)? {
        get { self[PlayerLinksOpenKey.self] }
        set { self[PlayerLinksOpenKey.self] = newValue }
    }
}

/// "Artist · Album" in a player layout. With the `player_links` setting on (and inside the player)
/// each name is a button that opens its page; the layout's font and colour apply.
struct PlayerNames: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerLinks.self) private var links: PlayerLinks?
    @Environment(\.openPlayerLink) private var open
    let artist: String
    var album: String = ""
    var separator = " · "

    var body: some View {
        let tappable = tidal.prefs.playerLinks && open != nil
        HStack(spacing: 0) {
            if !artist.isEmpty { name(artist, .artist, tappable: tappable).layoutPriority(1) }
            if !artist.isEmpty && !album.isEmpty { Text(verbatim: separator) }
            if !album.isEmpty { name(album, .album, tappable: tappable) }
            if links?.resolving != nil {
                ProgressView().controlSize(.mini).padding(.leading, 6)
            }
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private func name(_ text: String, _ target: PlayerLinkTarget, tappable: Bool) -> some View {
        if tappable, let open {
            Button {
                Haptics.tap()
                open(target)
            } label: {
                Text(verbatim: text).truncationMode(.tail)
            }
            .buttonStyle(.plain)
            .disabled(links?.resolving != nil)
            .accessibilityHint(Text(target == .artist ? "Go to artist" : "Go to album", tableName: "Player"))
        } else {
            Text(verbatim: text)
        }
    }
}

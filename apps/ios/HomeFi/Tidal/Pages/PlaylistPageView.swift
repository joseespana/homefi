import SwiftUI

/// A Tidal playlist: its songs, paged.
struct PlaylistPageView: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    let uuid: String

    var body: some View {
        let route = TidalRoute.playlist(uuid)
        let key = ListKey.page(route)
        TidalPageHost(route: route) { content in
            if case .playlist(let page) = content {
                let playlist = page.info
                let tracks = page.tracks
                TidalHero(
                    cover: playlist.coverUrl,
                    title: playlist.title,
                    subtitle: String(localized: "\(tracks.count) songs", table: "Browse"),
                    hasTracks: !tracks.items.isEmpty,
                    busy: tidal.browser.fetchingAll.contains(key),
                    onPlay: { shuffle in await tidal.browser.play(key, shuffle: shuffle, on: player) },
                    onQueue: { next in await tidal.browser.queue(key, next: next, on: player) },
                    download: (playlist.title, "playlist/\(playlist.uuid)")
                ) {}
                if !tracks.items.isEmpty {
                    Section {
                        PagedRows(key: key, list: tracks) { i in
                            Task { await tidal.browser.play(key, start: i, on: player) }
                        }
                    } header: {
                        Text("Tracks", tableName: "Browse")
                    }
                }
            }
        }
        .navigationTitle(title)
    }

    private var title: String {
        if case .playlist(let page)? = tidal.browser.pages[.playlist(uuid)]?.value { page.info.title } else { "" }
    }
}

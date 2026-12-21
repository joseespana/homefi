import SwiftUI

/// An artist: the first popular songs (all with "Show all"), then albums, EPs and singles and the
/// releases they appear on, each as a grid with the year. Empty sections don't show.
struct ArtistPageView: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    let id: String
    @State private var allTopSongs = false

    var body: some View {
        TidalPageHost(route: .artist(id), round: true) { content in
            if case .artist(let artist) = content {
                let items = artist.topTracks.map(PlayItem.init)
                let limit = tidal.prefs.artistTopSongs
                let cut = limit != TidalPrefs.topSongsAll && artist.topTracks.count > limit
                TidalHero(
                    cover: artist.pictureUrl, coverSize: 120, round: true,
                    title: artist.name, subtitle: String(localized: "Top songs", table: "Browse"),
                    hasTracks: !items.isEmpty,
                    onPlay: { shuffle in player.play(items, shuffle: shuffle) },
                    onQueue: { next in player.enqueue(items, next: next) }
                ) {}
                TidalSection(
                    title: "Top songs",
                    hits: cut && !allTopSongs ? Array(artist.topTracks.prefix(limit)) : artist.topTracks,
                    play: { i in player.play(items, at: i) }
                )
                if cut { ShowAllRow(total: artist.topTracks.count, expanded: $allTopSongs) }
                TidalGrid(title: "Albums", hits: artist.albums, yearOnly: true)
                TidalGrid(title: "EPs and singles", hits: artist.epsAndSingles, yearOnly: true)
                TidalGrid(title: "Appears on", hits: artist.compilations)
            }
        }
        .navigationTitle(name)
    }

    private var name: String {
        if case .artist(let page)? = tidal.browser.pages[.artist(id)]?.value { page.name } else { "" }
    }
}

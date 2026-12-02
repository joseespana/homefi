import SwiftUI

/// An artist: top songs, albums, EPs and singles.
struct ArtistPageView: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    let id: String

    var body: some View {
        TidalPageHost(route: .artist(id), round: true) { content in
            if case .artist(let artist) = content {
                let items = artist.topTracks.map(PlayItem.init)
                TidalHero(
                    cover: artist.pictureUrl, coverSize: 120, round: true,
                    title: artist.name, subtitle: String(localized: "Top songs", table: "Browse"),
                    hasTracks: !items.isEmpty,
                    onPlay: { shuffle in player.play(items, shuffle: shuffle) },
                    onQueue: { next in player.enqueue(items, next: next) }
                ) {}
                TidalSection(title: "Top songs", hits: artist.topTracks)
                TidalShelf(title: "Albums", hits: artist.albums)
                TidalShelf(title: "EPs and singles", hits: artist.epsAndSingles)
            }
        }
        .navigationTitle(name)
    }

    private var name: String {
        if case .artist(let page)? = tidal.browser.pages[.artist(id)]?.value { page.name } else { "" }
    }
}

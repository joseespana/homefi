import SwiftUI

/// An album: its releases ("Other versions"), its songs (paged) and its copyright.
struct AlbumPageView: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    let id: String

    var body: some View {
        let route = TidalRoute.album(id)
        let key = ListKey.page(route)
        TidalPageHost(route: route) { content in
            if case .album(let page) = content {
                let album = page.info
                let tracks = page.tracks
                TidalHero(
                    cover: album.coverUrl,
                    title: album.title,
                    subtitle: [album.artist, album.year.map(String.init)].compactMap { $0 }.joined(separator: " · "),
                    explicit: album.explicit,
                    hasTracks: !tracks.items.isEmpty,
                    busy: tidal.browser.fetchingAll.contains(key),
                    onSubtitle: album.artistId.map { artist in { tidal.browser.path.append(.artist(artist)) } },
                    onPlay: { shuffle in await tidal.browser.play(key, shuffle: shuffle, on: player) },
                    onQueue: { next in await tidal.browser.queue(key, next: next, on: player) },
                    download: (album.title, "album/\(album.id)")
                ) {
                    AlbumVersionsLine(title: album.title, id: album.id, quality: album.quality, versions: tidal.browser.versions[album.id] ?? [])
                }
                if !tracks.items.isEmpty {
                    Section {
                        PagedRows(key: key, list: tracks) { i in
                            Task { await tidal.browser.play(key, start: i, on: player) }
                        }
                    } header: {
                        Text("Tracks", tableName: "Browse")
                    }
                }
                if tracks.complete, let copyright = album.copyright {
                    Text(copyright).font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
                }
            }
        }
        .navigationTitle(album?.title ?? "")
    }

    private var album: AlbumPage? {
        if case .album(let page)? = tidal.browser.pages[.album(id)]?.value { page.info } else { nil }
    }
}

/// Under an album's title: its quality and labels (Remastered 2023, Box set +209...), "Other
/// versions (N)" when Tidal has more releases, and a note when it's Dolby Atmos.
private struct AlbumVersionsLine: View {
    let title: String
    let id: String
    let quality: String?
    let versions: [AlbumVersionHit]
    @State private var picker = false

    var body: some View {
        let mine = versions.first { $0.id == id }
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if let quality { QualityBadge(quality) }
                if let mine { VersionLabels(version: mine, skip: quality) }
            }
            if versions.count > 1 {
                Button { picker = true } label: {
                    Label { Text("Other versions (\(versions.count - 1))", tableName: "Browse") } icon: { Image(systemName: "square.stack.3d.up") }
                }
                .buttonStyle(.borderless)
            }
            if mine?.atmos == true {
                Text("Dolby Atmos needs an Atmos device, and downloads skip Atmos tracks: pick a stereo version to keep it.", tableName: "Browse")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .sheet(isPresented: $picker) { AlbumVersionsSheet(title: title, versions: versions, current: id) }
    }
}

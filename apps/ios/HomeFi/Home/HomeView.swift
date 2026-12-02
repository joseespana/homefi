import SwiftUI

/// The main view: pick up where you left off. Ported from Android's HomeScreen.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(Notes.self) private var notes
    @State private var recents = RecentsStore()
    @State private var playlists = FilePlaylistsStore()

    var body: some View {
        let songs = HomeRows.songs(recents.items)
        let albums = HomeRows.albums(recents.items)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text(greetingKey, tableName: "Browse")
                        .font(.title2.bold())
                        .padding(.horizontal).padding(.top, 8).padding(.bottom, 4)
                    if model.trainTabVisible { TrainCard { model.tab = .train } }
                    if let last = recents.items.first {
                        ContinueCard(recent: last, cover: cover(last)) { play(last, in: recents.items) }
                        Shelf(title: "Recently played") {
                            ForEach(songs) { r in
                                Tile(cover: cover(r), title: r.title, subtitle: r.artist, cloud: r.tidalId != nil, icon: "play.fill") {
                                    play(r, in: recents.items)
                                }
                            }
                        }
                        if !albums.isEmpty {
                            Shelf(title: "Recent albums") {
                                ForEach(albums) { r in
                                    Tile(cover: cover(r), title: r.album, subtitle: r.artist, cloud: r.tidalId != nil, icon: "square.stack") {
                                        playAlbum(r)
                                    }
                                }
                            }
                        }
                    } else {
                        EmptyHome()
                    }
                    if !playlists.list.isEmpty {
                        Shelf(title: "Playlists") {
                            ForEach(playlists.list.prefix(HomeRows.playlistsMax), id: \.path) { p in
                                Tile(cover: p.tracks.first.map(CoverSource.file),
                                     title: p.name, subtitle: String(localized: "\(p.tracks.count) songs", table: "Browse"), cloud: false, icon: "music.note.list") {
                                    playPlaylist(p)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .navigationTitle(Text("Home", tableName: "Browse"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SettingsButton() }
            .task { await playlists.refresh() }
            .task(id: library.tracks.count) { await playlists.refresh() }
            // every song that starts is remembered for the shelves
            .onChange(of: player.current?.mediaId) { _, _ in
                if let item = player.current { recents.record(item) }
            }
        }
    }

    private var greetingKey: LocalizedStringKey {
        switch HomeRows.greeting(hour: Calendar.current.component(.hour, from: Date())) {
        case .morning: "Good morning"
        case .afternoon: "Good afternoon"
        case .evening: "Good evening"
        }
    }

    /// The song's own cover for library files, Tidal's for streamed ones.
    private func cover(_ r: Recent) -> CoverSource? {
        if let track = libraryTrack(r) { return .file(track.path) }
        return r.artworkUri.map(CoverSource.remote)
    }

    /// The recent song's file in the library. Its path can change when the app is updated (iOS moves
    /// its container), so a missing path is found again by title, artist and album.
    private func libraryTrack(_ r: Recent) -> LibraryTrack? {
        guard let path = r.filePath else { return nil }
        return library.byPath[path]
            ?? library.tracks.first { $0.title == r.title && $0.artist == r.artist && $0.album == r.album }
    }

    private func item(_ r: Recent) -> PlayItem? {
        if let id = r.tidalId {
            return PlayItem(source: .tidal(id), title: r.title, artist: r.artist, album: r.album, genre: "", durationMs: nil,
                            quality: nil, coverURL: r.artworkUri.flatMap(URL.init(string:)))
        }
        return libraryTrack(r).map(PlayItem.init)
    }

    private func play(_ r: Recent, in list: [Recent]) {
        let playable = list.compactMap(item)
        guard let start = playable.firstIndex(where: { $0.mediaId == item(r)?.mediaId }) else {
            notes.post(String(localized: "That song is not on this iPhone any more.", table: "Browse"))
            return
        }
        player.play(playable, at: start)
    }

    /// The album's copy in the library as a whole album when there is one, else the songs of it heard so far.
    private func playAlbum(_ r: Recent) {
        let local = library.tracks.filter {
            $0.album.caseInsensitiveCompare(r.album) == .orderedSame && $0.artist.caseInsensitiveCompare(r.artist) == .orderedSame
        }
        if !local.isEmpty {
            player.play(local.sorted { ($0.discNumber, $0.trackNumber) < ($1.discNumber, $1.trackNumber) }.map(PlayItem.init))
        } else {
            let heard = recents.items.filter { $0.album == r.album && $0.artist == r.artist }
            player.play(heard.compactMap(item))
        }
    }

    private func playPlaylist(_ p: LocalPlaylist) {
        let found = p.tracks.compactMap { library.byPath[$0] }
        if found.isEmpty {
            notes.post(String(localized: "None of this playlist's songs are on this iPhone.", table: "Browse"))
        } else {
            player.play(found.map(PlayItem.init))
        }
    }
}

/// Start a ride: the way into the Train tab.
private struct TrainCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: "figure.indoor.cycle").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start a ride", tableName: "Browse").font(.headline)
                    Text("Indoor cycling to the beat of your music", tableName: "Browse").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal).padding(.vertical, 6)
    }
}

private struct ContinueCard: View {
    let recent: Recent
    let cover: CoverSource?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HomeCover(source: cover, size: 72, icon: "music.note")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Continue listening", tableName: "Browse").font(.caption).foregroundStyle(.tint)
                    Text(recent.title).font(.headline).lineLimit(1)
                    Text([recent.artist, recent.album].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor, in: Circle())
                    .foregroundStyle(.white)
                    .accessibilityLabel(Text("Play", tableName: "Browse"))
            }
            .padding(12)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal).padding(.vertical, 8)
    }
}

private struct Shelf<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title, tableName: "Browse").font(.headline).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) { content() }.padding(.horizontal)
            }
        }
        .padding(.top, 16)
    }
}

private struct Tile: View {
    let cover: CoverSource?
    let title: String
    let subtitle: String
    /// Streamed from Tidal, not on the device.
    let cloud: Bool
    let icon: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    HomeCover(source: cover, size: 128, icon: icon)
                    if cloud {
                        Image(systemName: "cloud.fill").font(.caption).foregroundStyle(.tint).padding(6)
                            .accessibilityLabel(Text("Streaming from Tidal", tableName: "Browse"))
                    }
                }
                Text(title).font(.subheadline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 128, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

private struct EmptyHome: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.house").font(.system(size: 56)).foregroundStyle(.tint)
            Text("Play something from your library or Tidal and it will show up here.", tableName: "Browse")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
    }
}

/// Where a tile's picture comes from.
enum CoverSource {
    case file(String)
    case remote(String)
}

private struct HomeCover: View {
    let source: CoverSource?
    let size: CGFloat
    let icon: String

    var body: some View {
        switch source {
        case .file(let path)?: LocalCover(path: path, size: size)
        case .remote(let url)?: TidalCover(url: url, size: size, kind: .track, radius: 10)
        case nil: TidalCover(url: nil, size: size, kind: .track, radius: 10)
        }
    }
}

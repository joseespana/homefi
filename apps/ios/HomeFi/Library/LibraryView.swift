import SwiftUI

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppModel.self) private var model
    @State private var section = Section.songs
    @State private var madePlaylists = HomePlaylistsStore()
    @State private var filePlaylists = FilePlaylistsStore()

    enum Section: CaseIterable { case songs, albums, artists, playlists }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.libraryPath) {
            list
            .navigationTitle("Library")
            .navigationDestination(for: LibraryRoute.self) { route in LibraryPage(route: route) }
            .toolbar {
                SettingsButton()
                if !library.tracks.isEmpty {
                    Button("Shuffle", systemImage: "shuffle") {
                        player.play(library.tracks.map(PlayItem.init), shuffle: true)
                    }
                }
            }
            .refreshable {
                await library.scan()
                await refreshPlaylists()
            }
            .task {
                madePlaylists.use(model.engine)
                await refreshPlaylists()
            }
            // the playlists are read again whenever their tab shows
            .task(id: section) { if section == .playlists { await refreshPlaylists() } }
        }
    }

    private func refreshPlaylists() async {
        await madePlaylists.refresh()
        await filePlaylists.refresh()
    }

    private var list: some View {
        List {
            Picker("Show", selection: $section) {
                Text("Songs").tag(Section.songs)
                Text("Albums").tag(Section.albums)
                Text("Artists").tag(Section.artists)
                Text("Playlists", tableName: "Browse").tag(Section.playlists)
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            if section != .playlists && library.tracks.isEmpty {
                if library.scanning { ProgressView().frame(maxWidth: .infinity) } else { EmptyLibrary() }
            }
            switch section {
            case .playlists:
                PlaylistsTab(made: madePlaylists, files: filePlaylists)
            case .songs:
                let items = library.tracks.map(PlayItem.init)
                ForEach(Array(library.tracks.enumerated()), id: \.element.path) { i, t in
                    TrackRow(track: t).contentShape(Rectangle())
                        .onTapGesture { player.play(items, at: i) }
                        .contextMenu { QueueButtons(items: [items[i]]) }
                }
            case .albums:
                ForEach(library.albums) { album in
                    NavigationLink(value: LibraryRoute.album(album.id)) {
                        HStack(spacing: 12) {
                            LocalCover(path: album.tracks[0].path, size: 52)
                            VStack(alignment: .leading) {
                                Text(album.title).lineLimit(1)
                                Text(album.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            case .artists:
                ForEach(library.artists, id: \.name) { artist in
                    NavigationLink(artist.name, value: LibraryRoute.artist(artist.name))
                }
            }
        }
        .listStyle(.plain)
    }
}

/// An artist or album of the library, looked up again by name / key (the library may have changed,
/// or the player opened it). An artist shows album by album unless `library_artist_by_album` is off.
private struct LibraryPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(TidalStore.self) private var tidal
    let route: LibraryRoute

    var body: some View {
        switch route {
        case .album(let key):
            if let album = library.album(key: key) {
                TrackList(title: album.title, tracks: album.tracks)
            } else {
                NotInLibrary()
            }
        case .artist(let name):
            if tidal.prefs.libraryArtistByAlbum {
                let albums = library.albums(byArtist: name)
                if albums.isEmpty { NotInLibrary() } else { ArtistAlbums(name: name, albums: albums) }
            } else {
                let tracks = library.tracks(byArtist: name)
                if tracks.isEmpty { NotInLibrary() } else { TrackList(title: name, tracks: tracks) }
            }
        }
    }
}

/// A library artist, one section per album (cover, title, year, Play) with its songs by disc and track.
private struct ArtistAlbums: View {
    @Environment(PlayerController.self) private var player
    let name: String
    let albums: [LibraryStore.Album]

    var body: some View {
        let all = albums.flatMap(\.tracks).map(PlayItem.init)
        List {
            ForEach(albums) { album in
                let items = album.tracks.map(PlayItem.init)
                Section {
                    ForEach(Array(album.tracks.enumerated()), id: \.element.path) { i, t in
                        TrackRow(track: t).contentShape(Rectangle())
                            .onTapGesture { player.play(items, at: i) }
                            .contextMenu { QueueButtons(items: [items[i]]) }
                    }
                } header: {
                    AlbumHeader(album: album) { player.play(items) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(name)
        .toolbar {
            Button("Play", systemImage: "play.fill") { player.play(all) }
        }
    }
}

private struct AlbumHeader: View {
    let album: LibraryStore.Album
    let play: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            LocalCover(path: album.tracks[0].path, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title.isEmpty ? String(localized: "Unknown album") : album.title)
                    .font(.headline).foregroundStyle(.primary).lineLimit(1)
                if let year = album.year { Text(verbatim: String(year)).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Button("Play", systemImage: "play.circle.fill", action: play)
                .labelStyle(.iconOnly).font(.title2)
        }
        .textCase(nil)
        .padding(.vertical, 4)
    }
}

private struct NotInLibrary: View {
    var body: some View {
        ContentUnavailableView("Not in your library", systemImage: "music.note.list",
                               description: Text("It was moved or deleted. Pull down in Library to scan again."))
    }
}

/// Songs of an album or artist.
struct TrackList: View {
    @Environment(PlayerController.self) private var player
    let title: String
    let tracks: [LibraryTrack]

    var body: some View {
        let items = tracks.map(PlayItem.init)
        List(Array(tracks.enumerated()), id: \.element.path) { i, t in
            TrackRow(track: t).contentShape(Rectangle())
                .onTapGesture { player.play(items, at: i) }
                .contextMenu { QueueButtons(items: [items[i]]) }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .toolbar {
            Button("Play", systemImage: "play.fill") { player.play(items) }
        }
    }
}

struct QueueButtons: View {
    @Environment(PlayerController.self) private var player
    let items: [PlayItem]

    var body: some View {
        Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { player.enqueue(items, next: true) }
        Button("Add to queue", systemImage: "text.append") { player.enqueue(items, next: false) }
    }
}

struct TrackRow: View {
    let track: LibraryTrack

    var body: some View {
        HStack(spacing: 12) {
            LocalCover(path: track.path, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title.isEmpty ? URL(fileURLWithPath: track.path).lastPathComponent : track.title).lineLimit(1)
                Text("\(track.artist) · \(track.quality)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct LocalCover: View {
    let path: String
    let size: CGFloat
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task(id: path) {
            let p = path
            image = await Task.detached { Covers.local(p) }.value
        }
    }
}

private struct EmptyLibrary: View {
    var body: some View {
        ContentUnavailableView {
            Label("No music yet", systemImage: "music.note.list")
        } description: {
            Text("Connect the iPhone to your Mac, open Finder → iPhone → Files → HomeFi and drag your music there (or use the Files app). Then pull down to refresh.")
        }
    }
}

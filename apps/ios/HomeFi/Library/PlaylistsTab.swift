import SwiftUI

/// The Library's Playlists tab: what HomeFi made, then the playlist files found in the music folders.
struct PlaylistsTab: View {
    @Environment(LibraryStore.self) private var library
    let made: HomePlaylistsStore
    let files: FilePlaylistsStore

    var body: some View {
        if !made.list.isEmpty {
            Section {
                ForEach(made.list, id: \.id) { playlist in
                    NavigationLink {
                        HomePlaylistPage(playlist: playlist, store: made)
                    } label: {
                        HStack(spacing: 12) {
                            TidalCover(url: playlist.entries.lazy.compactMap(\.coverUrl).first, size: 52, kind: .playlist)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(playlist.name).lineLimit(1)
                                HStack(spacing: 6) {
                                    Text("\(playlist.entries.count) songs · \(clockText(ms: playlist.entries.reduce(0) { $0 + $1.durationMs }))", tableName: "Browse")
                                    if let badge = Self.badge(playlist.origin) { QualityBadge(badge) }
                                }
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Made by HomeFi", tableName: "Browse")
            }
        }
        if files.list.isEmpty && made.list.isEmpty {
            Text("No playlists found. HomeFi reads the playlist files in your music folders.", tableName: "Browse")
                .foregroundStyle(.secondary)
                .padding(.vertical, 24)
        }
        ForEach(files.list, id: \.path) { playlist in
            NavigationLink {
                FilePlaylistPage(playlist: playlist)
            } label: {
                HStack(spacing: 12) {
                    FirstCover(path: playlist.tracks.first)
                    VStack(alignment: .leading) {
                        Text(playlist.name).lineLimit(1)
                        Text("\(playlist.tracks.count) songs", tableName: "Browse").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private static func badge(_ origin: PlaylistOrigin) -> String? {
        switch origin {
        case .party: String(localized: "Party", table: "Browse")
        case .chat: String(localized: "Chat", table: "Browse")
        case .ride: String(localized: "Ride", table: "Browse")
        case .concert: nil
        }
    }
}

/// The cover of the first song of a playlist file, or a list symbol.
struct FirstCover: View {
    let path: String?

    var body: some View {
        if let path {
            LocalCover(path: path, size: 52)
        } else {
            TidalCover(url: nil, size: 52, kind: .playlist)
        }
    }
}

/// A playlist HomeFi made: its songs (on this iPhone first, else from Tidal) and Delete with Undo.
struct HomePlaylistPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(Notes.self) private var notes
    @Environment(\.dismiss) private var dismiss
    let playlist: HomePlaylist
    let store: HomePlaylistsStore

    var body: some View {
        // each song's file in the library when there is one, else its Tidal track
        let rows = playlist.entries.compactMap { entry in
            PlayItem(entry: entry, localCopy: library.localCopy(path:isrc:)).map { (entry, $0) }
        }
        let items = rows.map(\.1)
        List {
            PlayHeader(count: items.count, missing: playlist.entries.count - items.count, items: items)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                Button { player.play(items, at: i) } label: {
                    HStack(spacing: 12) {
                        TidalCover(url: row.0.coverUrl, size: 44, kind: .track)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.1.title).lineLimit(1)
                            Text(row.1.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if row.1.tidalId != nil { Image(systemName: "cloud").font(.caption).foregroundStyle(.secondary) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { QueueButtons(items: [row.1]) }
            }
        }
        .listStyle(.plain)
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) { remove() } label: { Image(systemName: "trash").accessibilityLabel(Text("Delete", tableName: "Browse")) }
            }
        }
    }

    private func remove() {
        let gone = playlist
        Task {
            let failure = await store.delete(gone.id)
            if let failure {
                notes.post(failure)
                return
            }
            dismiss()
            notes.post(String(localized: "Playlist deleted", table: "Browse"), action: Note.Action(label: String(localized: "Undo", table: "Browse")) {
                Task { _ = await store.save(gone) }
            })
        }
    }
}

/// A playlist file: the songs of it found in the library, and how many are not on this iPhone.
struct FilePlaylistPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    let playlist: LocalPlaylist

    var body: some View {
        let found = playlist.tracks.compactMap { library.byPath[$0] }
        let items = found.map(PlayItem.init)
        List {
            PlayHeader(count: found.count, missing: playlist.tracks.count - found.count, items: items)
            ForEach(Array(found.enumerated()), id: \.offset) { i, t in
                TrackRow(track: t).contentShape(Rectangle())
                    .onTapGesture { player.play(items, at: i) }
                    .contextMenu { QueueButtons(items: [items[i]]) }
            }
        }
        .listStyle(.plain)
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "12 songs · 2 not on this iPhone" with Play and Shuffle.
private struct PlayHeader: View {
    @Environment(PlayerController.self) private var player
    let count: Int
    let missing: Int
    let items: [PlayItem]

    var body: some View {
        VStack(spacing: 10) {
            Group {
                if missing > 0 {
                    Text("\(count) songs · \(missing) not on this device", tableName: "Browse")
                } else {
                    Text("\(count) songs", tableName: "Browse")
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button { player.play(items) } label: {
                    Label { Text("Play", tableName: "Browse") } icon: { Image(systemName: "play.fill") }
                }
                .buttonStyle(.borderedProminent)
                Button { player.play(items, shuffle: true) } label: {
                    Image(systemName: "shuffle").accessibilityLabel(Text("Shuffle", tableName: "Browse"))
                }
                .buttonStyle(.bordered)
            }
            .disabled(items.isEmpty)
        }
        .frame(maxWidth: .infinity)
        .listRowSeparator(.hidden)
    }
}

import SwiftUI

/// The Search tab: your Tidal collection before typing, results while typing, and the pages
/// (artist, album, playlist) that open on top of it. Ported from Android's SearchScreen.
struct SearchView: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(Notes.self) private var notes
    @State private var query = ""
    @State private var results: SearchResults?
    @State private var searching = false
    @State private var failure: String?
    @State private var recents = RecentSearches()

    /// A pasted Tidal link (track, album, playlist, mix, artist).
    private var link: Link? {
        try? parseLink(link: query)
    }

    private var localMatches: [LibraryTrack] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return library.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.artist.localizedCaseInsensitiveContains(q) || $0.album.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        @Bindable var browser = tidal.browser
        NavigationStack(path: $browser.path) {
            List {
                if tidal.account == nil { TidalLoginCard() }
                if let link { LinkCard(link: link) { query = "" } }
                localSection
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if tidal.account != nil { CollectionSection() }
                    recentSection
                } else {
                    resultsSection
                }
            }
            .listStyle(.plain)
            .navigationTitle(Text("Search", tableName: "Browse"))
            .navigationDestination(for: TidalRoute.self) { route in
                switch route {
                case .artist(let id): ArtistPageView(id: id)
                case .album(let id): AlbumPageView(id: id)
                case .playlist(let uuid): PlaylistPageView(uuid: uuid)
                }
            }
            .searchable(text: $query, prompt: Text("Search or paste a Tidal link", tableName: "Browse"))
            .onSubmit(of: .search) { recents.add(query) }
            .task(id: query) { await search() }
            .task(id: library.tracks.count) { await tidal.browser.updateOnDevice(library.tracks) }
            .task { tidal.browser.notes = notes }
        }
    }

    @ViewBuilder private var localSection: some View {
        let local = localMatches
        if !local.isEmpty {
            Section {
                let items = local.map(PlayItem.init)
                ForEach(Array(local.prefix(20).enumerated()), id: \.element.path) { i, t in
                    TrackRow(track: t).contentShape(Rectangle()).onTapGesture { player.play(items, at: i) }
                }
            } header: {
                Text("On this iPhone", tableName: "Browse")
            }
        }
    }

    @ViewBuilder private var resultsSection: some View {
        if let failure {
            Text(failure).foregroundStyle(.red)
        } else if let results {
            TidalSection(title: "Top hit", hits: results.topHit.map { [$0] } ?? [])
            TidalSection(title: "Tracks", hits: Array(results.tracks.prefix(10)))
            TidalSection(title: "Artists", hits: Array(results.artists.prefix(5)))
            TidalSection(title: "Albums", hits: Array(results.albums.prefix(8)))
            TidalSection(title: "Playlists", hits: Array(results.playlists.prefix(5)))
        } else if searching {
            SkeletonRows()
        }
    }

    @ViewBuilder private var recentSection: some View {
        if !recents.items.isEmpty {
            Section {
                ForEach(recents.items, id: \.self) { text in
                    Button { query = text } label: {
                        Label(text, systemImage: "clock.arrow.circlepath").foregroundStyle(.primary)
                    }
                }
            } header: {
                HStack {
                    Text("Recent searches", tableName: "Browse")
                    Spacer()
                    Button { recents.clear() } label: { Text("Clear", tableName: "Browse").font(.footnote) }
                }
            }
        } else if tidal.account == nil {
            ContentUnavailableView {
                Label { Text("Search", tableName: "Browse") } icon: { Image(systemName: "magnifyingglass") }
            } description: {
                Text("Search for music or paste a Tidal link (track, album, playlist, mix, artist).", tableName: "Browse")
            }
            .listRowSeparator(.hidden)
        }
    }

    /// Waits for the user to stop typing, then searches Tidal. A newer query ends this one.
    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        failure = nil
        guard !text.isEmpty else {
            results = nil
            searching = false
            return
        }
        guard link == nil, tidal.account != nil else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        searching = true
        defer { if !Task.isCancelled { searching = false } }
        do {
            let found = try await tidal.search(text)
            // a core call can't be cancelled: a stale answer is dropped here
            guard !Task.isCancelled else { return }
            results = found
        } catch {
            guard !Task.isCancelled else { return }
            failure = Humane.message(for: error)
        }
    }
}

/// A pasted Tidal link: open it, or download it.
private struct LinkCard: View {
    @Environment(TidalStore.self) private var tidal
    let link: Link
    let done: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "link")
            VStack(alignment: .leading) {
                Text("Tidal link detected", tableName: "Browse").fontWeight(.semibold)
                Text("\(link.kind.linkName)/\(link.id)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let route = Self.route(link) {
                Button {
                    tidal.browser.path.append(route)
                    done()
                } label: { Text("Open", tableName: "Browse") }
                .buttonStyle(.bordered)
            }
            DownloadSlot(label: "\(link.kind.linkName)/\(link.id)", link: "\(link.kind.linkName)/\(link.id)")
        }
        .padding(.vertical, 4)
    }

    private static func route(_ link: Link) -> TidalRoute? {
        switch link.kind {
        case .artist: .artist(link.id)
        case .album: .album(link.id)
        case .playlist: .playlist(link.id)
        default: nil
        }
    }
}

/// Your Tidal collection: playlists, songs, albums and artists, before searching.
private struct CollectionSection: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player

    var body: some View {
        @Bindable var browser = tidal.browser
        let which = browser.selectedCollection
        let key = ListKey.collection(which)
        Section {
            Picker(selection: $browser.selectedCollection) {
                Text("My playlists", tableName: "Browse").tag(TidalCollection.playlists)
                Text("Songs", tableName: "Browse").tag(TidalCollection.tracks)
                Text("Albums", tableName: "Browse").tag(TidalCollection.albums)
                Text("Artists", tableName: "Browse").tag(TidalCollection.artists)
            } label: { Text("Collection", tableName: "Browse") }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            switch browser.collections[which] {
            case .ready(let list)?:
                if list.items.isEmpty && list.complete {
                    Text("Nothing here yet.", tableName: "Browse").foregroundStyle(.secondary).padding(.vertical, 24)
                } else {
                    Text("\(list.count) in total", tableName: "Browse").font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
                    PagedRows(key: key, list: list) { i in
                        Task { await browser.play(key, start: i, on: player) }
                    }
                }
            case .failed(let message)?:
                LoadFailed(message: message) { await browser.loadCollection(which, force: true) }
            case .loading?, nil:
                SkeletonRows(round: which == .artists)
            }
        }
        .task(id: which) { await browser.loadCollection(which) }
    }
}

/// Sign in to Tidal: the personal-use notice first (accepted once), then the code to approve on tidal.com.
struct TidalLoginCard: View {
    @Environment(TidalStore.self) private var tidal
    @State private var checked = false

    var body: some View {
        Section {
            VStack(spacing: 16) {
                Image(systemName: "waveform.circle").font(.system(size: 56)).foregroundStyle(.tint)
                if let login = tidal.login {
                    Text("Approve HomeFi on tidal.com with this code:", tableName: "Browse").multilineTextAlignment(.center)
                    Text(login.userCode).font(.system(.largeTitle, design: .monospaced)).bold().textSelection(.enabled)
                    ProgressView()
                    Button(role: .cancel) { tidal.cancelLogin() } label: { Text("Cancel", tableName: "Browse") }
                } else {
                    Text("Sign in to stream and search Tidal", tableName: "Browse").multilineTextAlignment(.center)
                    if !tidal.termsAccepted { TermsNotice(checked: $checked) }
                    LoadingButton {
                        tidal.acceptTerms()
                        await tidal.startLogin()
                    } label: {
                        Text("Connect with Tidal", tableName: "Browse").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!tidal.termsAccepted && !checked)
                }
                if let error = tidal.error { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowSeparator(.hidden)
        }
    }
}

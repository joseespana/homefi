import Foundation

/// A page of the Tidal browser, pushed on the Search tab's navigation stack.
enum TidalRoute: Hashable {
    case artist(String)
    case album(String)
    case playlist(String)
}

/// The lists shown under the search box before typing.
enum TidalCollection: Int, CaseIterable, Identifiable {
    case playlists, tracks, albums, artists
    var id: Int { rawValue }
}

enum Load<Value> {
    case loading
    case ready(Value)
    case failed(String)

    var value: Value? { if case .ready(let v) = self { v } else { nil } }
}

/// A Tidal list that may still have pages to load ("Load lists as you scroll"). `next` is where the
/// next page starts; nil when `items` is the whole list.
struct PagedHits {
    var items: [SearchHit]
    /// As Tidal counts them, from the first page.
    var total: Int
    var next: UInt32?
    var loadingMore = false
    /// The last page request failed; the footer offers to retry.
    var moreError: String?

    var complete: Bool { next == nil }
    /// What to show as the list's size.
    var count: Int { complete ? items.count : max(total, items.count) }

    init(items: [SearchHit], total: Int, next: UInt32? = nil) {
        self.items = items
        self.total = total
        self.next = next
    }

    init(_ page: HitPage) {
        self.init(items: page.items, total: Int(page.total), next: page.nextOffset)
    }

    static func whole(_ items: [SearchHit]) -> PagedHits { PagedHits(items: items, total: items.count) }

    mutating func append(_ page: HitPage) {
        items += page.items
        total = Int(page.total)
        next = page.nextOffset
        loadingMore = false
        moreError = nil
    }
}

/// An album or playlist page: its header and its (maybe partly loaded) tracks.
struct TrackListPage<Info> {
    var info: Info
    var tracks: PagedHits
}

enum PageContent {
    case artist(ArtistPage)
    case album(TrackListPage<AlbumPage>)
    case playlist(TrackListPage<PlaylistPage>)
}

/// Which paged list an action is about.
enum ListKey: Hashable {
    case page(TidalRoute)
    case collection(TidalCollection)
}

/// What the version picker does with a release.
enum VersionAction { case play, open }

/// Tidal browsing: loaded pages, the user's collection, paging and the other versions of albums.
/// The page stack itself is `path` (the Search tab's `NavigationStack`).
@MainActor
@Observable
final class TidalBrowser {
    var path: [TidalRoute] = []
    var selectedCollection = TidalCollection.playlists

    private(set) var pages: [TidalRoute: Load<PageContent>] = [:]
    private(set) var collections: [TidalCollection: Load<PagedHits>] = [:]
    /// Every release of the albums opened (by album id), for "Other versions".
    private(set) var versions: [String: [AlbumVersionHit]] = [:]
    /// The lists whose every track is being fetched (for Play, Shuffle or Queue): their buttons spin.
    private(set) var fetchingAll: Set<ListKey> = []
    /// Songs on this iPhone, matched by artist and title for the "on this device" tick.
    private(set) var onDeviceKeys: Set<String> = []

    /// Where messages go (set by the Search tab: toasts for what the user asked and failed).
    @ObservationIgnored weak var notes: Notes?

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let prefs: TidalPrefs
    /// A page request in flight per list, and the whole-list fetch for Play / Shuffle / Queue.
    @ObservationIgnored private var moreTasks: [ListKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var wholeTasks: [ListKey: Task<[SearchHit], Error>] = [:]
    @ObservationIgnored private var loading: Set<ListKey> = []
    /// Bumped when the lists are dropped (sign out, new album options): older answers are ignored.
    @ObservationIgnored private var epoch = 0
    @ObservationIgnored private var versionTasks: Set<String> = []

    init(engine: HomefiEngine?, prefs: TidalPrefs) {
        self.engine = engine
        self.prefs = prefs
    }

    // MARK: - songs on the device

    /// `artist\0title`, trimmed and lower case: library files carry no Tidal id.
    nonisolated static func localKey(artist: String, title: String) -> String {
        "\(artist.trimmingCharacters(in: .whitespaces).lowercased())\u{0}\(title.trimmingCharacters(in: .whitespaces).lowercased())"
    }

    func updateOnDevice(_ tracks: [LibraryTrack]) async {
        let pairs = tracks.map { ($0.artist, $0.title) }
        let keys = await Task.detached(priority: .utility) {
            Set(pairs.map { Self.localKey(artist: $0.0, title: $0.1) })
        }.value
        onDeviceKeys = keys
    }

    func isOnDevice(_ hit: SearchHit) -> Bool {
        hit.kind == .track && onDeviceKeys.contains(Self.localKey(artist: hit.artist, title: hit.title))
    }

    // MARK: - pages

    static func route(for hit: SearchHit) -> TidalRoute? {
        switch hit.kind {
        case .artist: .artist(hit.id)
        case .album: .album(hit.id)
        case .playlist: .playlist(hit.id)
        default: nil
        }
    }

    func open(_ hit: SearchHit) {
        if let route = Self.route(for: hit) { path.append(route) }
    }

    /// Loads a page unless it is loaded or loading (the page's `.task` asks every time it shows).
    func load(_ route: TidalRoute, force: Bool = false) async {
        let key = ListKey.page(route)
        if !force {
            if case .ready = pages[route] { return }
            if loading.contains(key) { return }
        }
        guard let engine else { return pages[route] = .failed(Humane.generic) }
        forget(key)
        loading.insert(key)
        defer { loading.remove(key) }
        if case .album(let id) = route { loadVersions(id) }
        pages[route] = .loading
        let mine = epoch
        let lazy = prefs.lazyLists
        let order = prefs.artistAlbumOrder
        let result: Result<PageContent, Error> = await Self.off {
            switch route {
            case .artist(let id):
                return .artist(try await engine.artistPage(id: id, order: order))
            case .album(let id):
                let page = try await (lazy ? engine.albumPageFirst(id: id) : engine.albumPage(id: id))
                return .album(TrackListPage(info: page, tracks: PagedHits(items: page.tracks, total: Int(page.numberOfTracks), next: page.tracksNextOffset)))
            case .playlist(let uuid):
                let page = try await (lazy ? engine.playlistPageFirst(uuid: uuid) : engine.playlistPage(uuid: uuid))
                return .playlist(TrackListPage(info: page, tracks: PagedHits(items: page.tracks, total: Int(page.numberOfTracks), next: page.tracksNextOffset)))
            }
        }
        guard mine == epoch else { return }
        switch result {
        case .success(let content): pages[route] = .ready(content)
        case .failure(let error): pages[route] = .failed(Humane.message(for: error))
        }
    }

    func loadCollection(_ which: TidalCollection, force: Bool = false) async {
        let key = ListKey.collection(which)
        if !force {
            if case .ready = collections[which] { return }
            if loading.contains(key) { return }
        }
        guard let engine else { return collections[which] = .failed(Humane.generic) }
        forget(key)
        loading.insert(key)
        defer { loading.remove(key) }
        collections[which] = .loading
        let mine = epoch
        let lazy = prefs.lazyLists
        let result: Result<PagedHits, Error> = await Self.off {
            lazy ? PagedHits(try await Self.fetchPage(engine, key, offset: 0)) : .whole(try await Self.fetchWhole(engine, key))
        }
        guard mine == epoch else { return }
        switch result {
        case .success(let list): collections[which] = .ready(list)
        case .failure(let error): collections[which] = .failed(Humane.message(for: error))
        }
    }

    /// Loads the next page of `key`, unless one is loading already or the list is complete.
    /// Also the retry of a failed page.
    func loadMore(_ key: ListKey) {
        guard let engine, moreTasks[key] == nil, wholeTasks[key] == nil, let start = list(key)?.next else { return }
        updateList(key) { $0.loadingMore = true; $0.moreError = nil }
        let mine = epoch
        moreTasks[key] = Task { [weak self] in
            guard let self else { return }
            var offset: UInt32? = start
            do {
                while let at = offset {
                    let page = try await Self.off { try await Self.fetchPage(engine, key, offset: at) }.get()
                    guard mine == self.epoch else { return }
                    self.updateList(key) { $0.append(page) }
                    // a page of videos only adds no rows: go on so the list doesn't stall
                    offset = page.items.isEmpty ? page.nextOffset : nil
                }
            } catch {
                guard mine == self.epoch else { return }
                self.updateList(key) { $0.loadingMore = false; $0.moreError = Humane.message(for: error) }
            }
            if mine == self.epoch { self.moreTasks[key] = nil }
        }
    }

    /// Every track of `key`, fetching what isn't loaded yet (and keeping it, so the list is complete
    /// afterwards). Nil when that failed; a note says why.
    func wholeList(_ key: ListKey) async -> [SearchHit]? {
        guard let engine, let current = list(key) else { return nil }
        if current.complete { return current.items }
        let task: Task<[SearchHit], Error>
        if let running = wholeTasks[key] {
            task = running
        } else {
            moreTasks[key]?.cancel()
            moreTasks[key] = nil
            fetchingAll.insert(key)
            let mine = epoch
            task = Task { [self] in
                defer { if mine == epoch { fetchingAll.remove(key); wholeTasks[key] = nil } }
                let all = try await Self.off { try await Self.fetchWhole(engine, key) }.get()
                if mine == epoch {
                    updateList(key) { $0.items = all; $0.next = nil; $0.loadingMore = false; $0.moreError = nil }
                }
                return all
            }
            wholeTasks[key] = task
        }
        do {
            return try await task.value
        } catch {
            notes?.post(Humane.message(for: error))
            return nil
        }
    }

    // MARK: - playing

    /// Plays `key` from `start`. A partly loaded list starts at once with what is loaded and the rest
    /// follows when it arrives; shuffling waits for the whole list.
    func play(_ key: ListKey, start: Int = 0, shuffle: Bool = false, on player: PlayerController) async {
        guard let current = list(key), !current.items.isEmpty else { return }
        if current.complete {
            player.play(current.items.map(PlayItem.init), at: start, shuffle: shuffle)
            return
        }
        if !shuffle {
            let loaded = current.items
            player.play(loaded.map(PlayItem.init), at: start)
            Task { [weak self, weak player] in
                guard let self, let all = await self.wholeList(key), let player else { return }
                // the queue is still the loaded run (the user may have moved on): add the rest after it
                guard all.count > loaded.count, player.queue.contains(where: { $0.tidalId == loaded.last?.id }) else { return }
                player.enqueue(all.dropFirst(loaded.count).map(PlayItem.init), next: false)
            }
            return
        }
        guard let all = await wholeList(key) else { return }
        player.play(all.map(PlayItem.init), at: start, shuffle: shuffle)
    }

    /// Adds every track of `key` to the queue (next or at the end).
    func queue(_ key: ListKey, next: Bool, on player: PlayerController) async {
        guard let all = await wholeList(key) else { return }
        player.enqueue(all.filter { $0.kind == .track }.map(PlayItem.init), next: next)
    }

    // MARK: - album versions

    /// The other releases of an album come a moment after its page (from its artist's list).
    private func loadVersions(_ id: String) {
        guard let engine, prefs.albumGroup, versions[id] == nil, !versionTasks.contains(id) else { return }
        versionTasks.insert(id)
        let mine = epoch
        Task { [weak self] in
            let result: Result<[AlbumVersionHit], Error> = await Self.off { try await engine.albumVersions(id: id) }
            guard let self else { return }
            self.versionTasks.remove(id)
            if mine == self.epoch, case .success(let list) = result { self.versions[id] = list }
        }
    }

    /// Play / open one release from the version picker.
    func versionAction(_ v: AlbumVersionHit, _ action: VersionAction, on player: PlayerController) async {
        switch action {
        case .open:
            path.append(.album(v.id))
        case .play:
            guard let engine else { return }
            let result: Result<AlbumPage, Error> = await Self.off { try await engine.albumPage(id: v.id) }
            switch result {
            case .success(let page): player.play(page.tracks.map(PlayItem.init))
            case .failure(let error): notes?.post(Humane.message(for: error))
            }
        }
    }

    /// The album options changed: artist pages and favorite albums come grouped anew.
    func albumVersionsChanged() {
        epoch += 1
        for task in moreTasks.values { task.cancel() }
        moreTasks = [:]
        versions = [:]
        versionTasks = []
        loading = []
        let shown = Set(path)
        pages = pages.filter { route, _ in
            if case .playlist = route { return true }
            return shown.contains(route)
        }
        let hadAlbums = collections[.albums] != nil
        if hadAlbums { collections[.albums] = nil }
        Task { [weak self] in
            guard let self else { return }
            for route in shown {
                if case .playlist = route { continue }
                await self.load(route, force: true)
            }
            if hadAlbums { await self.loadCollection(.albums, force: true) }
        }
    }

    /// The album order changed: artist pages on the stack load again (the core sorts), the rest are dropped.
    func artistOrderChanged() {
        let shown = Set(path)
        pages = pages.filter { route, _ in
            if case .artist = route { return shown.contains(route) }
            return true
        }
        Task { [weak self] in
            for route in shown {
                guard case .artist = route else { continue }
                await self?.load(route, force: true)
            }
        }
    }

    /// Signed out: nothing of the account stays.
    func reset() {
        epoch += 1
        for task in moreTasks.values { task.cancel() }
        moreTasks = [:]
        wholeTasks = [:]
        fetchingAll = []
        loading = []
        pages = [:]
        collections = [:]
        versions = [:]
        versionTasks = []
        path = []
    }

    // MARK: - lists

    func list(_ key: ListKey) -> PagedHits? {
        switch key {
        case .collection(let c): collections[c]?.value
        case .page(let route):
            switch pages[route]?.value {
            case .album(let page): page.tracks
            case .playlist(let page): page.tracks
            default: nil
            }
        }
    }

    private func updateList(_ key: ListKey, _ change: (inout PagedHits) -> Void) {
        switch key {
        case .collection(let c):
            guard case .ready(var list) = collections[c] else { return }
            change(&list)
            collections[c] = .ready(list)
        case .page(let route):
            switch pages[route]?.value {
            case .album(var page):
                change(&page.tracks)
                pages[route] = .ready(.album(page))
            case .playlist(var page):
                change(&page.tracks)
                pages[route] = .ready(.playlist(page))
            default: break
            }
        }
    }

    nonisolated private static func fetchPage(_ engine: HomefiEngine, _ key: ListKey, offset: UInt32) async throws -> HitPage {
        switch key {
        case .collection(let c):
            switch c {
            case .playlists: return try await engine.myPlaylistsPage(offset: offset)
            case .tracks: return try await engine.favoriteTracksPage(offset: offset)
            case .albums: return try await engine.favoriteAlbumsPage(offset: offset)
            case .artists: return try await engine.favoriteArtistsPage(offset: offset)
            }
        case .page(let route):
            switch route {
            case .album(let id): return try await engine.albumItemsPage(id: id, offset: offset)
            case .playlist(let uuid): return try await engine.playlistItemsPage(uuid: uuid, offset: offset)
            case .artist: return HitPage(items: [], total: 0, nextOffset: nil)
            }
        }
    }

    /// The whole list in one go (the core fetches its pages in parallel).
    nonisolated private static func fetchWhole(_ engine: HomefiEngine, _ key: ListKey) async throws -> [SearchHit] {
        switch key {
        case .collection(let c):
            switch c {
            case .playlists: return try await engine.myPlaylists()
            case .tracks: return try await engine.favoriteTracks()
            case .albums: return try await engine.favoriteAlbums()
            case .artists: return try await engine.favoriteArtists()
            }
        case .page(let route):
            switch route {
            case .album(let id): return try await engine.albumPage(id: id).tracks
            case .playlist(let uuid): return try await engine.playlistPage(uuid: uuid).tracks
            case .artist: return []
            }
        }
    }

    private func forget(_ key: ListKey) {
        moreTasks[key]?.cancel()
        moreTasks[key] = nil
        wholeTasks[key]?.cancel()
        wholeTasks[key] = nil
        fetchingAll.remove(key)
    }

    /// Runs core work off the main actor: decoding a page of a 2000-track list is not small.
    nonisolated private static func off<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async -> Result<T, Error> {
        await Task.detached(priority: .userInitiated) {
            do { return .success(try await work()) } catch { return .failure(error) }
        }.value
    }
}

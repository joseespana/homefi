import Foundation

/// The tabs of the bar, in order. Settings opens from the gear (`SettingsButton`) as a sheet: iPhone
/// shows at most five tabs before folding the rest into "More".
enum AppTab: Hashable {
    case home, library, search, train, downloads
}

/// Everything the app shares: the Rust core, settings, library, Tidal, the player and the notes.
///
/// A new area store is added here as a `let` (built in `init` from `engine`, `appDir` and the stores
/// it needs) and injected in `HomeFiApp` with `.environment(model.<store>)`.
@MainActor
@Observable
final class AppModel {
    /// The Rust core; nil only when it failed to start (every store copes with that).
    let engine: HomefiEngine?
    /// HomeFi's own folder (Application Support/homefi): Tidal login, API cache, saved rides
    /// (`ExerciseRides(appDir:)`), the AI ledger. Like `~/.homefi` on a computer.
    let appDir: String

    let notes: Notes
    let settings: SettingsStore
    let library: LibraryStore
    let tidal: TidalStore
    let player: PlayerController
    let ride: RideSession
    let exerciseSettings: ExerciseSettingsStore
    let rides: SavedRidesStore
    let downloadSettings: DownloadSettingsStore
    let downloads: DownloadsStore
    let aiSettings: AiSettingsStore
    let ai: AiSetup
    let spend: SpendGate
    let playerPrefs: PlayerSettingsStore
    let lyrics: LyricsStore

    /// The tab on screen; Home's Train card sets `.train`.
    var tab: AppTab = .home
    /// The Settings sheet (the gear on Home and Library).
    var settingsOpen = false

    /// The Library tab's page stack (its `NavigationStack` path), so the player can open an artist or album there.
    var libraryPath: [LibraryRoute] = []

    /// Whether the bar shows Train (Android hides the tab with `show_entry`).
    var trainTabVisible: Bool { exerciseSettings.settings.showEntry }

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("homefi", isDirectory: true)
        appDir = support.path
        // before the engine: its messages and AI answers follow the phone's language
        setLanguage(code: Language.tag)
        engine = try? HomefiEngine(appDir: appDir)
        // the defaults until the Tidal area applies the saved `album_versions*` settings
        engine?.setAlbumVersions(prefs: albumVersionDefaultPrefs(), language: Language.tag)
        notes = Notes()
        settings = SettingsStore()
        let library = LibraryStore(engine: engine)
        self.library = library
        tidal = TidalStore(engine: engine)
        player = PlayerController(engine: engine, notes: notes)
        playerPrefs = PlayerSettingsStore()
        lyrics = LyricsStore(engine: engine)
        downloadSettings = DownloadSettingsStore()
        downloads = DownloadsStore(engine: engine, settings: downloadSettings, library: library, notes: notes)
        aiSettings = AiSettingsStore()
        ai = AiSetup(settings: aiSettings, keys: KeyVault())
        spend = SpendGate(ai: ai)
        exerciseSettings = ExerciseSettingsStore()
        rides = SavedRidesStore(appDir: appDir, notes: notes, libraryRefs: { library.refs() })
        ride = RideSession(engine: engine, player: player, library: library, notes: notes,
                           settings: exerciseSettings, rides: rides, ai: ai, spend: spend, downloads: downloads)
        Task { [library] in await library.scan() }
    }

    /// Shows a Tidal page on the Search tab (the player's "Go to artist / album").
    func openTidal(_ route: TidalRoute) {
        tab = .search
        if tidal.browser.path.last != route { tidal.browser.path.append(route) }
    }

    /// Shows an artist or album of the library on the Library tab.
    func openLibrary(_ route: LibraryRoute) {
        tab = .library
        if libraryPath.last != route { libraryPath.append(route) }
    }
}

enum Folders {
    /// The app's Documents: what Finder and the Files app show as "HomeFi". The library scans all of it.
    static let music = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    /// Where downloads go (Files → HomeFi → Downloads): inside `music`, so the library finds them.
    static let downloads = music.appendingPathComponent("Downloads", isDirectory: true)
    /// Tidal songs fetched for streaming.
    static let streamCache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("stream", isDirectory: true)
}

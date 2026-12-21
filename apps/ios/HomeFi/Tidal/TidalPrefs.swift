import SwiftUI

/// The Tidal browsing settings, saved in UserDefaults under the keys Android uses:
/// `lazy_lists`, the four `album_versions*` options, the artist page (`artist_album_order`,
/// `artist_top_songs`), `player_links` and `library_artist_by_album` (enum values are Android's names).
/// Changing an album option tells the core right away and asks the browser to group albums anew.
@MainActor
@Observable
final class TidalPrefs {
    nonisolated static let lazyListsKey = "lazy_lists"
    nonisolated static let groupKey = "album_versions_group"
    nonisolated static let explicitKey = "album_explicit"
    nonisolated static let spatialKey = "album_spatial"
    nonisolated static let editionKey = "album_edition"
    nonisolated static let albumOrderKey = "artist_album_order"
    nonisolated static let topSongsKey = "artist_top_songs"
    nonisolated static let playerLinksKey = "player_links"
    nonisolated static let libraryByAlbumKey = "library_artist_by_album"
    /// Popular songs shown on an artist page before "Show all"; `topSongsAll` shows them all.
    nonisolated static let topSongsDefault = 5
    nonisolated static let topSongsAll = 0
    nonisolated static let topSongsChoices = [5, 10, topSongsAll]

    /// Playlists, albums and favorites show their first songs at once and load the rest while scrolling.
    var lazyLists: Bool { didSet { defaults.set(lazyLists, forKey: Self.lazyListsKey) } }
    /// One card per album, with a "versions" chip, instead of every release as Tidal lists it.
    var albumGroup: Bool { didSet { defaults.set(albumGroup, forKey: Self.groupKey); albumVersionsChanged() } }
    var albumExplicit: AlbumExplicitPref {
        didSet { defaults.set(albumExplicit == .explicit ? "EXPLICIT" : "CLEAN", forKey: Self.explicitKey); albumVersionsChanged() }
    }
    var albumSpatial: AlbumSpatialPref {
        didSet { defaults.set(albumSpatial == .stereo ? "STEREO" : "DOLBY_ATMOS", forKey: Self.spatialKey); albumVersionsChanged() }
    }
    var albumEdition: AlbumEditionPref {
        didSet { defaults.set(albumEdition == .original ? "ORIGINAL" : "REMASTER", forKey: Self.editionKey); albumVersionsChanged() }
    }

    /// The order of albums, EPs and singles on an artist page (the core sorts them).
    var artistAlbumOrder: ArtistAlbumOrder {
        didSet { defaults.set(artistAlbumOrder.storedName, forKey: Self.albumOrderKey); onArtistOrderChanged?() }
    }
    /// How many popular songs an artist page shows before "Show all" (`topSongsAll`: every one).
    var artistTopSongs: Int { didSet { defaults.set(artistTopSongs, forKey: Self.topSongsKey) } }
    /// The artist and album names in the player open their pages (the player's menu always does).
    var playerLinks: Bool { didSet { defaults.set(playerLinks, forKey: Self.playerLinksKey) } }
    /// A library artist shows their songs album by album, instead of one list.
    var libraryArtistByAlbum: Bool { didSet { defaults.set(libraryArtistByAlbum, forKey: Self.libraryByAlbumKey) } }

    /// Set by the store: the browser reloads what it groups.
    @ObservationIgnored var onAlbumVersionsChanged: (() -> Void)?
    /// Set by the store: the browser reloads the artist pages in the new order.
    @ObservationIgnored var onArtistOrderChanged: (() -> Void)?
    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let defaults = UserDefaults.standard

    init(engine: HomefiEngine?) {
        self.engine = engine
        let d = UserDefaults.standard
        lazyLists = d.object(forKey: Self.lazyListsKey) as? Bool ?? true
        albumGroup = d.object(forKey: Self.groupKey) as? Bool ?? true
        albumExplicit = d.string(forKey: Self.explicitKey) == "CLEAN" ? .clean : .explicit
        albumSpatial = d.string(forKey: Self.spatialKey) == "DOLBY_ATMOS" ? .dolbyAtmos : .stereo
        albumEdition = d.string(forKey: Self.editionKey) == "REMASTER" ? .remaster : .original
        artistAlbumOrder = d.string(forKey: Self.albumOrderKey).flatMap(ArtistAlbumOrder.init(storedName:)) ?? .newestFirst
        let topSongs = d.object(forKey: Self.topSongsKey) as? Int ?? Self.topSongsDefault
        artistTopSongs = Self.topSongsChoices.contains(topSongs) ? topSongs : Self.topSongsDefault
        playerLinks = d.object(forKey: Self.playerLinksKey) as? Bool ?? true
        libraryArtistByAlbum = d.object(forKey: Self.libraryByAlbumKey) as? Bool ?? true
        applyToCore()
    }

    var albumVersions: AlbumVersionPrefs {
        AlbumVersionPrefs(group: albumGroup, explicit: albumExplicit, spatial: albumSpatial, edition: albumEdition)
    }

    /// Hands the saved options to the core (also at launch, replacing the defaults the app started with).
    func applyToCore() {
        engine?.setAlbumVersions(prefs: albumVersions, language: Language.tag)
    }

    private func albumVersionsChanged() {
        applyToCore()
        onAlbumVersionsChanged?()
    }
}

extension ArtistAlbumOrder {
    /// The name Android saves (`ArtistAlbumOrder.name`).
    var storedName: String {
        switch self {
        case .newestFirst: "NEWEST_FIRST"
        case .oldestFirst: "OLDEST_FIRST"
        case .tidal: "TIDAL"
        }
    }

    init?(storedName: String) {
        switch storedName {
        case "NEWEST_FIRST": self = .newestFirst
        case "OLDEST_FIRST": self = .oldestFirst
        case "TIDAL": self = .tidal
        default: return nil
        }
    }
}

/// Settings → Tidal lists and album versions (the same options as Android's Settings → Tidal account).
struct TidalSettingsView: View {
    @Environment(TidalStore.self) private var tidal

    var body: some View {
        @Bindable var prefs = tidal.prefs
        Form {
            Section {
                Toggle(isOn: $prefs.lazyLists) { Text("Load lists as you scroll", tableName: "Browse") }
            } header: {
                Text("Tidal lists", tableName: "Browse")
            } footer: {
                Text("Playlists, albums and favorites show the first songs right away and load the rest as you scroll. Off: each list loads whole before it shows. Play all, Shuffle, Queue and Download always use the whole list.", tableName: "Browse")
            }
            Section {
                Toggle(isOn: $prefs.albumGroup) { Text("One card per album", tableName: "Browse") }
            } header: {
                Text("Album versions", tableName: "Browse")
            } footer: {
                Text("Tidal lists some albums several times: explicit and clean, stereo and Dolby Atmos, 16 and 24-bit, remasters, deluxe box sets. On, they share one card with a “versions” chip to pick another, and the album page shows “Other versions”. Off, every release shows as Tidal lists it.", tableName: "Browse")
            }
            if prefs.albumGroup {
                Section {
                    Picker(selection: $prefs.albumExplicit) {
                        Text("Explicit", tableName: "Browse").tag(AlbumExplicitPref.explicit)
                        Text("Clean", tableName: "Browse").tag(AlbumExplicitPref.clean)
                    } label: { Text("Explicit or clean", tableName: "Browse") }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("When both exist; explicit is the artist's original.", tableName: "Browse")
                }
                Section {
                    Picker(selection: $prefs.albumSpatial) {
                        Text("Stereo", tableName: "Browse").tag(AlbumSpatialPref.stereo)
                        Text("Dolby Atmos", tableName: "Browse").tag(AlbumSpatialPref.dolbyAtmos)
                    } label: { Text("Stereo or Dolby Atmos", tableName: "Browse") }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Atmos needs an Atmos device, and downloads skip Atmos tracks.", tableName: "Browse")
                }
                Section {
                    Picker(selection: $prefs.albumEdition) {
                        Text("Original", tableName: "Browse").tag(AlbumEditionPref.original)
                        Text("Latest remaster", tableName: "Browse").tag(AlbumEditionPref.remaster)
                    } label: { Text("Original or remaster", tableName: "Browse") }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("The highest quality wins among the rest; deluxe editions and box sets only when there is nothing else.", tableName: "Browse")
                }
            }
            Section {
                Picker(selection: $prefs.artistTopSongs) {
                    ForEach(TidalPrefs.topSongsChoices, id: \.self) { count in
                        if count == TidalPrefs.topSongsAll {
                            Text("All", tableName: "Browse").tag(count)
                        } else {
                            Text(verbatim: "\(count)").tag(count)
                        }
                    }
                } label: { Text("Top songs shown", tableName: "Browse") }
                Picker(selection: $prefs.artistAlbumOrder) {
                    Text("Newest first", tableName: "Browse").tag(ArtistAlbumOrder.newestFirst)
                    Text("Oldest first", tableName: "Browse").tag(ArtistAlbumOrder.oldestFirst)
                    Text("As Tidal lists them", tableName: "Browse").tag(ArtistAlbumOrder.tidal)
                } label: { Text("Album order", tableName: "Browse") }
            } header: {
                Text("Artist pages", tableName: "Browse")
            } footer: {
                Text("Albums, EPs and singles show in a grid with their year. “Show all” lists every popular song.", tableName: "Browse")
            }
            Section {
                Toggle(isOn: $prefs.playerLinks) { Text("Artist and album names open their pages", tableName: "Browse") }
                Toggle(isOn: $prefs.libraryArtistByAlbum) { Text("Artist view grouped by album", tableName: "Browse") }
            } header: {
                Text("Player and library", tableName: "Browse")
            } footer: {
                Text("The player’s menu always has “Go to artist” and “Go to album”. A Tidal song opens its Tidal page; a song on this iPhone opens it in your library.", tableName: "Browse")
            }
        }
        .navigationTitle(Text("Tidal lists", tableName: "Browse"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

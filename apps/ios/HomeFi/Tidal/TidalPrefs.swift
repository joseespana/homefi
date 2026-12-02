import SwiftUI

/// The Tidal browsing settings, saved in UserDefaults under the keys Android uses:
/// `lazy_lists` and the four `album_versions*` options (the values are Android's enum names).
/// Changing an album option tells the core right away and asks the browser to group albums anew.
@MainActor
@Observable
final class TidalPrefs {
    nonisolated static let lazyListsKey = "lazy_lists"
    nonisolated static let groupKey = "album_versions_group"
    nonisolated static let explicitKey = "album_explicit"
    nonisolated static let spatialKey = "album_spatial"
    nonisolated static let editionKey = "album_edition"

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

    /// Set by the store: the browser reloads what it groups.
    @ObservationIgnored var onAlbumVersionsChanged: (() -> Void)?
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
        }
        .navigationTitle(Text("Tidal lists", tableName: "Browse"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

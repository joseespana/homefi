import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(TidalStore.self) private var tidal
    @Environment(RideSession.self) private var ride
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPlayer = false

    var body: some View {
        @Bindable var model = model
        @Bindable var ride = ride
        TabView(selection: $model.tab) {
            HomeView()
                .miniPlayer { showPlayer = true }
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            LibraryView()
                .miniPlayer { showPlayer = true }
                .tabItem { Label("Library", systemImage: "music.note.house") }
                .tag(AppTab.library)
            // Tidal (sign in, My Tidal) is reached from Search for now
            SearchView()
                .miniPlayer { showPlayer = true }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(AppTab.search)
            if model.trainTabVisible {
                TrainView()
                    .miniPlayer { showPlayer = true }
                    .tabItem { Label("Train", systemImage: "figure.indoor.cycle") }
                    .tag(AppTab.train)
            }
            DownloadsView()
                .miniPlayer { showPlayer = true }
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .tag(AppTab.downloads)
        }
        // accounts signed in before the personal-use notice existed are asked once
        .tidalTermsGate()
        // a hidden Train tab can't stay selected
        .onChange(of: model.trainTabVisible) { _, visible in if !visible && model.tab == .train { model.tab = .home } }
        // back from signing in with Safari: check the Tidal login right away
        .onChange(of: scenePhase) { _, phase in if phase == .active { tidal.checkNow() } }
        .sheet(isPresented: $showPlayer) {
            NowPlayingView()
        }
        .sheet(isPresented: $model.settingsOpen) {
            SettingsView()
        }
        // the ride screen covers everything while it is open; closing it keeps riding (RideBar)
        .fullScreenCover(isPresented: $ride.isOpen) {
            RideOverlayView()
                .notesHost()
                .spendGateDialog(model.spend)
        }
        .notesHost()
        .spendGateDialog(model.spend)
        #if DEBUG
        // `-HomeFiDemo`: plays the first song and opens the player (simulator screenshots)
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-HomeFiDemo") else { return }
            while library.tracks.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            player.play(library.tracks.map(PlayItem.init))
            showPlayer = true
        }
        #endif
        .alert("Could not play", isPresented: Binding(get: { player.error != nil }, set: { if !$0 { player.error = nil } })) {
            Button("OK") { player.error = nil }
        } message: {
            Text(player.error ?? "")
        }
    }
}

/// The gear that opens Settings; Home and Library put it in their toolbar.
struct SettingsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Settings", systemImage: "gearshape") { model.settingsOpen = true }
    }
}

private struct MiniPlayerInset: ViewModifier {
    @Environment(PlayerController.self) private var player
    let open: () -> Void

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                // the ride in progress, above the song (hides itself when not riding)
                RideBar()
                if player.current != nil { MiniPlayer(open: open) }
            }
        }
    }
}

extension View {
    /// The ride bar and the "now playing" bar above the tab bar; tapping the latter opens the player.
    func miniPlayer(open: @escaping () -> Void) -> some View {
        modifier(MiniPlayerInset(open: open))
    }
}

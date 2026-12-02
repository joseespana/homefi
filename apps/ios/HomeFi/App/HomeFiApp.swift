import SwiftUI

@main
struct HomeFiApp: App {
    @UIApplicationDelegateAdaptor(OrientationAppDelegate.self) private var orientationDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.notes)
                .environment(model.settings)
                .environment(model.player)
                .environment(model.library)
                .environment(model.tidal)
                .environment(model.ride)
                .environment(model.exerciseSettings)
                .environment(model.rides)
                .environment(model.downloads)
                .environment(model.downloadSettings)
                .environment(model.aiSettings)
                .environment(model.ai)
                .environment(model.playerPrefs)
                .environment(model.lyrics)
                .environment(\.rideHasAi, { [ai = model.ai] in ai.hasProvider })
                // new area stores: one `.environment(model.<store>)` line each, here
                .preferredColorScheme(model.settings.theme.colorScheme)
                .tint(.homefiAccent)
        }
    }
}

extension Color {
    /// The brand teal, same as the Android app's primary colour.
    static let homefiAccent = Color(red: 0x13 / 255, green: 0x7A / 255, blue: 0x92 / 255)
}

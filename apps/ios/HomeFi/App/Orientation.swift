import SwiftUI
import UIKit

/// Which way the screen may turn. The app is portrait-only; the ride cover (RideOverlayView) also allows
/// landscape, for a phone on the handlebar. Needs `HomeFiApp` to adopt `OrientationAppDelegate` and the
/// Info.plist to list portrait and both landscapes (the delegate narrows it down).
@MainActor
enum Orientation {
    /// True while the ride cover is up.
    private(set) static var allowsLandscape = false

    static var supported: UIInterfaceOrientationMask { allowsLandscape ? [.portrait, .landscapeLeft, .landscapeRight] : .portrait }

    /// Lets the screen turn (or turns it back to portrait) and asks the window to follow now.
    static func setLandscapeAllowed(_ allowed: Bool) {
        guard allowed != allowsLandscape else { return }
        allowsLandscape = allowed
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        // leaving the ride: back upright. Entering it needs no turn: the phone's own position decides.
        if !allowed { scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in } }
    }
}

final class OrientationAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { Orientation.supported }
    }
}

extension View {
    /// The screen may turn to landscape while this view is on screen (and only then).
    func allowsLandscape() -> some View {
        onAppear { Orientation.setLandscapeAllowed(true) }
            .onDisappear { Orientation.setLandscapeAllowed(false) }
    }
}

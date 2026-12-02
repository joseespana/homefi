import SwiftUI

/// The full-screen ride (riding, paused, summary). RootView shows it while `RideSession.isOpen` is true; closing it
/// (`ride.close()`, the chevron on the ride screen) keeps the ride going and `RideBar` brings it back. The summary's
/// "Done" ends it. Always dark unless `ride_always_dark` is off: the screen is looked at while sweating, in any room.
///
/// Landscape: the ride screen has a two-column layout from 600 pt wide; the app's Info.plist must list it and `OrientationAppDelegate` lets it turn while this cover is up.
struct RideOverlayView: View {
    @Environment(RideSession.self) private var ride
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let dark = ride.settings.settings.rideAlwaysDark
        let scheme: ColorScheme = dark ? .dark : systemScheme
        Group {
            switch ride.ui {
            case .riding(let plan):
                if let frame = ride.frame {
                    RideScreen(plan: plan, frame: frame)
                } else {
                    Text(ex("ex_building")).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .finished(let plan, _, _, let recap, let marker):
                RideSummaryView(plan: plan, recap: recap, marker: marker)
            default:
                // the ride was left while the cover was still up: nothing to show, the cover closes by itself
                Color.clear
            }
        }
        .background((dark ? rideDarkBackground : Color(.systemBackground)).ignoresSafeArea())
        .allowsLandscape()
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(dark ? .dark : nil)
        // immersive: no status bar and no home indicator bar while riding
        .statusBarHidden(ride.ui.isRiding)
        .persistentSystemOverlays(ride.ui.isRiding ? .hidden : .automatic)
        .accessibilityAction(.escape) {
            if case .finished = ride.ui { ride.leave() } else { ride.close() }
        }
    }
}

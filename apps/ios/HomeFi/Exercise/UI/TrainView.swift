import SwiftUI

private let edgeSwipeStart: CGFloat = 28
private let edgeSwipeDistance: CGFloat = 80
private let heroAlpha = 0.22

/// The Train tab: setup, build and plan in one place; the ride itself is `RideOverlayView`.
struct TrainView: View {
    @Environment(RideSession.self) private var ride
    @State private var askingRider = false

    var body: some View {
        let ui = ride.ui
        let back = backAction(for: ui)
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    RideHero(compact: ui != .setup)
                    content(for: ui)
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ex("ex_title"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            // the setup has its own big title; the bar shows up only to bring the rider back to My rides
            .toolbar(back == nil ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                // the plan, a build or a failed build go back to My rides and the setup (a build is cancelled)
                if let back {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: back) { Label(ex("rides_title"), systemImage: "chevron.left") }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if ui == .setup { RideBuildBar() }
            }
            // the system's back swipe from the left edge does the same as the back button
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { drag in
                    guard let back, drag.startLocation.x < edgeSwipeStart, drag.translation.width > edgeSwipeDistance,
                          abs(drag.translation.height) < drag.translation.width / 2 else { return }
                    back()
                },
                including: back == nil ? .subviews : .all,
            )
            .accessibilityAction(.escape) { back?() }
            // the first time Train opens: "¿Qué ciclista eres?" (level and weight set the watts to hold)
            .onAppear { if !ride.settings.settings.riderAsked { askingRider = true } }
            .sheet(isPresented: $askingRider) { RiderSheet() }
        }
    }

    /// What "back" does on this screen: nothing on the setup and on a ride.
    private func backAction(for ui: RideSession.Ui) -> (() -> Void)? {
        switch ui {
        case .building: { ride.cancelBuild() }
        case .preview(_, _, let rebuilding, _): rebuilding != nil ? { ride.cancelBuild() } : { ride.backToSetup() }
        case .failed: { ride.backToSetup() }
        case .setup, .riding, .finished: nil
        }
    }

    @ViewBuilder
    private func content(for ui: RideSession.Ui) -> some View {
        switch ui {
        case .setup:
            MyRidesView()
            RideSetupView()
        case .building(let progress, let aiName):
            RideBuildingView(progress: progress, aiName: aiName, onCancel: { ride.cancelBuild() })
        case .preview(let built, let saved, let rebuilding, let rebuildError):
            RidePreviewView(built: built, saved: saved, rebuilding: rebuilding, rebuildError: rebuildError)
        case .failed(let message):
            RideFailedView(message: message, onBack: { ride.backToSetup() })
        case .riding, .finished:
            VStack(alignment: .leading, spacing: 12) {
                Text(ex("ex_in_progress")).font(.headline)
                Button { ride.open() } label: { Label(ex("ex_open_ride"), systemImage: "bicycle") }
                    .buttonStyle(GradientButtonStyle())
            }
            .padding(16)
        }
    }
}

/// The Train header: a brand-gradient wash behind the big title and one line about what happens next.
private struct RideHero: View {
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ex("ex_title")).font(.largeTitle.weight(.heavy))
            if !compact {
                Text(ex("ex_setup_sub")).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [RideBrand.blue, RideBrand.teal, RideBrand.green].map { $0.opacity(heroAlpha) }, startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 24),
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

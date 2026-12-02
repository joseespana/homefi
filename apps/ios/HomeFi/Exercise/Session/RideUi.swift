import Foundation

extension RideSession {
    /// What the Exercise screens show. Android `RideUi`.
    enum Ui: Equatable {
        /// Choosing the ride (the form is `RideSession.form`).
        case setup
        /// `progress` is nil until the core reports the first step; `aiName` is the provider picking songs.
        case building(RideProgress?, aiName: String?)
        /// The plan, before riding. `saved` is its entry in My rides (saved by itself, or the one ridden again).
        /// `rebuilding`: "New songs" runs and the plan stays on screen until the new one replaces it;
        /// `rebuildError`: the last "New songs" failed (this plan is still ready).
        case preview(RideBuilt, saved: SavedRideSummary?, rebuilding: Building?, rebuildError: String?)
        /// Riding (or paused): the clock is `RideSession.frame`.
        case riding(RidePlan)
        /// `recap`: what the ride came to; `marker`: where on the mountain it was ended early.
        case finished(RidePlan, elapsedS: Int, completed: Bool, recap: RideRecap, marker: ProfilePoint?)
        case failed(String)

        /// The plan of a preview, a ride or a summary.
        var plan: RidePlan? {
            switch self {
            case .preview(let built, _, _, _): built.plan
            case .riding(let plan), .finished(let plan, _, _, _, _): plan
            case .setup, .building, .failed: nil
            }
        }

        var isRiding: Bool {
            if case .riding = self { true } else { false }
        }
    }

    /// The build running while a plan stays on screen ("New songs").
    struct Building: Equatable {
        var progress: RideProgress?
        var aiName: String?
    }

    /// The optional chat with the user's AI on the setup screen. Android `RideChat`.
    struct Chat: Equatable {
        var lines: [ChatLine] = []
        var replies: [String] = []
        var thinking = false
        var error: String?

        var started: Bool { !lines.isEmpty || thinking }
    }

    /// One line of the chat. Android `ChatLine`.
    struct ChatLine: Identifiable, Equatable {
        let id: Int
        let fromUser: Bool
        let text: String
    }

    /// One look at the ride: the core's view plus when it was taken, so the screen can animate between ticks.
    struct Frame: Equatable {
        let view: RideView
        let playing: Bool
        /// `PlayerController.nowMs` when `view` was taken.
        let takenAtMs: UInt64
        let song: PlannedSong?
        let nextSong: PlannedSong?
    }
}

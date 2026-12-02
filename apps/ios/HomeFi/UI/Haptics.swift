import UIKit

/// A short buzz on the buttons worth feeling (play, skip, seek, options, downloads, long presses).
/// Off when the `haptics` setting is off. Main thread only (UIKit feedback generators).
@MainActor
enum Haptics {
    /// A light tap: a button that did something.
    static func tap() {
        impact(.light)
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard SettingsStore.savedHaptics else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    /// Finished well (saved, downloaded) or failed.
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard SettingsStore.savedHaptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    /// A picker or slider moved one step.
    static func selection() {
        guard SettingsStore.savedHaptics else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

import Foundation

/// The Exercise options the core owns (defaults and ranges live there), saved as the same JSON the
/// desktop and Android keep (`exercise_settings`). Every change is clamped by the core before it is
/// stored, so a binding (`$store.settings.cueVolume`) can never save a value out of range.
/// Android `SettingsStore.exercise` / `setExercise`.
@MainActor
@Observable
final class ExerciseSettingsStore {
    /// The current options. Setting it clamps and saves (also through SwiftUI bindings).
    var settings: ExerciseSettings {
        didSet {
            let clamped = exerciseSettingsClamped(settings: settings)
            // assigning inside didSet does not call didSet again
            if clamped != settings { settings = clamped }
            save(clamped)
        }
    }

    nonisolated static let key = "exercise_settings"

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = Self.saved(in: defaults)
    }

    /// Stores the core's clamped version of `value`.
    func set(_ value: ExerciseSettings) {
        settings = value
    }

    /// Changes some fields: `store.update { $0.audibleCues = false }`.
    func update(_ change: (inout ExerciseSettings) -> Void) {
        var copy = settings
        change(&copy)
        settings = copy
    }

    /// The saved options, readable outside the main actor (AppModel's Train tab flag at launch).
    nonisolated static func saved(in defaults: UserDefaults = .standard) -> ExerciseSettings {
        guard let json = defaults.string(forKey: key) else { return exerciseDefaultSettings() }
        // the core fills what an older or damaged JSON lacks with its defaults
        return exerciseSettingsFromJson(json: json)
    }

    private func save(_ value: ExerciseSettings) {
        defaults.set(exerciseSettingsToJson(settings: value), forKey: Self.key)
    }
}

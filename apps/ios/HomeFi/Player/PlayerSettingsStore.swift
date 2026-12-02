import SwiftUI

/// The player's eight looks (Android's `PlayerLayout`, same saved names).
enum PlayerLayout: String, CaseIterable, Identifiable {
    case classic = "CLASSIC", immersive = "IMMERSIVE", vinyl = "VINYL", studio = "STUDIO"
    case retroAmp = "RETRO_AMP", luna = "LUNA", aluminum = "ALUMINUM", web2000 = "WEB2000"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: String(localized: "Classic", table: "Player")
        case .immersive: String(localized: "Immersive", table: "Player")
        case .vinyl: String(localized: "Vinyl", table: "Player")
        case .studio: String(localized: "Studio", table: "Player")
        case .retroAmp: String(localized: "Retro Amp", table: "Player")
        case .luna: String(localized: "Luna", table: "Player")
        case .aluminum: String(localized: "Aluminum", table: "Player")
        case .web2000: String(localized: "Web 2000", table: "Player")
        }
    }

    var symbol: String {
        switch self {
        case .classic: "opticaldisc"
        case .immersive: "photo"
        case .vinyl: "music.note"
        case .studio: "slider.horizontal.3"
        case .retroAmp: "waveform"
        case .luna: "moon"
        case .aluminum: "rectangle.stack"
        case .web2000: "globe"
        }
    }

    /// The retro skins paint their own background and force their own light or dark.
    var isRetro: Bool {
        switch self {
        case .retroAmp, .luna, .aluminum, .web2000: true
        default: false
        }
    }
}

enum ProgressStyle: String, CaseIterable, Identifiable {
    case classic = "CLASSIC", wavy = "WAVY", waveform = "WAVEFORM", neon = "NEON", led = "LED", minimal = "MINIMAL"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .classic: String(localized: "Classic", table: "Player")
        case .wavy: String(localized: "Wavy", table: "Player")
        case .waveform: String(localized: "Waveform", table: "Player")
        case .neon: String(localized: "Neon", table: "Player")
        case .led: String(localized: "LED", table: "Player")
        case .minimal: String(localized: "Minimal", table: "Player")
        }
    }
}

enum ProgressThickness: String, CaseIterable, Identifiable {
    case thin = "THIN", medium = "MEDIUM", thick = "THICK"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .thin: String(localized: "Thin", table: "Player")
        case .medium: String(localized: "Medium", table: "Player")
        case .thick: String(localized: "Thick", table: "Player")
        }
    }
    /// Line width in points (Android: 3 / 5 / 8 dp).
    var points: CGFloat {
        switch self {
        case .thin: 3
        case .medium: 5
        case .thick: 8
        }
    }
}

enum LyricsMode: String, CaseIterable, Identifiable {
    case normal = "NORMAL", karaoke = "KARAOKE"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .normal: String(localized: "Normal", table: "Player")
        case .karaoke: String(localized: "Karaoke", table: "Player")
        }
    }
}

enum LyricsSize: String, CaseIterable, Identifiable {
    case small = "SMALL", medium = "MEDIUM", large = "LARGE"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .small: String(localized: "Small", table: "Player")
        case .medium: String(localized: "Medium", table: "Player")
        case .large: String(localized: "Large", table: "Player")
        }
    }
    /// Font sizes in points (Android's sp values).
    var normal: CGFloat { switch self { case .small: 18; case .medium: 22; case .large: 27 } }
    var karaoke: CGFloat { switch self { case .small: 26; case .medium: 32; case .large: 40 } }
    var companion: CGFloat { switch self { case .small: 15; case .medium: 18; case .large: 21 } }
}

/// Lyrics timing limits, moved in `offsetStepMs` steps (Android `LYRICS_OFFSET_RANGE` / `_STEP`).
enum LyricsTiming {
    static let range: ClosedRange<Int> = -2000...2000
    static let stepMs = 100

    /// `+0.3`, `-1.2`, `0.0`: seconds, as the menu and settings show it.
    static func text(_ ms: Int) -> String {
        ms == 0 ? String(format: "%.1f", 0.0) : String(format: "%+.1f", Double(ms) / 1000)
    }
}

/// The player's preferences, saved in UserDefaults under the keys the Android app uses.
@MainActor
@Observable
final class PlayerSettingsStore {
    @ObservationIgnored private let defaults: UserDefaults

    var layout: PlayerLayout { didSet { defaults.set(layout.rawValue, forKey: "player_layout") } }
    /// The layout also skins the rest of the app (bars, lists, mini player...).
    var layoutEverywhere: Bool { didSet { defaults.set(layoutEverywhere, forKey: "layout_everywhere") } }
    var progressStyle: ProgressStyle { didSet { defaults.set(progressStyle.rawValue, forKey: "progress_style") } }
    var progressThickness: ProgressThickness { didSet { defaults.set(progressThickness.rawValue, forKey: "progress_thickness") } }
    var progressAnimated: Bool { didSet { defaults.set(progressAnimated, forKey: "progress_animated") } }
    var lyricsAutoOpen: Bool { didSet { defaults.set(lyricsAutoOpen, forKey: "lyrics_auto_open") } }
    /// HomeFito sings along in karaoke.
    var lyricsMascot: Bool { didSet { defaults.set(lyricsMascot, forKey: "lyrics_mascot") } }
    var lyricsMode: LyricsMode { didSet { defaults.set(lyricsMode.rawValue, forKey: "lyrics_mode") } }
    var lyricsSize: LyricsSize { didSet { defaults.set(lyricsSize.rawValue, forKey: "lyrics_size") } }
    /// > 0 shows the lyrics later.
    var lyricsOffsetMs: Int {
        didSet {
            let clamped = min(max(lyricsOffsetMs, LyricsTiming.range.lowerBound), LyricsTiming.range.upperBound)
            if clamped != lyricsOffsetMs { lyricsOffsetMs = clamped; return }
            defaults.set(lyricsOffsetMs, forKey: "lyrics_offset_ms")
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        layout = defaults.string(forKey: "player_layout").flatMap(PlayerLayout.init(rawValue:)) ?? .classic
        layoutEverywhere = defaults.object(forKey: "layout_everywhere") as? Bool ?? true
        progressStyle = defaults.string(forKey: "progress_style").flatMap(ProgressStyle.init(rawValue:)) ?? .wavy
        progressThickness = defaults.string(forKey: "progress_thickness").flatMap(ProgressThickness.init(rawValue:)) ?? .medium
        progressAnimated = defaults.object(forKey: "progress_animated") as? Bool ?? true
        lyricsAutoOpen = defaults.object(forKey: "lyrics_auto_open") as? Bool ?? false
        lyricsMascot = defaults.object(forKey: "lyrics_mascot") as? Bool ?? true
        lyricsMode = defaults.string(forKey: "lyrics_mode").flatMap(LyricsMode.init(rawValue:)) ?? .normal
        lyricsSize = defaults.string(forKey: "lyrics_size").flatMap(LyricsSize.init(rawValue:)) ?? .medium
        let saved = defaults.integer(forKey: "lyrics_offset_ms")
        lyricsOffsetMs = min(max(saved, LyricsTiming.range.lowerBound), LyricsTiming.range.upperBound)
    }

    /// Moves the lyrics timing by `deltaMs` (clamped).
    func shiftLyrics(by deltaMs: Int) { lyricsOffsetMs += deltaMs }
}

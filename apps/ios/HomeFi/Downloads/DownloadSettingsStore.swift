import Foundation

extension AudioQuality {
    /// What the app saves under `quality`: the Android enum names, so the same word means the same thing.
    var storageName: String {
        switch self {
        case .low: "LOW"
        case .normal: "NORMAL"
        case .high: "HIGH"
        case .max: "MAX"
        }
    }

    init?(storageName: String) {
        switch storageName {
        case "LOW": self = .low
        case "NORMAL": self = .normal
        case "HIGH": self = .high
        case "MAX": self = .max
        default: return nil
        }
    }

    /// Lowest to highest, as the picker lists them.
    static let ordered: [AudioQuality] = [.low, .normal, .high, .max]

    var label: String {
        switch self {
        case .low: String(localized: "Low", table: "Downloads")
        case .normal: String(localized: "Normal", table: "Downloads")
        case .high: String(localized: "Lossless", table: "Downloads")
        case .max: String(localized: "Max", table: "Downloads")
        }
    }
}

/// How downloads are made: quality, tags and file names. Saved in UserDefaults under the keys the
/// Android app uses. Where they go is not a setting on iPhone: always `Folders.downloads`.
@MainActor
@Observable
final class DownloadSettingsStore {
    private let defaults = UserDefaults.standard

    var quality: AudioQuality { didSet { defaults.set(quality.storageName, forKey: "quality") } }
    var embedCover: Bool { didSet { defaults.set(embedCover, forKey: "embed_cover") } }
    var embedLyrics: Bool { didSet { defaults.set(embedLyrics, forKey: "embed_lyrics") } }
    var includeVideos: Bool { didSet { defaults.set(includeVideos, forKey: "include_videos") } }
    var skipExisting: Bool { didSet { defaults.set(skipExisting, forKey: "skip_existing") } }
    /// Downloads at the same time, `threadRange`.
    var threads: Int { didSet { defaults.set(threads, forKey: "threads") } }
    /// Empty = the core's own `{album.artist}/{album.title}/{item.title}`.
    var template: String { didSet { defaults.set(template, forKey: "template") } }

    static let threadRange = 1...6
    private static let defaultThreads = 3
    /// Free space the volume must keep after a job (MB); the core refuses the job below it, so a full
    /// phone says so instead of failing half way. Its own default (`download::space`).
    private static let minFreeMb: UInt32 = 500

    init() {
        let d = UserDefaults.standard
        quality = d.string(forKey: "quality").flatMap(AudioQuality.init(storageName:)) ?? .high
        embedCover = d.object(forKey: "embed_cover") as? Bool ?? true
        embedLyrics = d.object(forKey: "embed_lyrics") as? Bool ?? false
        includeVideos = d.object(forKey: "include_videos") as? Bool ?? false
        skipExisting = d.object(forKey: "skip_existing") as? Bool ?? true
        let saved = d.object(forKey: "threads") as? Int ?? Self.defaultThreads
        threads = min(max(saved, Self.threadRange.lowerBound), Self.threadRange.upperBound)
        template = d.string(forKey: "template") ?? ""
    }

    /// The settings a job runs with, read when the job starts.
    var core: DownloadSettings {
        DownloadSettings(
            quality: quality, skipExisting: skipExisting, threads: UInt32(threads),
            embedCover: embedCover, embedLyrics: embedLyrics, includeVideos: includeVideos,
            template: template.trimmingCharacters(in: .whitespaces).isEmpty ? nil : template,
            downloadDir: Folders.downloads.path, minFreeMb: Self.minFreeMb)
    }

    /// "Lossless · 3 at a time", the line of the settings entry.
    var summary: String {
        String(localized: "\(quality.label) · \(threads) at a time", table: "Downloads")
    }
}

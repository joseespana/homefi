import Foundation

// Seams between areas, so one area can be built before the one it uses (Ride before AI setup and
// Downloads). Each protocol is small on purpose: callers get only what they need.

/// The AI the user set up: provider, model and key. The key is never printed, logged or put in a URL.
struct AiReady {
    let info: AiProviderInfo
    let config: AiConfig
    /// nil for providers without a key (a local Ollama).
    let key: String?
}

/// Whether the user set up an AI, and the setup to call it with (`AI/AiSetup` conforms).
@MainActor
protocol AiReadiness: AnyObject {
    /// The provider, model and key to call now; nil when no AI is set up (or its key is missing).
    func ready() -> AiReady?
    /// A provider is chosen (its key may still be missing).
    var hasProvider: Bool { get }
}

/// Asks before an AI call that costs money, as the spending settings say (`AI/SpendGate` conforms).
@MainActor
protocol SpendGating: AnyObject {
    /// true: go ahead. false: the user said no or the spending guard stops it.
    func allow(_ feature: AiFeature) async -> Bool
}

/// The download queue as other areas see it (`Downloads/DownloadsStore` conforms).
@MainActor
protocol DownloadQueueing: AnyObject {
    /// Queues these Tidal links as one job named `name`; returns the job id.
    func enqueue(name: String, links: [String]) -> Int64
    var queue: DownloadQueueSnapshot { get }
}

/// What the download queue is doing, for a progress line or button elsewhere.
struct DownloadQueueSnapshot: Equatable {
    /// The job downloading now.
    let currentId: Int64?
    /// Links of the current job finished (done, skipped or failed) and in total.
    let currentDone: Int
    let currentLinks: Int
    /// Jobs waiting their turn.
    let pendingIds: Set<Int64>

    static let idle = DownloadQueueSnapshot(currentId: nil, currentDone: 0, currentLinks: 0, pendingIds: [])

    /// Queued or downloading.
    func contains(_ id: Int64) -> Bool { currentId == id || pendingIds.contains(id) }
}

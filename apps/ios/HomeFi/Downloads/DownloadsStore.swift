import UIKit

/// One thing in the queue: a name for the list and the Tidal links to fetch.
struct DownloadJob: Identifiable, Equatable {
    let id: Int64
    let label: String
    let links: [String]
}

struct ActiveTask: Identifiable, Equatable {
    let id: UInt64
    let title: String
    let quality: String
    var downloaded: UInt64 = 0
    var total: UInt64?
}

enum LogKind { case done, exists, skipped, error }

struct LogEntry: Identifiable, Equatable {
    let id: Int64
    let kind: LogKind
    let title: String
    let detail: String
    /// Set for files on disk, so they can be played.
    let path: String?
}

/// Hands the core's events, in order, to the store. The core calls from its own threads; an
/// `AsyncStream` keeps the order and the store reads it on the main actor.
private final class EventRelay: DownloadListener, @unchecked Sendable {
    private let continuation: AsyncStream<DownloadEvent>.Continuation
    init(_ continuation: AsyncStream<DownloadEvent>.Continuation) { self.continuation = continuation }
    func onEvent(event: DownloadEvent) { continuation.yield(event) }
}

/// The download queue: jobs run one after another through `engine.download` (port of Android's
/// `DownloadRepository`; a job's links run `threads` at a time inside the core).
///
/// Cancelling is honest about a limit: Swift cannot cancel a running Rust future. `cancelAll()` drops
/// the waiting jobs, stops taking new ones and ignores every further event of the running job, but
/// the core goes on with that job's current files until it finishes (it shows as "Stopping…", and
/// the next job waits for it, so two jobs never download at once). A proper stop needs a cancel
/// handle in the core.
@MainActor
@Observable
final class DownloadsStore: DownloadQueueing {
    private(set) var pending: [DownloadJob] = []
    private(set) var current: DownloadJob?
    /// The running job was cancelled: its events are ignored until the core returns.
    private(set) var stopping = false
    private(set) var active: [UInt64: ActiveTask] = [:]
    private(set) var log: [LogEntry] = []
    /// Items asked for and done (downloaded, already there or skipped) since the list was cleared.
    private(set) var queued = 0
    private(set) var finished = 0
    /// Items of the running job done: "3 of 12".
    private(set) var currentDone = 0
    private(set) var currentLinks = 0
    /// Jobs that finished by themselves (a button shows a tick).
    private(set) var completedIds: Set<Int64> = []

    var isBusy: Bool { current != nil || !pending.isEmpty }

    var queue: DownloadQueueSnapshot {
        DownloadQueueSnapshot(currentId: current?.id, currentDone: currentDone, currentLinks: currentLinks,
                              pendingIds: Set(pending.map(\.id)))
    }

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let settings: DownloadSettingsStore
    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let notes: Notes
    @ObservationIgnored private var nextId: Int64 = 0
    @ObservationIgnored private var pump: Task<Void, Never>?
    @ObservationIgnored private var background: UIBackgroundTaskIdentifier = .invalid

    private static let maxLog = 300

    init(engine: HomefiEngine?, settings: DownloadSettingsStore, library: LibraryStore, notes: Notes) {
        self.engine = engine
        self.settings = settings
        self.library = library
        self.notes = notes
    }

    // MARK: - queue

    @discardableResult
    func enqueue(name: String, links: [String]) -> Int64 {
        nextId += 1
        let job = DownloadJob(id: nextId, label: name, links: links)
        pending.append(job)
        startPump()
        return job.id
    }

    /// Drops the waiting jobs and stops the running one (see the type's note on what that means).
    func cancelAll() {
        pending.removeAll()
        if current != nil { stopping = true }
    }

    func clearLog() {
        log.removeAll()
        queued = 0
        finished = 0
    }

    private func startPump() {
        guard pump == nil else { return }
        pump = Task { [weak self] in
            while let self, let job = self.takeNext() {
                await self.process(job)
            }
            self?.pump = nil
        }
    }

    private func takeNext() -> DownloadJob? {
        guard !pending.isEmpty else { return nil }
        let job = pending.removeFirst()
        current = job
        currentDone = 0
        currentLinks = job.links.count
        stopping = false
        return job
    }

    // MARK: - one job

    private func process(_ job: DownloadJob) async {
        defer {
            current = nil
            stopping = false
            active.removeAll()
            currentLinks = 0
        }
        guard let engine else {
            add(.error, job.label, String(localized: "HomeFi's engine did not start.", table: "Downloads"))
            return
        }
        beginBackground(job.label)
        defer { endBackground() }
        try? FileManager.default.createDirectory(at: Folders.downloads, withIntermediateDirectories: true)

        let (events, continuation) = AsyncStream.makeStream(of: DownloadEvent.self)
        let consumer = Task { @MainActor [weak self] in
            for await event in events { self?.handle(event, job: job.id) }
        }
        var failure: String?
        do {
            // the core checks the free space first and refuses the job when it would run out
            _ = try await engine.download(links: job.links, settings: settings.core, listener: EventRelay(continuation))
        } catch {
            failure = Humane.message(for: error)
        }
        continuation.finish()
        await consumer.value

        if stopping {
            add(.skipped, job.label, String(localized: "Cancelled", table: "Downloads"))
        } else if let failure {
            add(.error, job.label, failure)
        } else {
            completedIds.insert(job.id)
        }
        await library.scan()
    }

    /// Events of a cancelled job are ignored.
    private func handle(_ event: DownloadEvent, job: Int64) {
        guard current?.id == job, !stopping else { return }
        switch event {
        case .queued:
            queued += 1
        case let .started(task, title, quality):
            active[task] = ActiveTask(id: task, title: title, quality: quality)
        case let .progress(task, downloaded, total):
            active[task]?.downloaded = downloaded
            active[task]?.total = total
        case let .finished(task, title, quality, path, relativePath):
            active[task] = nil
            itemDone()
            add(.done, title, "\(quality) · \(relativePath)", path)
        case let .exists(title, path, relativePath):
            itemDone()
            add(.exists, title, relativePath, path)
        case let .skipped(title, reason):
            itemDone()
            add(.skipped, title, reason)
        case let .failed(context, message):
            add(.error, context, message)
        }
    }

    private func itemDone() {
        finished += 1
        currentDone += 1
    }

    private func add(_ kind: LogKind, _ title: String, _ detail: String, _ path: String? = nil) {
        nextId += 1
        log.insert(LogEntry(id: nextId, kind: kind, title: title, detail: detail, path: path), at: 0)
        if log.count > Self.maxLog { log.removeLast(log.count - Self.maxLog) }
    }

    // MARK: - background time

    /// iOS lets a backgrounded app run for a short while only (about 30 s) unless it plays audio.
    /// This asks for that time per job; when it ends, the system suspends the app and the job goes
    /// on when the user comes back.
    private func beginBackground(_ name: String) {
        endBackground()
        background = UIApplication.shared.beginBackgroundTask(withName: "HomeFi download: \(name)") { [weak self] in
            // runs on the main thread, and must end the task before returning
            MainActor.assumeIsolated { self?.endBackground() }
        }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}

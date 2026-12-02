import Foundation

/// What a ride's "Download for offline" button shows. Android `RideOffline`.
enum RideOffline: Equatable {
    /// The ride has no song that can play: no button.
    case empty
    /// Every song has a file here: the ride plays with no internet.
    case ready
    /// `count` Tidal songs still need the internet.
    case missing(count: Int)
    /// Its download waits for its turn (`started` false) or runs: `done` of `of` songs.
    case downloading(done: Int, of: Int, started: Bool)
}

/// "Download for offline" for rides: queues the ride's Tidal songs that have no file here (labelled with the
/// ride's name) and tells each ride's button where that stands. A song counts as here through
/// `LibraryStore.localCopy` (its own file, or a downloaded file with its ISRC), so once the downloads are in
/// the library the ride plays every song from the phone. Android `data/RideDownloads.kt`.
///
/// `state(key:songs:)` reads observable state (the jobs, the download queue, the library), so a view that
/// calls it in its body updates by itself.
@MainActor
@Observable
final class RideDownloads {
    /// The download job of each ride (by the ride's key: its saved id, else its playlist id).
    private var jobs: [String: Int64] = [:]

    @ObservationIgnored private let downloads: DownloadQueueing?
    @ObservationIgnored private let library: LibraryStore

    /// A Tidal track as the download queue takes it.
    private static let trackLink = "track/"

    init(downloads: DownloadQueueing?, library: LibraryStore) {
        self.downloads = downloads
        self.library = library
    }

    /// Whether downloads exist on this build (the queue is wired): no button otherwise.
    var available: Bool { downloads != nil }

    /// The button's state for the ride `key` with these songs.
    func state(key: String, songs: [RideSongSource]) -> RideOffline {
        // localCopy reads lookups the library does not publish: reading its tracks makes a view follow a scan
        _ = library.tracks.count
        let status = status(songs)
        let queue = downloads?.queue ?? .idle
        let jobId = jobs[key]
        if status.songs == 0 { return .empty }
        if status.toDownload.isEmpty { return .ready }
        guard let jobId else { return .missing(count: status.toDownload.count) }
        if queue.currentId == jobId {
            return .downloading(done: min(queue.currentDone, queue.currentLinks), of: queue.currentLinks, started: true)
        }
        if queue.pendingIds.contains(jobId) { return .downloading(done: 0, of: status.toDownload.count, started: false) }
        // the files are written and the library is reading them: almost ready
        if library.scanning { return .downloading(done: status.toDownload.count, of: status.toDownload.count, started: true) }
        return .missing(count: status.toDownload.count)
    }

    /// Queues the songs of ride `key` that need the internet; nothing when they are all here or already queued.
    func download(key: String, name: String, songs: [RideSongSource]) {
        guard let downloads else { return }
        if let id = jobs[key], downloads.queue.contains(id) { return }
        let missing = status(songs).toDownload
        guard !missing.isEmpty else { return }
        jobs[key] = downloads.enqueue(name: name, links: missing.map { Self.trackLink + $0 })
    }

    /// Counts the songs with a file here and lists, once each, the Tidal songs to download for the rest.
    private func status(_ songs: [RideSongSource]) -> (songs: Int, ready: Int, toDownload: [String]) {
        var playable = 0
        var ready = 0
        var toDownload: [String] = []
        var seen = Set<String>()
        for song in songs {
            if library.localCopy(path: song.localPath, isrc: song.isrc) != nil {
                playable += 1
                ready += 1
            } else if let id = song.tidalId, !id.trimmingCharacters(in: .whitespaces).isEmpty {
                playable += 1
                if seen.insert(id).inserted { toDownload.append(id) }
            }
        }
        return (playable, ready, toDownload)
    }
}

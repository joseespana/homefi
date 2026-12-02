import Foundation

/// The rides saved in HomeFi's own folder (`<app dir>/exercise/rides`, the core's store): every successful
/// build is saved by itself, the rider keeps, renames and favorites the ones they like and rides them again
/// without another AI call. Every core call runs off the main thread (they read and write files); failures
/// become plain messages in `Notes`. Android `data/SavedRides.kt`.
@MainActor
@Observable
final class SavedRidesStore {
    /// Favorites first, then the most recent.
    private(set) var list: [SavedRideSummary] = []

    /// A saved ride ready to start: its plan and a playlist of its songs.
    typealias Loaded = (ride: SavedRide, built: RideBuilt)

    /// `homefiride`, from the core.
    nonisolated static let fileExtension = exerciseRideExtension()

    @ObservationIgnored private let store: ExerciseRides
    @ObservationIgnored private let notes: Notes
    @ObservationIgnored private let libraryRefs: @MainActor () -> [LibraryRef]
    /// Each reload gets a number: an older one finishing late never overwrites a newer list.
    @ObservationIgnored private var reloadGeneration = 0

    init(appDir: String, notes: Notes, libraryRefs: @escaping @MainActor () -> [LibraryRef]) {
        store = ExerciseRides(appDir: appDir)
        self.notes = notes
        self.libraryRefs = libraryRefs
    }

    func refresh() {
        Task { await reload() }
    }

    /// Saves a finished build by itself and prunes the history to `historyMax`. nil when it could not be
    /// saved (the ride still works).
    func autoSave(request: RideRequest, built: RideBuilt, language: String, historyMax: UInt16) async -> SavedRideSummary? {
        let store = store
        let plan = built.plan
        let playlistId = built.playlist.id
        let saved = try? await Task.detached(priority: .userInitiated) {
            try store.autoSave(request: request, plan: plan, playlistId: playlistId, language: language, historyMax: historyMax)
        }.value
        await reload()
        return saved
    }

    /// The saved ride ready to start (no build, no AI). nil (with a message) when it is gone or damaged.
    func load(id: String) async -> Loaded? {
        let store = store
        guard let ride = await guarded({ try store.get(id: id) }) else { return nil }
        return (ride, ride.toBuilt())
    }

    /// The rider keeps it (pruning leaves it), optionally naming it.
    @discardableResult
    func keep(id: String, name: String? = nil) async -> SavedRideSummary? {
        let store = store
        defer { refresh() }
        return await guarded { try store.keep(id: id, name: name) }
    }

    @discardableResult
    func rename(id: String, name: String) async -> SavedRideSummary? {
        let store = store
        defer { refresh() }
        return await guarded { try store.rename(id: id, name: name) }
    }

    func setFavorite(id: String, favorite: Bool) {
        let store = store
        Task {
            _ = await guarded { try store.setFavorite(id: id, favorite: favorite) }
            await reload()
        }
    }

    /// A swapped song: the saved ride keeps the new plan; nobody needs to be told when it fails.
    func replacePlan(id: String, plan: RidePlan, playlistId: String?) async {
        let store = store
        _ = try? await Task.detached(priority: .utility) {
            try store.replacePlan(id: id, plan: plan, playlistId: playlistId)
        }.value
        await reload()
    }

    /// Counts a ride started from a saved one; nobody needs to be told when it fails.
    func markRidden(id: String) async {
        let store = store
        _ = try? await Task.detached(priority: .utility) { try store.markRidden(id: id) }.value
        await reload()
    }

    func delete(id: String) {
        let store = store
        Task {
            _ = await guarded { try store.delete(id: id) }
            await reload()
        }
    }

    /// The `.homefiride` text of a saved ride, or nil (with a message).
    func export(id: String) async -> String? {
        let store = store
        return await guarded { try store.export(id: id) }
    }

    /// Adds a ride from `.homefiride` text as a new kept ride and says what happened.
    @discardableResult
    func `import`(text: String) async -> SavedRideSummary? {
        let refs = libraryRefs()
        do {
            let summary = try await store.import(json: text, library: refs)
            await reload()
            notes.post(String(localized: "Added \"\(summary.name)\" to My rides.", table: "RideSession"))
            return summary
        } catch {
            notes.post(Humane.message(for: error))
            return nil
        }
    }

    // MARK: - private

    private func reload() async {
        reloadGeneration += 1
        let generation = reloadGeneration
        let store = store
        let fresh = await Task.detached(priority: .utility) { store.list() }.value
        guard generation == reloadGeneration else { return }
        list = fresh
    }

    /// Runs a blocking core call off the main thread; a failure goes to the notes in plain words and gives nil.
    private func guarded<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async -> T? {
        do {
            return try await Task.detached(priority: .userInitiated, operation: work).value
        } catch {
            notes.post(Humane.message(for: error))
            return nil
        }
    }
}

/// The playlist format the core writes today (`PLAYLIST_FORMAT_VERSION`).
private let playlistFormatVersion: UInt32 = 1

extension SavedRide {
    /// What the player plays for a saved ride: a playlist of the plan's songs, under the ride's own playlist
    /// id when it has one. Android `SavedRide.toBuilt()`.
    func toBuilt() -> RideBuilt {
        let nowMs = UInt64(Date().timeIntervalSince1970 * 1000)
        let id = playlistId.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } ?? UUID().uuidString.lowercased()
        let playlist = HomePlaylist(
            version: playlistFormatVersion, id: id, name: plan.workout.name, description: "",
            createdMs: nowMs, updatedMs: nowMs,
            origin: .ride(origin: RideOrigin(workoutId: plan.workout.id, wish: plan.wish)),
            entries: plan.songs.map(\.entry), unmatched: [], sources: [], searchWidgetHtml: nil, tidalUuid: nil)
        return RideBuilt(plan: plan, playlist: playlist)
    }
}

import Foundation
import UIKit

/// Exercise mode on the phone: builds the ride through the core, plays it in the normal player (the ride is
/// saved as a HomeFi playlist), keeps the ride's clock at about 10 Hz and sounds the cues. All rules
/// (segments, cadence, cues) are the core's; this class only moves data between the player, the core and the
/// screens. Android `player/exercise/RideSession.kt` (the TV parts wait for a later round; the fade between
/// songs is a cut on iPhone).
///
/// Swift does not cancel a running Rust future: a cancelled build or swap keeps running in the core. Each one
/// carries a generation number and its result is dropped when a newer one (or a cancel) came after it.
@MainActor
@Observable
final class RideSession {
    /// The ride screen (or the summary) shows over the app; a ride keeps going while it is hidden.
    var isOpen = false
    private(set) var ui: Ui = .setup
    /// The setup's choices. Views may bind to it or use `updateForm`.
    var form: Form
    private(set) var chat = Chat()
    /// The ride's clock, about 10 times a second while riding; nil otherwise.
    private(set) var frame: Frame?
    /// The segment (song index of the plan) being swapped for another song, or nil when idle.
    private(set) var swapping: Int?
    /// The id of the saved ride being opened ("Ride again"): its button shows a spinner.
    private(set) var loadingRide: String?
    /// The song of the plan on screen being listened to before the ride, `loading` until the player plays it.
    private(set) var previewing: (song: Int, loading: Bool)?
    /// The bike calibration's clicks are sounding.
    private(set) var calibrating = false
    /// Artists the library has the most songs of in the genres picked (for "artists you like").
    private(set) var suggestions: [String] = []
    /// A line about the ride the screen shows once (songs skipped, ...); `dismissNotice()` clears it.
    private(set) var notice: String?

    /// The Exercise settings (also in the environment for the settings screen).
    let settings: ExerciseSettingsStore
    /// My rides.
    let rides: SavedRidesStore
    /// The offline button's state for each ride.
    let rideDownloads: RideDownloads

    // MARK: dependencies

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private let player: PlayerController
    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let notes: Notes
    @ObservationIgnored private let ai: AiReadiness?
    @ObservationIgnored private let spend: SpendGating?
    @ObservationIgnored private let cues = RideCues()

    // MARK: ride state

    @ObservationIgnored private var buildTask: Task<Void, Never>?
    @ObservationIgnored private var buildGeneration = 0
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var ride: ExerciseRide?
    @ObservationIgnored private var plan: RidePlan?
    /// Counts every change of `plan`, so a swap that took a while can tell the ride moved on.
    @ObservationIgnored private var planVersion = 0
    /// For each queue item, the plan's song it plays (an entry that can't play has no item). A swap replaces in place.
    @ObservationIgnored private var itemToSong: [Int] = []
    /// The ride's songs as queued, to notice when the rider put on something else.
    @ObservationIgnored private var rideMediaIds: [String] = []
    /// Items just replaced under the playing song (kept as Android does; the iOS player switches at once).
    @ObservationIgnored private var retiredMediaIds: [Int: String] = [:]
    /// The playlist being ridden (a swap changes one entry of it).
    @ObservationIgnored private var ridePlaylist: HomePlaylist?
    /// What the ride was built from: the core finds its memory of found songs with it.
    @ObservationIgnored private var rideRequest: RideRequest?
    /// The My rides entry this ride came from (a swap keeps it up to date).
    @ObservationIgnored private var ridingSavedId: String?
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var swapTask: Task<Void, Never>?
    @ObservationIgnored private var swapGeneration = 0
    @ObservationIgnored private var chatSession: ExerciseSession?
    /// "Ask before spending" was answered yes for this chat.
    @ObservationIgnored private var chatSpendAsked = false
    @ObservationIgnored private var nextLineId = 0
    @ObservationIgnored private var lastClick = RideSession.noClick
    /// The queue item already told to move on (the core said its part is over): one request per item.
    @ObservationIgnored private var skippedItem = RideSession.noItem
    @ObservationIgnored private var suggestionsGeneration = 0
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    /// The media id the preview put in the player (so stopping it never pauses anything else).
    @ObservationIgnored private var previewMediaId: String?
    /// The player reports its position 4 times a second: between reports the clock runs on from the last one.
    @ObservationIgnored private var positionAnchor: (item: Int, reportedMs: Double, atMs: UInt64)?
    /// The ride turned the screen's auto-lock off (and turns it back on when it ends).
    @ObservationIgnored private var holdsScreen = false

    private static let tickMs: UInt64 = 100
    private static let noClick: Int64 = -1
    private static let noItem = -1
    /// A song swapped in late still plays at least this long before its cut.
    private static let minCutMs: UInt64 = 1_000
    private static let clickSongStride: Int64 = 1_000_000
    /// The click is softer than the cues so it stays under the music.
    private static let clickGain: Float = 0.6
    /// A preview that hasn't started playing by then failed (no network, Tidal not answering).
    private static let previewLoadTimeoutMs: UInt64 = 20_000
    private static let previewPollMs: UInt64 = 100
    /// The furthest the clock runs on past the player's last report (it reports every 250 ms).
    private static let maxExtrapolationMs: UInt64 = 400
    /// A swap's listener: swaps show their own spinner, not the build's steps.
    private static let noGeneration = Int.min

    init(engine: HomefiEngine?, player: PlayerController, library: LibraryStore, notes: Notes,
         settings: ExerciseSettingsStore, rides: SavedRidesStore,
         ai: AiReadiness?, spend: SpendGating?, downloads: DownloadQueueing?) {
        self.engine = engine
        self.player = player
        self.library = library
        self.notes = notes
        self.settings = settings
        self.rides = rides
        self.ai = ai
        self.spend = spend
        rideDownloads = RideDownloads(downloads: downloads, library: library)
        form = Self.newForm(settings.settings, hasAi: ai?.hasProvider ?? false)
        cues.prepare()
        rides.refresh()
    }

    private var current: ExerciseSettings { settings.settings }

    // MARK: - screens

    /// Shows the ride (or its summary) over the app; the ride keeps going when it is hidden again.
    func open() { isOpen = true }

    func close() { isOpen = false }

    func dismissNotice() { notice = nil }

    // MARK: - setup

    func updateForm(_ change: (inout Form) -> Void) {
        change(&form)
    }

    /// Kotlin-style: `updateForm { f in var f = f; f.mix = true; return f }`.
    func updateForm(_ transform: (Form) -> Form) {
        form = transform(form)
    }

    /// The setup again (after a failed build, a preview or a summary).
    func backToSetup() {
        stopPreview()
        dropBuild()
        ui = .setup
    }

    private func resetSetup() {
        dropBuild()
        chatSession = nil
        chat = Chat()
        form = Self.newForm(current, hasAi: ai?.hasProvider ?? false)
        ui = .setup
    }

    private static func newForm(_ settings: ExerciseSettings, hasAi: Bool) -> Form {
        let request = exerciseDefaultRequest(settings: settings)
        return Form(minutes: Int(request.minutes), style: request.style, useAi: hasAi)
    }

    // MARK: - chat

    /// Opens the chat with the user's AI (HomeFi's fixed opener, no network).
    func startChat() {
        guard !chat.started, let ready = ai?.ready() else { return }
        let session = ExerciseSession(config: ready.config, apiKey: ready.key,
                                      request: form.toRequest(taste: current.taste), language: Language.tag)
        chatSession = session
        chatSpendAsked = false
        chat = Chat(thinking: true)
        Task {
            let turn = await session.start()
            guard chatSession === session else { return }
            showTurn(turn, applyRequest: false)
        }
    }

    func say(_ text: String) {
        guard let session = chatSession else { return }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !chat.thinking else { return }
        Task {
            // "ask before spending", once per conversation (its turns are one history item)
            if !chatSpendAsked {
                if let spend, !(await spend.allow(.rideChat)) { return }
                chatSpendAsked = true
            }
            guard chatSession === session, !chat.thinking else { return }
            chat.lines.append(ChatLine(id: takeLineId(), fromUser: true, text: clean))
            chat.replies = []
            chat.thinking = true
            chat.error = nil
            do {
                let turn = try await session.reply(text: clean)
                guard chatSession === session else { return }
                showTurn(turn, applyRequest: true)
            } catch {
                guard chatSession === session else { return }
                chat.thinking = false
                chat.error = Humane.message(for: error)
            }
        }
    }

    private func showTurn(_ turn: ExerciseTurn, applyRequest: Bool) {
        chat.lines.append(ChatLine(id: takeLineId(), fromUser: false, text: turn.text))
        chat.replies = turn.quickReplies
        chat.thinking = false
        if applyRequest { form.apply(turn.request) }
    }

    private func takeLineId() -> Int {
        defer { nextLineId += 1 }
        return nextLineId
    }

    // MARK: - build

    /// Builds the ride of the form from the setup (the build screen shows the steps).
    func build() { launchBuild(inPlace: false) }

    /// "New songs" from the preview: the same ride built again while the plan stays on screen with the progress
    /// in it. Everything is searched again and the AI is asked for other songs; a failure keeps this plan.
    func rebuild() {
        if case .preview = ui { launchBuild(inPlace: true) } else { launchBuild(inPlace: false) }
    }

    /// Stops the build: back to the setup, or (for "New songs") to the plan that was on screen.
    func cancelBuild() {
        dropBuild()
        if case .preview(let built, let saved, _, let error) = ui {
            ui = .preview(built, saved: saved, rebuilding: nil, rebuildError: error)
        } else {
            ui = .setup
        }
    }

    /// Forgets the running build: its result, whenever the core returns it, is ignored.
    private func dropBuild() {
        buildGeneration += 1
        buildTask?.cancel()
        buildTask = nil
    }

    private func launchBuild(inPlace: Bool) {
        stopPreview()
        dropBuild()
        let generation = buildGeneration
        let request = form.toRequest(taste: current.taste)
        let useAi = form.useAi
        buildTask = Task { await runBuild(generation: generation, request: request, useAi: useAi, inPlace: inPlace) }
    }

    private func runBuild(generation: Int, request: RideRequest, useAi: Bool, inPlace: Bool) async {
        let s = current
        let ready = useAi ? ai?.ready() : nil
        // "ask before spending": a no leaves the screen as it was
        if ready != nil, let spend, !(await spend.allow(.rideBuild)) { return }
        guard generation == buildGeneration else { return }
        let aiName = ready?.info.name
        if inPlace, case .preview(let built, let saved, _, _) = ui {
            ui = .preview(built, saved: saved, rebuilding: Building(progress: nil, aiName: aiName), rebuildError: nil)
        } else {
            ui = .building(nil, aiName: aiName)
        }
        // every step is inside the do: whatever fails ends on a worded error
        do {
            guard let engine else { throw RideSessionError.noCore }
            let built = try await engine.exerciseBuild(
                request: request, settings: s, ai: ready?.config, apiKey: ready?.key, language: Language.tag,
                library: library.refs(), listener: ProgressRelay(self, generation: generation))
            guard generation == buildGeneration else { return }
            // every successful build is kept in My rides so a good one can be ridden again without the AI
            let saved = await rides.autoSave(request: request, built: built, language: Language.tag, historyMax: s.rideHistoryMax)
            guard generation == buildGeneration else { return }
            ui = .preview(built, saved: saved, rebuilding: nil, rebuildError: nil)
            autoDownload(key: saved?.id ?? built.playlist.id, name: saved?.name ?? built.playlist.name, plan: built.plan)
        } catch {
            guard generation == buildGeneration else { return }
            let message = Humane.message(for: error)
            if case .preview(let built, let saved, _, _) = ui {
                ui = .preview(built, saved: saved, rebuilding: nil, rebuildError: message)
            } else {
                ui = .failed(message)
            }
        }
    }

    /// A step of the build, from the core's thread.
    fileprivate func progressed(_ progress: RideProgress, generation: Int) {
        guard generation == buildGeneration else { return }
        switch ui {
        case .building(_, let aiName):
            ui = .building(progress, aiName: aiName)
        case .preview(let built, let saved, .some(var building), let error):
            building.progress = progress
            ui = .preview(built, saved: saved, rebuilding: building, rebuildError: error)
        default:
            break
        }
    }

    // MARK: - taste

    /// The taste answers are settings: every change is saved and the next ride starts from it.
    func updateTaste(_ change: (inout RideTaste) -> Void) {
        settings.update { change(&$0.taste) }
    }

    func updateTaste(_ transform: (RideTaste) -> RideTaste) {
        settings.update { $0.taste = transform($0.taste) }
    }

    /// Re-reads the artists to suggest for `genres` (off the main thread; the newest call wins).
    func loadSuggestions(_ genres: Set<String>) {
        suggestionsGeneration += 1
        let generation = suggestionsGeneration
        let refs = library.refs()
        let wanted = genres.sorted()
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                exerciseArtistSuggestions(library: refs, genres: wanted)
            }.value
            guard generation == suggestionsGeneration else { return }
            suggestions = found
        }
    }

    // MARK: - saved rides

    /// Puts a saved ride's plan on the screen, ready to start: no build, no AI call. Only from the setup.
    func rideAgain(id: String) {
        guard ui == .setup, loadingRide == nil else { return }
        loadingRide = id
        Task {
            let loaded = await rides.load(id: id)
            loadingRide = nil
            // the rider may have started a build meanwhile
            guard let loaded, ui == .setup else { return }
            form.apply(loaded.ride.request)
            ui = .preview(loaded.built, saved: loaded.ride.summary, rebuilding: nil, rebuildError: nil)
        }
    }

    /// "Keep" on the preview: pruning will never remove this ride.
    func keepSaved() {
        updateSaved { [rides] id in await rides.keep(id: id) }
    }

    /// "Rename" on the preview (also keeps the ride).
    func renameSaved(_ name: String) {
        updateSaved { [rides] id in await rides.rename(id: id, name: name) }
    }

    private func updateSaved(_ change: @escaping @MainActor (String) async -> SavedRideSummary?) {
        guard case .preview(_, let saved?, _, _) = ui else { return }
        let id = saved.id
        Task {
            guard let fresh = await change(id) else { return }
            if case .preview(let built, let shown?, let rebuilding, let error) = ui, shown.id == id {
                ui = .preview(built, saved: fresh, rebuilding: rebuilding, rebuildError: error)
            }
        }
    }

    // MARK: - ride

    /// Saves the ride as a HomeFi playlist, plays it and starts the clock.
    func start(_ built: RideBuilt) {
        guard !starting else { return }
        // the ride takes the player: the preview just lets go of it
        forgetPreview()
        let items = RideQueue(playlist: built.playlist, localCopy: library.localCopy(path:isrc:))
        guard !items.items.isEmpty else {
            ui = .failed(String(localized: "None of the songs of this ride can play right now.", table: "RideSession"))
            return
        }
        starting = true
        let savedId: String? = if case .preview(_, let saved, _, _) = ui { saved?.id } else { nil }
        Task {
            defer { starting = false }
            if let engine {
                let playlist = built.playlist
                // a playlist that could not be saved still plays
                _ = try? await Task.detached(priority: .userInitiated) { try engine.homePlaylistSave(playlist: playlist) }.value
            }
            ridingSavedId = savedId
            if let savedId { Task { await rides.markRidden(id: savedId) } }
            if items.items.count < built.plan.songs.count {
                notice = String(localized: "Some songs of this ride are not on this phone and were skipped.", table: "RideSession")
            }
            setPlan(built.plan)
            ridePlaylist = built.playlist
            rideRequest = form.toRequest(taste: current.taste)
            itemToSong = items.itemToEntry
            rideMediaIds = items.items.map(\.mediaId)
            retiredMediaIds = [:]
            dropSwap()
            cues.reset()
            lastClick = Self.noClick
            skippedItem = Self.noItem
            positionAnchor = nil
            player.setQueue(items.items, start: 0, autoplay: true)
            ui = .riding(built.plan)
            isOpen = true
            startLoop()
        }
    }

    func togglePause() {
        player.toggle()
    }

    /// Ride on a TV from the phone comes in a later round on iPhone.
    func showOnTv() {
        notes.post(String(localized: "Showing the ride on a TV is coming soon on iPhone.", table: "RideSession"))
    }

    func skipSegment() {
        player.next()
    }

    /// The part playing now again from its start (the rider's "back"): its song from 0, the part's clock and its
    /// cues with it. A song swapped in mid-part now covers the whole part. The saved ride is left as it was.
    func repeatSegment() {
        guard let plan, ui.isRiding else { return }
        let itemIndex = max(player.index, 0)
        let songIndex = song(ofItem: itemIndex)
        let replayed = exerciseReplaySong(plan: plan, songIndex: UInt32(songIndex))
        setPlan(replayed)
        ui = .riding(replayed)
        skippedItem = Self.noItem
        lastClick = Self.noClick
        // the part's cues sound again: the ids seen the first time no longer count
        cues.reset()
        positionAnchor = nil
        player.seek(to: 0)
    }

    /// The rider ended the ride: the music stops and the summary shows what was done.
    func end() {
        guard let plan else { return }
        let view = frame?.view
        player.pause()
        finish(plan, elapsedS: Int(view?.elapsedS ?? 0), completed: false, marker: view?.marker)
    }

    /// From the summary: the same setup again, ready for another ride.
    func again() {
        isOpen = false
        ui = .setup
    }

    /// From the summary: back to the setup and out.
    func leave() {
        isOpen = false
        resetSetup()
    }

    private func finish(_ plan: RidePlan, elapsedS: Int, completed: Bool, marker: ProfilePoint? = nil) {
        let recap = exerciseRecap(workout: plan.workout, bike: current.bike, rider: current.rider, elapsedS: UInt32(max(elapsedS, 0)))
        loop?.cancel()
        loop = nil
        dropSwap()
        cues.hold()
        frame = nil
        self.plan = nil
        ride = nil
        planVersion += 1
        releaseScreen()
        ui = .finished(plan, elapsedS: elapsedS, completed: completed, recap: recap, marker: completed ? nil : marker)
        isOpen = true
    }

    private func setPlan(_ newPlan: RidePlan) {
        plan = newPlan
        planVersion += 1
        ride = ExerciseRide(plan: newPlan, bike: current.bike, rider: current.rider)
    }

    private func song(ofItem itemIndex: Int) -> Int {
        itemToSong.indices.contains(itemIndex) ? itemToSong[itemIndex] : itemIndex
    }

    private func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
                try? await Task.sleep(for: .milliseconds(Self.tickMs))
            }
        }
    }

    private func tick() {
        guard let ride, let plan else { return }
        let itemIndex = max(player.index, 0)
        // the rider started other music: the ride is over (the music is left alone)
        let mediaId = player.mediaId
        let rideId = rideMediaIds.indices.contains(itemIndex) ? rideMediaIds[itemIndex] : nil
        if mediaId != rideId {
            // a song was just swapped in under the player: wait for it to show up
            if let mediaId, mediaId == retiredMediaIds[itemIndex] { return }
            finish(plan, elapsedS: Int(frame?.view.elapsedS ?? 0), completed: false)
            return
        }
        retiredMediaIds[itemIndex] = nil
        let songIndex = song(ofItem: itemIndex)
        let now = PlayerController.nowMs
        // the song loading (a Tidal fetch) holds the clock, like a paused ride
        let playing = player.isPlaying && !player.isLoading
        let positionMs = livePosition(player, item: itemIndex, playing: playing, now: now)
        let view = ride.view(queueIndex: UInt32(songIndex), positionMs: positionMs, nowMs: now)
        frame = Frame(view: view, playing: playing, takenAtMs: now,
                      song: plan.songs.indices.contains(songIndex) ? plan.songs[songIndex] : nil,
                      nextSong: plan.songs.indices.contains(songIndex + 1) ? plan.songs[songIndex + 1] : nil)

        let s = current
        if s.audibleCues {
            if playing { cues.schedule(view.cues, volume: s.cueVolume) } else { cues.hold() }
        }
        if s.metronomeClick, playing { clickOnStroke(view, songIndex: songIndex, settings: s) }
        holdScreen(s.keepScreenOn)

        if view.finished {
            finish(plan, elapsedS: Int(view.totalS), completed: true)
        } else if view.skipToNext, skippedItem != itemIndex {
            // the song is longer than its part: move on at the planned time, once per song (a cut on iPhone)
            skippedItem = itemIndex
            if itemIndex < rideMediaIds.count - 1 {
                player.next()
            } else {
                player.pause()
                finish(plan, elapsedS: Int(view.totalS), completed: true)
            }
        }
    }

    /// Where the song is now: the player's last report (4 per second) plus the time since, while it plays.
    private func livePosition(_ player: PlayerController, item: Int, playing: Bool, now: UInt64) -> UInt64 {
        let reported = max(player.positionMs, 0)
        // a new report, another song, or not running (so a resume does not jump ahead): the clock restarts here
        if !playing || positionAnchor?.item != item || positionAnchor?.reportedMs != reported {
            positionAnchor = (item, reported, now)
        }
        guard playing, let anchor = positionAnchor else { return UInt64(reported) }
        let since = min(now &- anchor.atMs, Self.maxExtrapolationMs)
        return UInt64(reported) + since
    }

    /// One click per pedal stroke, scheduled just ahead so it lands on the beat the pulse draws.
    private func clickOnStroke(_ view: RideView, songIndex: Int, settings s: ExerciseSettings) {
        let pulse = view.pulse
        guard pulse.strokeMs > 0 else { return }
        let position = Double(pulse.songPositionMs) - Double(s.pulseOffsetMs)
        let sinceFirst = position - pulse.firstBeatMs
        let stroke = (sinceFirst / pulse.strokeMs).rounded(.up)
        let inMs = stroke * pulse.strokeMs - sinceFirst
        guard stroke.isFinite, inMs.isFinite else { return }
        let key = Int64(songIndex) * Self.clickSongStride + Int64(stroke)
        if inMs < Double(Self.tickMs) * 1.5, key != lastClick {
            lastClick = key
            cues.click(inMs: Int(inMs), volume: s.cueVolume * Self.clickGain)
        }
    }

    /// Keeps the screen awake while riding when the setting says so.
    private func holdScreen(_ wanted: Bool) {
        guard wanted != holdsScreen else { return }
        holdsScreen = wanted
        UIApplication.shared.isIdleTimerDisabled = wanted
    }

    private func releaseScreen() {
        holdScreen(false)
    }

    // MARK: - preview listen

    /// A quick listen to song `songIndex` of the plan on screen (about 30 s from its middle, core
    /// `exercisePreviewWindow`), alone in the player; the same song again stops it. It loads until the player
    /// really plays it (a Tidal song is fetched first) and pauses by itself at the window's end.
    func previewSong(_ songIndex: Int) {
        if previewing?.song == songIndex { return stopPreview() }
        guard case .preview(let built, _, _, _) = ui, built.plan.songs.indices.contains(songIndex) else { return }
        let song = built.plan.songs[songIndex]
        guard let item = PlayItem(entry: song.entry, localCopy: library.localCopy(path:isrc:)) else {
            notes.post(Self.previewFailedText)
            return
        }
        let window = exercisePreviewWindow(durationMs: song.entry.durationMs)
        previewTask?.cancel()
        previewMediaId = item.mediaId
        previewing = (songIndex, true)
        previewTask = Task {
            defer {
                if previewing?.song == songIndex { previewing = nil }
                if previewMediaId == item.mediaId { previewMediaId = nil }
            }
            player.setQueue([item], start: 0, autoplay: false)
            player.seek(to: Double(window.fromMs))
            player.play()
            guard await waitUntilHeard(player, mediaId: item.mediaId) else {
                if !Task.isCancelled { notes.post(player.error ?? Self.previewFailedText) }
                return
            }
            previewing = (songIndex, false)
            try? await Task.sleep(for: .milliseconds(window.lengthMs))
            guard !Task.isCancelled else { return }
            pausePreview()
        }
    }

    /// true once the player plays `mediaId`; false when it stopped, failed, moved on or took too long.
    private func waitUntilHeard(_ player: PlayerController, mediaId: String) async -> Bool {
        let deadline = PlayerController.nowMs + Self.previewLoadTimeoutMs
        while !Task.isCancelled, PlayerController.nowMs < deadline {
            guard player.mediaId == mediaId, player.isPlaying else { return false }
            if !player.isLoading { return true }
            try? await Task.sleep(for: .milliseconds(Self.previewPollMs))
        }
        return false
    }

    /// Stops the preview (the player pauses only if the preview is still what it plays).
    func stopPreview() {
        pausePreview()
        forgetPreview()
    }

    /// Lets go of the preview without touching the player (the ride takes it).
    private func forgetPreview() {
        previewTask?.cancel()
        previewTask = nil
        previewMediaId = nil
        previewing = nil
    }

    private func pausePreview() {
        guard let previewMediaId, player.mediaId == previewMediaId else { return }
        player.pause()
    }

    private static var previewFailedText: String {
        String(localized: "This song couldn't play. Check the connection and try again.", table: "RideSession")
    }

    // MARK: - swap

    /// Puts another song in segment `segmentIndex` (the plan's song index). On the preview it replaces the song in
    /// the plan. While riding, a song still to come is replaced in the queue; the song playing now (`current`) is
    /// replaced by a clean cut (the new one starts at its beginning, the part's clock goes on). A song already
    /// behind, or a ride that moved on while the search ran, is left alone. A failure goes to the notes.
    func swapSong(segmentIndex: Int, current isCurrent: Bool) {
        guard swapping == nil else { return }
        stopPreview()
        let shown = ui
        let preview: (RideBuilt, SavedRideSummary?)? = if case .preview(let b, let s, _, _) = shown { (b, s) } else { nil }
        guard preview != nil || shown.isRiding else { return }
        swapGeneration += 1
        let generation = swapGeneration
        swapTask = Task {
            // "ask before spending" when the swap may ask the AI; a no keeps the song
            if current.swapUsesAi, let spend, !(await spend.allow(.rideSwap)) { return }
            guard generation == swapGeneration else { return }
            swapping = segmentIndex
            defer { if generation == swapGeneration { swapping = nil } }
            do {
                if let preview {
                    let (built, saved) = preview
                    try await swapInPreview(built: built, saved: saved, segmentIndex: segmentIndex, generation: generation)
                } else {
                    try await swapWhileRiding(segmentIndex: segmentIndex, current: isCurrent, generation: generation)
                }
            } catch {
                if generation == swapGeneration { notes.post(Humane.message(for: error)) }
            }
        }
    }

    /// Forgets a running swap: its result is ignored.
    private func dropSwap() {
        swapGeneration += 1
        swapTask?.cancel()
        swapTask = nil
        swapping = nil
    }

    private func swapInPreview(built: RideBuilt, saved: SavedRideSummary?, segmentIndex: Int, generation: Int) async throws {
        let request = form.toRequest(taste: current.taste)
        let swapped = try await runSwap(request: request, built: built, segmentIndex: segmentIndex, atSegmentMs: 0)
        guard generation == swapGeneration else { return }
        // the plan on screen may have been replaced (a rebuild, back to the setup) while the song was searched
        guard case .preview(let shownBuilt, let shownSaved, let rebuilding, let error) = ui, shownBuilt == built else { return }
        ui = .preview(swapped, saved: shownSaved, rebuilding: rebuilding, rebuildError: error)
        if let saved { await rides.replacePlan(id: saved.id, plan: swapped.plan, playlistId: nil) }
        autoDownload(key: saved?.id ?? swapped.playlist.id, name: saved?.name ?? swapped.playlist.name, plan: swapped.plan)
    }

    private func swapWhileRiding(segmentIndex: Int, current isCurrent: Bool, generation: Int) async throws {
        guard let playlist = ridePlaylist, let request = rideRequest, let ridden = plan,
              ridden.songs.indices.contains(segmentIndex) else { return }
        let song = ridden.songs[segmentIndex]
        let version = planVersion
        guard let itemIndex = itemToSong.firstIndex(of: segmentIndex) else {
            notes.post(String(localized: "None of the songs of this ride can play right now.", table: "RideSession"))
            return
        }
        let playing = player.index
        // the screen's "current song" is the player's truth: a tap on a song already gone by does nothing
        let live = itemIndex == playing
        if itemIndex < playing || (isCurrent && !live) { return }
        let positionMs = UInt64(max(player.positionMs, 0))
        let startedAtMs = song.atSegmentMs + (live ? positionMs : 0)
        let swapped = try await runSwap(request: request, built: RideBuilt(plan: ridden, playlist: playlist),
                                        segmentIndex: segmentIndex, atSegmentMs: live ? startedAtMs : 0)

        // time went by while the song was searched: the ride may have moved on, and the part's clock with it
        guard generation == swapGeneration, planVersion == version else { return }
        let nowPlaying = player.index
        if (live && nowPlaying != itemIndex) || (!live && nowPlaying >= itemIndex) { return }
        guard swapped.plan.songs.indices.contains(segmentIndex) else { return }
        let entry = swapped.plan.songs[segmentIndex].entry
        guard let item = PlayItem(entry: entry, localCopy: library.localCopy(path:isrc:)) else {
            notes.post(String(localized: "None of the songs of this ride can play right now.", table: "RideSession"))
            return
        }
        let lateMs = Int64(song.atSegmentMs) + Int64(max(player.positionMs, 0)) - Int64(startedAtMs)
        let newPlan = live ? Self.withLiveClock(swapped.plan, segmentIndex: segmentIndex, lateMs: lateMs) : swapped.plan
        commitSwap(newPlan, playlist: swapped.playlist, itemIndex: itemIndex, newMediaId: item.mediaId, live: live)
        player.replace(at: itemIndex, with: item)
        if let engine {
            let saved = swapped.playlist
            _ = try? await Task.detached(priority: .utility) { try engine.homePlaylistSave(playlist: saved) }.value
        }
        if let ridingSavedId { await rides.replacePlan(id: ridingSavedId, plan: newPlan, playlistId: swapped.playlist.id) }
        // the new song streams now; with the setting on it is downloaded for the next ride too
        autoDownload(key: ridingSavedId ?? swapped.playlist.id, name: swapped.playlist.name, plan: newPlan)
    }

    /// The core's swap: the AI only when the setting lets the swap ask it.
    private func runSwap(request: RideRequest, built: RideBuilt, segmentIndex: Int, atSegmentMs: UInt64) async throws -> RideBuilt {
        guard let engine else { throw RideSessionError.noCore }
        let s = current
        let ready = s.swapUsesAi ? ai?.ready() : nil
        return try await engine.exerciseSwap(
            request: request, built: built, segmentIndex: UInt32(segmentIndex), atSegmentMs: atSegmentMs, settings: s,
            ai: ready?.config, apiKey: ready?.key, language: Language.tag, library: library.refs(),
            listener: ProgressRelay(self, generation: Self.noGeneration))
    }

    /// The song swapped in after `lateMs` of searching: its clock starts later and its cut comes that much sooner.
    static func withLiveClock(_ newPlan: RidePlan, segmentIndex: Int, lateMs: Int64) -> RidePlan {
        guard lateMs > 0, newPlan.songs.indices.contains(segmentIndex) else { return newPlan }
        var plan = newPlan
        let late = UInt64(lateMs)
        plan.songs[segmentIndex].atSegmentMs += late
        if let playMs = plan.songs[segmentIndex].playMs {
            plan.songs[segmentIndex].playMs = max(playMs > late ? playMs - late : 0, minCutMs)
        }
        return plan
    }

    /// The ride goes on with the new plan: same queue slot, a ride object for the new plan, the clock starts over
    /// for that song.
    private func commitSwap(_ newPlan: RidePlan, playlist: HomePlaylist, itemIndex: Int, newMediaId: String, live: Bool) {
        let old = rideMediaIds.indices.contains(itemIndex) ? rideMediaIds[itemIndex] : nil
        setPlan(newPlan)
        ridePlaylist = playlist
        if ui.isRiding { ui = .riding(newPlan) }
        guard rideMediaIds.indices.contains(itemIndex) else { return }
        rideMediaIds[itemIndex] = newMediaId
        if live {
            if let old, old != newMediaId { retiredMediaIds[itemIndex] = old }
            skippedItem = Self.noItem
            positionAnchor = nil
        }
    }

    /// "Download each new ride's songs automatically": queues the plan's Tidal songs that are not on the phone.
    private func autoDownload(key: String, name: String, plan: RidePlan) {
        guard current.autoDownloadRides else { return }
        rideDownloads.download(key: key, name: name, songs: plan.songs.map(\.songSource))
    }

    // MARK: - bike calibration

    /// The calibration's metronome: a click every turn at `rpm` (80 RPM = 750 ms) for `seconds`, at the cue volume.
    func playClickTrain(seconds: Int, rpm: Int) {
        calibrating = true
        cues.playClickTrain(seconds: seconds, rpm: rpm, volume: current.cueVolume) { [weak self] in
            self?.calibrating = false
        }
    }

    func stopClickTrain() {
        cues.stopClickTrain()
        calibrating = false
    }
}

/// The build's steps, from a Rust thread to the main actor. Holds the session weakly: the core may call it
/// after the screen moved on, and a stale generation is ignored there.
private final class ProgressRelay: RideListener, @unchecked Sendable {
    private weak var session: RideSession?
    private let generation: Int

    @MainActor
    init(_ session: RideSession, generation: Int) {
        self.session = session
        self.generation = generation
    }

    func onProgress(progress: RideProgress) {
        let generation = generation
        Task { @MainActor [weak session] in session?.progressed(progress, generation: generation) }
    }
}

enum RideSessionError: LocalizedError {
    case noCore
    var errorDescription: String? { String(localized: "The HomeFi core did not start.", table: "RideSession") }
}

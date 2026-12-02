import AVFoundation
import os

/// The ride's sounds: the core synthesizes each cue once into a small WAV in memory and one `AVAudioPlayer`
/// per kind plays it (no file, no decoder at the moment of the cue). `schedule` is handed every view's cues:
/// each one (by its stable id) sounds once, at its moment. Android `RideCues.kt`. Main actor only.
@MainActor
final class RideCues {
    private var players: [CueKind: AVAudioPlayer] = [:]
    /// Cue ids already sounded or waiting for their moment, so a view repeating a cue never doubles it.
    private var handled = Set<UInt32>()
    private var waiting: [UInt32: DispatchWorkItem] = [:]
    private var clickTrain: Task<Void, Never>?
    private var prepared = false

    private nonisolated static let sampleRateHz: UInt32 = 44_100
    /// A cue a little late still sounds; one further in the past belongs to a view that arrived late.
    private nonisolated static let lateToleranceMs: Int64 = 400
    private nonisolated static let msPerMinute = 60_000
    private nonisolated static let trainRpm = 20...200
    private nonisolated static let trainSeconds = 1...120
    private nonisolated static let allKinds: [CueKind] = [
        .countdown3, .countdown2, .countdown1, .change, .standing, .seated, .sprintGo, .recover, .finish, .click, .resistance,
    ]
    private nonisolated static let log = Logger(subsystem: "com.perseusoft.homefi", category: "RideCues")

    /// Synthesizes and loads every cue (once); a cue that fails to load is skipped when it is due.
    func prepare() {
        guard !prepared else { return }
        prepared = true
        Task {
            let sounds = await Task.detached(priority: .userInitiated) {
                Self.allKinds.map { ($0, exerciseCueWav(kind: $0, sampleRate: Self.sampleRateHz)) }
            }.value
            for (kind, data) in sounds {
                do {
                    let player = try AVAudioPlayer(data: data)
                    player.prepareToPlay()
                    players[kind] = player
                } catch {
                    Self.log.warning("could not load the \(String(describing: kind), privacy: .public) cue")
                }
            }
        }
    }

    /// Sounds the cues of the latest view at their moments (louder or quieter with `volume`, 0...1).
    func schedule(_ cues: [RideCue], volume: Float) {
        for cue in cues {
            if handled.contains(cue.id) || cue.inMs < -Self.lateToleranceMs { continue }
            handled.insert(cue.id)
            let delayMs = max(cue.inMs, 0)
            if delayMs == 0 {
                play(cue.kind, volume: volume)
                continue
            }
            let kind = cue.kind
            let id = cue.id
            let task = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.waiting[id] = nil
                    self?.play(kind, volume: volume)
                }
            }
            waiting[id] = task
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(delayMs)), execute: task)
        }
    }

    /// One click of the metronome, `inMs` from now.
    func click(inMs: Int, volume: Float) {
        if inMs <= 0 { return play(.click, volume: volume) }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(inMs)) { [weak self] in
            MainActor.assumeIsolated { self?.play(.click, volume: volume) }
        }
    }

    /// The bike calibration's metronome: one click per pedal turn at `rpm` (80 RPM = 750 ms) for `seconds`,
    /// then `onDone`. Each click is timed from the start, so the beat does not drift. A running train is replaced.
    func playClickTrain(seconds: Int, rpm: Int, volume: Float, onDone: @escaping @MainActor () -> Void) {
        stopClickTrain()
        let intervalMs = Self.msPerMinute / min(max(rpm, Self.trainRpm.lowerBound), Self.trainRpm.upperBound)
        let lengthMs = min(max(seconds, Self.trainSeconds.lowerBound), Self.trainSeconds.upperBound) * 1000
        let total = max(1, lengthMs / intervalMs)
        clickTrain = Task { [weak self] in
            let clock = ContinuousClock()
            let start = clock.now
            for played in 0..<total {
                try? await clock.sleep(until: start + .milliseconds(played * intervalMs))
                guard !Task.isCancelled else { return }
                self?.play(.click, volume: volume)
            }
            // the last click is heard before the sheet says it is over
            try? await clock.sleep(until: start + .milliseconds(total * intervalMs))
            guard !Task.isCancelled else { return }
            self?.clickTrain = nil
            onDone()
        }
    }

    /// Stops the calibration clicks at once.
    func stopClickTrain() {
        clickTrain?.cancel()
        clickTrain = nil
    }

    /// Playback paused: cues still waiting will be offered again by the next views, at their new moments.
    func hold() {
        for (id, task) in waiting {
            task.cancel()
            handled.remove(id)
        }
        waiting.removeAll()
    }

    /// A new ride (or a part again): no cue seen before counts.
    func reset() {
        hold()
        handled.removeAll()
    }

    func play(_ kind: CueKind, volume: Float) {
        guard let player = players[kind] else { return }
        player.volume = min(max(volume, 0), 1)
        // the same sound again before the last one ended starts it over
        player.currentTime = 0
        player.play()
    }
}

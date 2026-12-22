import SwiftUI

// The ride screen (port of Android `RideScreen.kt`). Always dark unless `ride_always_dark` is off: the screen is
// looked at while sweating, in any room. Designed for portrait and landscape (phone on the handlebar).

/// Hold this long on End to end the ride (a wet thumb never ends it by accident).
private let holdToEndSeconds: Double = 1.2
/// From this width the two-column layout is used.
private let wideWidth: CGFloat = 600
private let ringReference: CGFloat = 250

/// The ring's range on a phone (its numbers still read from the saddle).
private let ringMin: CGFloat = 160
private let ringMax: CGFloat = 260
private let ringPortraitMax: CGFloat = 250
private let ringPortraitMin: CGFloat = 140

/// Landscape: padding 12, the two columns weigh 1 : 1.5; below the ring come the effort, the song and (with a next part) its card.
private let screenPad: CGFloat = 12
private let columnGap: CGFloat = 12
private let columnShare: CGFloat = 1 / 2.5
private let belowRing: CGFloat = 92
private let nextCardHeight: CGFloat = 60
private let levelLine: CGFloat = 20
private let clockRow: CGFloat = 48

/// Portrait: the height everything but the ring and the mountain takes, and the mountain (smaller on a short phone).
private let compactMountain: CGFloat = 128
private let tallMountain: CGFloat = 172
private let shortPhone: CGFloat = 700
private let progressRow: CGFloat = 24
private let phoneFixed: CGFloat = 520
private let iconControl: CGFloat = 48
private let bigControl: CGFloat = 56
private let pauseHeight: CGFloat = 64
private let bigPauseWidth: CGFloat = 160
private let rpmSize: CGFloat = 96
private let rpmSizeThreeDigits: CGFloat = 80
private let clockSize: CGFloat = 36
private let speedPerRing: CGFloat = 0.30
private let stepChipSeconds: Double = 4
private let minStepIndex = 2
private let soonAlpha = 0.14
private let ringGlowAlpha = 0.28
private let ringUnitPerRing: CGFloat = 0.075
private let ringSmallPerRing: CGFloat = 0.085
private let ringGoPerRing: CGFloat = 0.08
private let dashLength: CGFloat = 14
private let dashGap: CGFloat = 10

/// The dark surface of the ride (the app's dark background, never pure black).
let rideDarkBackground = Color(rideHex: 0x0A121D)

/// What the controls do; the screen builds it once and the icon row, the big pills and the paused overlay share it.
private struct RideActions {
    let zone: Color
    let paused: Bool
    let lastPart: Bool
    let onPause: () -> Void
    let onSkip: () -> Void
    let onRepeat: () -> Void
    let onEnd: () -> Void
    let onEndHold: () -> Void
}

struct RideScreen: View {
    let plan: RidePlan
    /// The ride's latest look (10 times a second).
    let frame: RideSession.Frame
    @Environment(RideSession.self) private var ride
    @Environment(\.colorScheme) private var scheme
    @State private var confirmEnd = false
    @State private var confirmSkip = false
    @State private var confirmRepeat = false
    @State private var confirmSwap = false

    var body: some View {
        let settings = ride.settings.settings
        screen(frame, settings)
        // a buzz on every part change (not on every stroke: battery and annoyance)
        .onChange(of: frame.view.segmentIndex) { _, segment in
            if settings.hapticCues, segment > 0 { Haptics.notify(.success) }
        }
        // a fallback ("the TV did not join", a skipped song) shows once as a note
        .onChange(of: ride.notice) { _, text in
            if let text {
                notes.post(text)
                ride.dismissNotice()
            }
        }
    }

    @Environment(Notes.self) private var notes

    @ViewBuilder
    private func screen(_ current: RideSession.Frame, _ settings: ExerciseSettings) -> some View {
        let v = current.view
        let zone = v.kind.zoneColor(scheme)
        let paused = !current.playing
        let actions = RideActions(
            zone: zone, paused: paused, lastPart: Int(v.segmentIndex) >= Int(v.segmentCount) - 1,
            onPause: { ride.togglePause() }, onSkip: { confirmSkip = true }, onRepeat: { confirmRepeat = true },
            onEnd: { confirmEnd = true }, onEndHold: { ride.end() },
        )
        let swap = SwapState(enabled: settings.rideSwap, busy: ride.swapping != nil) { confirmSwap = true }
        let hotPoints = exerciseHotPoints(workout: plan.workout)
        GeometryReader { geo in
            ZStack {
                if geo.size.width >= wideWidth {
                    wide(geo.size, current, settings, zone, actions, swap, hotPoints)
                } else {
                    portrait(geo.size, current, settings, zone, actions, swap, hotPoints)
                }
                if settings.rideCallouts && !paused { RideCalloutLayer(callout: v.callout, zone: zone) }
                if paused { PausedOverlay(actions: actions) }
            }
        }
        .alert(skipTitle(v), isPresented: $confirmSkip) {
            Button(ex("ex_skip_do")) { ride.skipSegment() }
            Button(ex("ex_keep"), role: .cancel) {}
        } message: {
            if let next = v.next { Text(ex("ex_next_line_unit", next.shown.withUnit, next.position.displayName)) }
        }
        .alert(ex("ex_repeat_q", v.kind.displayName), isPresented: $confirmRepeat) {
            Button(ex("ex_repeat_do")) { ride.repeatSegment() }
            Button(ex("ex_keep"), role: .cancel) {}
        } message: {
            Text(ex("ex_repeat_body"))
        }
        // the screen-reader path: holding is hard, so a dialog confirms
        .alert(ex("ex_end_q"), isPresented: $confirmEnd) {
            Button(ex("ex_end"), role: .destructive) { ride.end() }
            Button(ex("ex_keep"), role: .cancel) {}
        }
        .confirmationDialog(ex("ex_swap_title"), isPresented: $confirmSwap, titleVisibility: .visible) {
            if let now = songIndex(current.song) {
                Button(ex("ex_swap_do")) { ride.swapSong(segmentIndex: now, current: true) }
            }
            if let later = songIndex(current.nextSong) {
                Button(ex("ex_swap_next")) { ride.swapSong(segmentIndex: later, current: false) }
            }
            Button(ex("ex_swap_keep"), role: .cancel) {}
        } message: {
            Text(ex("ex_swap_body", v.shown.rangeWithUnit))
        }
    }

    private func toggleKaraoke() {
        ride.settings.update { $0.rideKaraoke.toggle() }
    }

    private func skipTitle(_ v: RideView) -> String {
        v.next.map { ex("ex_skip_q", $0.kind.displayName) } ?? ex("ex_skip")
    }

    /// The song's place in the plan (the swap names a song by it).
    private func songIndex(_ song: PlannedSong?) -> Int? {
        guard let song else { return nil }
        return plan.songs.firstIndex(of: song)
    }

    // MARK: layouts

    private func wide(
        _ size: CGSize, _ current: RideSession.Frame, _ settings: ExerciseSettings, _ zone: Color,
        _ actions: RideActions, _ swap: SwapState, _ hotPoints: [HotPoint],
    ) -> some View {
        // the two columns: the ring with what the rider reads at arm's length, and the mountain with the controls over it
        let v = current.view
        let contentH = size.height - 2 * screenPad
        let columnI = (size.width - 2 * screenPad - columnGap) * columnShare
        let below = belowRing + clockRow + (v.next != nil ? nextCardHeight : 0) + (v.level != nil ? levelLine : 0)
        let ring = min(max(min(columnI, contentH - below), ringMin), ringMax).rounded(.down)
        return HStack(spacing: columnGap) {
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                RideRing(frame: current, settings: settings, zone: zone, size: ring)
                // the part's time left right under the target: in sight with the mountain or the lyrics
                PartClock(v: v, size: clockSize)
                EffortLine(v: v, zone: zone)
                NextCard(frame: current, bigNumber: settings.rideBigNumber)
                PositionAndSong(frame: current, swap: swap)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 8) {
                TopRow(frame: current, zone: zone, showClock: false, onHide: { ride.close() }) {
                    if !settings.rideBigControls { IconControls(actions: actions) }
                }
                MountainBlock(plan: plan, hotPoints: hotPoints, frame: current, haptic: settings.hapticCues, karaoke: settings.rideKaraoke, speedText: courseSpeedLine(current.view.course, settings), onToggleKaraoke: toggleKaraoke)
            }
            .frame(maxWidth: .infinity)
            .layoutPriority(0.5)
            if settings.rideBigControls { BigControls(actions: actions, vertical: true) }
        }
        .padding(screenPad)
    }

    private func portrait(
        _ size: CGSize, _ current: RideSession.Frame, _ settings: ExerciseSettings, _ zone: Color,
        _ actions: RideActions, _ swap: SwapState, _ hotPoints: [HotPoint],
    ) -> some View {
        // the controls stay pinned at the bottom on any phone; the ring gives up size first
        let v = current.view
        let ring = min(max((size.height - phoneFixed).rounded(.down), ringPortraitMin), ringPortraitMax)
        let mountain = size.height < shortPhone ? compactMountain : tallMountain
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 8) {
                    TopRow(frame: current, zone: zone, showClock: true, onHide: { ride.close() }) { EmptyView() }
                    RideRing(frame: current, settings: settings, zone: zone, size: ring)
                    EffortLine(v: v, zone: zone)
                    PositionAndSong(frame: current, swap: swap)
                    NextCard(frame: current, bigNumber: settings.rideBigNumber)
                    MountainBlock(plan: plan, hotPoints: hotPoints, frame: current, haptic: settings.hapticCues, karaoke: settings.rideKaraoke, speedText: courseSpeedLine(current.view.course, settings), onToggleKaraoke: toggleKaraoke)
                        .frame(height: mountain + progressRow)
                }
                .padding(screenPad)
            }
            .scrollBounceBehavior(.basedOnSize)
            if settings.rideBigControls {
                BigControls(actions: actions, vertical: false)
            } else {
                // stop on the left (thumb-safe), pause in the middle, skip on the right
                HStack {
                    HoldToEnd(onAccessibleEnd: actions.onEnd, onHeld: actions.onEndHold)
                    Spacer()
                    RepeatIcon(actions: actions)
                    Spacer()
                    PauseIcon(actions: actions)
                    Spacer()
                    SkipIcon(actions: actions)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }
        }
    }
}

// MARK: - pieces

/// Whether the song line can open the swap dialog, whether a swap is already running, and what a tap does.
private struct SwapState {
    let enabled: Bool
    let busy: Bool
    let onAsk: () -> Void
}

/// Hide (back to the app, the ride goes on), the zone, the time left and, in landscape, the icon controls: one row.
/// In landscape the time left sits under the ring instead (`showClock` false), next to the target.
private struct TopRow<Trailing: View>: View {
    let frame: RideSession.Frame
    let zone: Color
    let showClock: Bool
    let onHide: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onHide) {
                Image(systemName: "chevron.down").font(.title3.weight(.semibold)).frame(width: iconControl, height: iconControl)
            }
            .accessibilityLabel(ex("ex_minimize"))
            // the part's name, with seated / standing as its icon, takes all the room the timer leaves
            PartChip(v: frame.view, zone: zone)
            Spacer(minLength: 0)
            if showClock { PartClock(v: frame.view, size: clockSize).padding(.horizontal, 4) }
            trailing
        }
    }
}

/// The part's time left, big enough to read at arm's length.
private struct PartClock: View {
    let v: RideView
    let size: CGFloat

    var body: some View {
        Text(rideClock(Int(v.remainingS)))
            .font(.system(size: size, weight: .heavy)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityHidden(true)
    }
}

/// The part's name in its zone colour, led by the seated / standing icon (read out as "Warm-up, Seated").
private struct PartChip: View {
    let v: RideView
    let zone: Color

    var body: some View {
        let name = v.kind.displayName
        HStack(spacing: 6) {
            Image(systemName: v.position.isSeated ? "figure.seated.side" : "figure.stand").font(.system(size: 16)).foregroundStyle(zone)
            Text(name).font(.system(size: 15, weight: .bold)).foregroundStyle(zone).lineLimit(1)
        }
        .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 6)
        .overlay(Capsule().strokeBorder(zone, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(v.position.displayName)")
    }
}

/// The song playing, the whole line to itself; the line is the tap target that swaps the song (the arrows say so).
private struct PositionAndSong: View {
    let frame: RideSession.Frame
    let swap: SwapState

    var body: some View {
        let canSwap = swap.enabled && frame.song != nil && !swap.busy
        let row = HStack(spacing: 8) {
            Image(systemName: "music.note").foregroundStyle(.secondary)
            SongLine(frame: frame, swapping: swap.busy)
            Spacer(minLength: 0)
            if canSwap { Image(systemName: "arrow.left.arrow.right").font(.footnote).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, minHeight: iconControl, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        if canSwap, let song = frame.song {
            Button(action: swap.onAsk) { row }
                .buttonStyle(.plain)
                .accessibilityLabel(ex("ex_swap_song_cd", song.entry.title))
        } else {
            row
        }
    }
}

private struct SongLine: View {
    let frame: RideSession.Frame
    let swapping: Bool

    var body: some View {
        if let song = frame.song {
            HStack(spacing: 8) {
                if swapping { ProgressView().controlSize(.small) }
                Text(swapping ? ex("ex_swap_working") : "\(song.entry.title) · \(song.entry.artist)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

/// What comes next: always there (dashed outline in the next part's colour). In the last seconds before the
/// change it fills with the colour and counts down ("Jumps in 0:10"); a screen reader announces it then.
private struct NextCard: View {
    let frame: RideSession.Frame
    let bigNumber: BigNumber
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let v = frame.view
        if let next = v.next {
            let zone = next.kind.zoneColor(scheme)
            let soon = v.notice
            let shape = RoundedRectangle(cornerRadius: 12)
            // "≈ 197 W · 62 RPM · Standing" in the watts mode
            let target = bigNumber == .watts
                ? ex("ex_stat_power_value", Int(next.powerW)) + " · " + "\(next.targetRpm) " + ex("ex_rpm")
                : next.shown.withUnit
            let line = ex("ex_next_line_unit", target, next.position.displayName)
            let announce = ex("ex_next_in", next.kind.displayName, rideClock(Int(v.remainingS)), Int(next.shown.rpm))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(ex("ex_next_label")).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                        Text(next.kind.displayName).font(.system(size: 16, weight: .bold)).foregroundStyle(zone).lineLimit(1)
                    }
                    Text(line).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if soon {
                    Text(ex("ex_next_countdown", rideClock(Int(v.remainingS)))).font(.system(size: 18, weight: .heavy)).monospacedDigit()
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(soon ? zone.opacity(soonAlpha) : .clear, in: shape)
            .overlay(shape.strokeBorder(zone, style: StrokeStyle(lineWidth: 2, dash: soon ? [] : [dashLength, dashGap])))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(soon ? announce : line)
            .onChange(of: soon) { _, now in
                if now { AccessibilityNotification.Announcement(announce).post() }
            }
        }
    }
}

/// The big number inside the beat pulse: the watts to hold with "140-160 W · ≈ 92 RPM" under it, or (cadence mode) the
/// RPM, or the bike's speed with "≈ N RPM" under it once calibrated. In a sprint block the work or rest target and GO / REST.
private struct RideRing: View {
    let frame: RideSession.Frame
    let settings: ExerciseSettings
    let zone: Color
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let v = frame.view
        let phase = v.interval?.phase
        let tint = phase == .rest ? SegmentKind.recovery.zoneColor(scheme) : zone
        let watts = settings.rideBigNumber == .watts
        let speed = !watts && v.shown.unit != .rpm
        let digits = watts ? "\(v.power.watts)" : v.shown.valueText
        let unitText = watts ? ex("ex_unit_w") : v.shown.unit.displayName
        let under: String? = watts
            ? ex("ex_ring_watts_range", Int(v.power.minW), Int(v.power.maxW), Int(v.targetRpm))
            : (speed ? ex("ex_ring_approx_rpm", Int(v.shown.rpm)) : nil)
        let description = watts
            ? ex("ex_target_watts", Int(v.power.watts), Int(v.power.minW), Int(v.power.maxW))
            : (speed ? ex("ex_target_speed", digits, unitText, Int(v.shown.rpm)) : ex("ex_target_rpm", Int(v.targetRpm)))
        let unitSize = min(max(ringUnitPerRing * size, 12), 16)
        let digitSize = speed ? speedPerRing * size : (digits.count > 2 ? rpmSizeThreeDigits : rpmSize) * size / ringReference
        BeatPulse(
            pulse: v.pulse, active: frame.playing,
            positionNow: { Double(v.pulse.songPositionMs) + Double(PlayerController.nowMs &- frame.takenAtMs) },
            offsetMs: Int(settings.pulseOffsetMs), style: settings.pulseStyle, color: tint, ringWidth: 9,
        ) {
            VStack(spacing: 0) {
                if let phase {
                    Text(phase == .work ? ex("ex_go") : ex("ex_rest"))
                        .font(.system(size: max(12, ringGoPerRing * size), weight: .black)).foregroundStyle(tint)
                }
                // the number grows and shrinks with the ring (a short phone gets a smaller ring)
                Text(digits).font(.system(size: digitSize, weight: .heavy)).monospacedDigit()
                    .foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.5)
                Text(unitText).font(.system(size: unitSize)).foregroundStyle(.secondary)
                if let under {
                    Text(under)
                        .font(.system(size: min(max(ringSmallPerRing * size, 12), 18), weight: .medium)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(size * 0.14)
        }
        .frame(width: size, height: size)
        // a soft glow of the zone colour behind the ring
        .background(RadialGradient(colors: [tint.opacity(ringGlowAlpha), .clear], center: .center, startRadius: 0, endRadius: size / 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The ten bars, then "Hard 7" with "level 6/8" under it (the level only when the bike's knob positions are known).
private struct EffortLine: View {
    let v: RideView
    let zone: Color

    var body: some View {
        let effort = Int(v.effort)
        HStack(spacing: 12) {
            EffortBars(effort: effort, color: zone, barWidth: 12, barHeight: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(effortWord(effort)) \(effort)").font(.system(size: 16, weight: .bold)).lineLimit(1)
                if let level = v.level {
                    Text(ex("ex_level_of", Int(level), Int(v.levelCount))).font(.system(size: 13)).foregroundStyle(zone).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(effortWord(effort)) \(effort)")
    }
}

/// The mountain (or, with karaoke on, the song's lyrics) with the step chip over it, the mic at the top left,
/// and under it the progress row.
private struct MountainBlock: View {
    let plan: RidePlan
    let hotPoints: [HotPoint]
    let frame: RideSession.Frame
    let haptic: Bool
    let karaoke: Bool
    /// "31 km/h · 5 %": the course speed on the mountain (nil when it is off).
    let speedText: String?
    let onToggleKaraoke: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let v = frame.view
        let zone = v.kind.zoneColor(scheme)
        VStack(spacing: 4) {
            ZStack(alignment: .top) {
                if karaoke {
                    // the mic sits on top: the lines keep clear of it
                    RideLyrics(zone: zone).padding(.top, 8)
                } else {
                    MountainProfile(
                        profile: plan.profile, marker: v.marker, segments: plan.workout.segments,
                        paused: !frame.playing, hotPoints: hotPoints,
                    )
                }
                KaraokeToggle(on: karaoke, zone: zone, size: iconControl) { onToggleKaraoke() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                StepChip(step: v.step, zone: zone, haptic: haptic).padding(.top, 8)
                if let speedText {
                    Text(speedText)
                        .font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(zone).lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 8)
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                Text(rideClock(Int(v.elapsedS))).font(.system(size: 12)).monospacedDigit()
                Capsule().fill(Color.secondary.opacity(0.25)).frame(height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule().fill(v.kind.zoneColor(scheme)).frame(width: geo.size.width * CGFloat(min(max(v.progress, 0), 1)))
                        }
                    }
                Text(rideClock(Int(v.totalS))).font(.system(size: 12)).monospacedDigit()
            }
            .frame(height: 20)
            .accessibilityHidden(true)
        }
    }
}

/// "Resistance +1 · 2 of 3": shown for 4 s after each resistance step (the cue sounds at the same moment).
private struct StepChip: View {
    let step: StepView?
    let zone: Color
    let haptic: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    /// The text outlives the step while the chip fades out.
    @State private var held: StepView?

    var body: some View {
        Group {
            if let shown = held {
                let text = ex("ex_step_chip", 1, Int(shown.index), Int(shown.count))
                HStack(spacing: 6) {
                    Image(systemName: "chevron.up.2").foregroundStyle(zone)
                    Text(text).font(.system(size: 14, weight: .bold)).foregroundStyle(zone).lineLimit(1)
                }
                .padding(.horizontal, 12).frame(height: 32)
                .background(Capsule().fill(Color(.systemBackground).opacity(0.92)))
                .background(Capsule().fill(zone.opacity(soonAlpha)))
                .overlay(Capsule().strokeBorder(zone, lineWidth: 2))
                .opacity(visible ? 1 : 0)
                .offset(y: visible || reduceMotion ? 0 : -4)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: visible)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text)
            }
        }
        .task(id: step?.index) {
            guard let step, Int(step.index) >= minStepIndex else {
                visible = false
                return
            }
            held = step
            visible = true
            if haptic { Haptics.impact(.medium) }
            try? await Task.sleep(for: .seconds(stepChipSeconds))
            visible = false
        }
        .onChange(of: step?.index) { _, new in
            if new != nil, Int(new ?? 0) >= minStepIndex, let step { AccessibilityNotification.Announcement(ex("ex_step_chip", 1, Int(step.index), Int(step.count))).post() }
        }
    }
}

// MARK: - controls

/// The small icon row: pause (the one filled thing), skip, stop (hold).
private struct IconControls: View {
    let actions: RideActions

    var body: some View {
        HStack(spacing: 4) {
            RepeatIcon(actions: actions)
            PauseIcon(actions: actions)
            SkipIcon(actions: actions)
            HoldToEnd(onAccessibleEnd: actions.onEnd, onHeld: actions.onEndHold)
        }
    }
}

/// Back: the part playing now again from its start (asks first, like skip).
private struct RepeatIcon: View {
    let actions: RideActions
    var size: CGFloat = iconControl

    var body: some View {
        Button(action: actions.onRepeat) {
            Image(systemName: "gobackward").font(.title3).frame(width: size, height: size)
        }
        .accessibilityLabel(ex("ex_repeat"))
    }
}

private struct PauseIcon: View {
    let actions: RideActions

    var body: some View {
        Button(action: actions.onPause) {
            Image(systemName: actions.paused ? "play.fill" : "pause.fill")
                .font(.title3).foregroundStyle(.black)
                .frame(width: iconControl, height: iconControl)
                .background(actions.zone, in: Circle())
        }
        .accessibilityLabel(actions.paused ? ex("ex_resume") : ex("ex_pause"))
    }
}

private struct SkipIcon: View {
    let actions: RideActions
    var size: CGFloat = iconControl

    var body: some View {
        Button(action: actions.onSkip) {
            Image(systemName: "forward.end.fill").font(.title3).frame(width: size, height: size)
        }
        .disabled(actions.lastPart)
        .accessibilityLabel(ex("ex_skip"))
    }
}

/// "Big ride buttons" (a setting): the large pause pill and the 56 pt buttons, as a column (landscape) or a row.
private struct BigControls: View {
    let actions: RideActions
    let vertical: Bool

    var body: some View {
        let pause = Button(action: actions.onPause) {
            Label(actions.paused ? ex("ex_resume") : ex("ex_pause"), systemImage: actions.paused ? "play.fill" : "pause.fill")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(.black)
                .frame(maxWidth: vertical ? bigPauseWidth : .infinity, minHeight: pauseHeight)
                .background(actions.zone, in: Capsule())
        }
        if vertical {
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                pause.frame(width: bigPauseWidth)
                RepeatIcon(actions: actions, size: bigControl)
                SkipIcon(actions: actions, size: bigControl)
                HoldToEnd(onAccessibleEnd: actions.onEnd, onHeld: actions.onEndHold, size: bigControl)
                Spacer(minLength: 0)
            }
            .padding(.trailing, 8)
        } else {
            HStack(spacing: 8) {
                HoldToEnd(onAccessibleEnd: actions.onEnd, onHeld: actions.onEndHold, size: bigControl)
                RepeatIcon(actions: actions, size: bigControl)
                pause
                SkipIcon(actions: actions, size: bigControl)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
    }
}

/// Stop button that ends the ride after `holdToEndSeconds` of holding, with a ring filling around it. A quick tap
/// says "Hold to end"; VoiceOver users get a confirmation dialog instead (`onAccessibleEnd`).
private struct HoldToEnd: View {
    let onAccessibleEnd: () -> Void
    let onHeld: () -> Void
    var size: CGFloat = iconControl
    @Environment(Notes.self) private var notes
    @State private var fill: CGFloat = 0
    @State private var hold: Task<Void, Never>?
    @State private var pressedAt: Date?

    var body: some View {
        ZStack {
            Circle().fill(Color.red.opacity(0.22))
            Circle().trim(from: 0, to: fill).stroke(Color.red, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: "stop.fill").foregroundStyle(Color.red)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if hold == nil { begin() } }
                .onEnded { _ in release() },
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ex("ex_end"))
        .accessibilityHint(ex("ex_end_hold"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onAccessibleEnd() }
    }

    private func begin() {
        pressedAt = Date()
        withAnimation(.linear(duration: holdToEndSeconds)) { fill = 1 }
        hold = Task {
            try? await Task.sleep(for: .seconds(holdToEndSeconds))
            guard !Task.isCancelled else { return }
            Haptics.notify(.warning)
            onHeld()
            reset()
        }
    }

    private func release() {
        let quick = pressedAt.map { Date().timeIntervalSince($0) < 0.3 } ?? false
        hold?.cancel()
        reset()
        if quick { notes.post(ex("ex_end_hold")) }
    }

    private func reset() {
        hold = nil
        pressedAt = nil
        withAnimation(.none) { fill = 0 }
    }
}

/// Shown over the ride while it is paused: Resume and End (hold).
private struct PausedOverlay: View {
    let actions: RideActions

    var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(ex("ex_paused")).font(.system(size: 32, weight: .heavy)).foregroundStyle(.white)
                Text(ex("ex_paused_d")).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                Button(action: actions.onPause) {
                    Label(ex("ex_resume"), systemImage: "play.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 220, height: pauseHeight)
                        .background(actions.zone, in: Capsule())
                        .foregroundStyle(.black)
                }
                HoldToEnd(onAccessibleEnd: actions.onEnd, onHeld: actions.onEndHold)
            }
            .padding(24)
        }
        .accessibilityAddTraits(.isModal)
    }
}

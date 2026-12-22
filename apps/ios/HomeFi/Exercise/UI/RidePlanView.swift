import SwiftUI

private let planMountainHeight: CGFloat = 140
private let coverSize: CGFloat = 40
private let touchSize: CGFloat = 44
private let fitOk = Color(rideHex: 0x22C55E)
private let fitOff = Color(rideHex: 0xF59E0B)
private let progressFull = 1.0

// MARK: - Building

/// Step 2: the build, with what it is doing. Cancelling goes back to the setup.
struct RideBuildingView: View {
    let progress: RideProgress?
    let aiName: String?
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer().frame(height: 48)
            Text(ex("ex_building")).font(.title2.weight(.semibold))
            BuildSteps(progress: progress, aiName: aiName)
            Button(ex("ex_cancel"), action: onCancel).buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// The bar and the words of what the build is doing (the build screen and the preview's "new songs").
private struct BuildSteps: View {
    let progress: RideProgress?
    let aiName: String?

    var body: some View {
        VStack(spacing: 8) {
            if let fraction {
                ProgressView(value: fraction)
            } else {
                ProgressView().progressViewStyle(.linear)
            }
            Text(stepText).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var fraction: Double? {
        switch progress {
        case .resolving(let done, let total), .analyzing(let done, let total): Double(done) / Double(max(total, 1))
        case .matching: progressFull
        default: nil
        }
    }

    private var stepText: String {
        switch progress {
        case nil: ex("ex_step_starting")
        case .searching(let withAi): withAi ? ex("ex_step_ai", aiName ?? "") : ex("ex_step_search")
        case .resolving(let done, let total): ex("ex_step_resolving", Int(done), Int(total))
        case .analyzing(let done, let total): ex("ex_step_analyzing", Int(done), Int(total))
        case .matching: ex("ex_step_matching")
        }
    }
}

/// "New songs" running on the preview: the plan stays, the progress shows above it, Cancel keeps the plan.
private struct RebuildCard: View {
    let building: RideSession.Building
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ex("ex_rebuilding")).font(.subheadline.weight(.semibold))
                Spacer()
                Button(ex("ex_cancel"), action: onCancel).frame(minHeight: touchSize)
            }
            BuildSteps(progress: building.progress, aiName: building.aiName)
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Failed

/// A build that failed, in plain words.
struct RideFailedView: View {
    let message: String
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer().frame(height: 32)
            Text(ex("ex_failed")).font(.title2.weight(.semibold))
            Text(message).foregroundStyle(.secondary)
            Button(ex("ex_back_to_setup"), action: onBack).buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Preview

/// Step 3: the plan: the mountain, then every part with its song and how the song's tempo fits the cadence. While
/// "new songs" runs the plan stays here with the progress above it; a failed one says so and keeps the plan.
struct RidePreviewView: View {
    let built: RideBuilt
    let saved: SavedRideSummary?
    let rebuilding: RideSession.Building?
    let rebuildError: String?
    @Environment(RideSession.self) private var ride
    @State private var renaming = false
    @State private var newName = ""

    var body: some View {
        let plan = built.plan
        let segments = plan.workout.segments
        let totalS = segments.reduce(0) { $0 + Int($1.seconds) }
        let settings = ride.settings.settings
        // each part's watts and course speed, from the rider (the cadence mode keeps the cadence range)
        let courseParts = settings.rideBigNumber == .watts ? exerciseCourseParts(workout: plan.workout, rider: settings.rider) : []
        VStack(alignment: .leading, spacing: 12) {
            Text(plan.workout.name).font(.title2.weight(.semibold))
            if let problem = plan.aiProblem { RideProblem(text: problem) }
            Text(ex("ex_plan_summary", rideClock(totalS), segments.count, plan.songs.count)).foregroundStyle(.secondary)
            MountainProfile(profile: plan.profile, segments: segments, hotPoints: exerciseHotPoints(workout: plan.workout))
                .frame(height: planMountainHeight)
            if let rebuilding { RebuildCard(building: rebuilding, onCancel: ride.cancelBuild) }
            if let rebuildError { RideProblem(text: "\(ex("ex_rebuild_failed")) \(rebuildError)") }
            if let saved { savedLine(saved) }
            // the ride's songs on the phone, to ride it with no internet
            RideOfflineButton(key: saved?.id ?? built.playlist.id, name: saved?.name ?? built.playlist.name, songs: plan.songs.map(\.songSource))
            ForEach(plan.notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                SegmentRow(
                    segment: segment, bike: settings.bike,
                    course: courseParts.first { Int($0.segmentIndex) == index }, showSpeed: settings.showCourseSpeed,
                    // the songs of this part, with their place in the plan (the swap names a song by it)
                    songs: plan.songs.enumerated().filter { Int($0.element.segmentIndex) == index }.map { (index: $0.offset, song: $0.element) },
                    swappable: ride.settings.settings.rideSwap && rebuilding == nil,
                )
            }
            Button {
                if rebuilding == nil { ride.start(built) }
            } label: {
                Label(ex("ex_start"), systemImage: "play.fill")
            }
            .buttonStyle(GradientButtonStyle())
            .padding(.top, 8)
            HStack {
                Button { ride.rebuild() } label: {
                    HStack(spacing: 8) {
                        if rebuilding != nil { ProgressView().controlSize(.small) }
                        Text(ex("ex_another_mix"))
                    }
                    .frame(minHeight: touchSize)
                }
                .disabled(rebuilding != nil)
                Spacer()
                Button(ex("ex_change")) { ride.backToSetup() }
                    .frame(minHeight: touchSize)
                    .disabled(rebuilding != nil)
            }
            Spacer().frame(height: 16)
        }
        .padding(.horizontal, 16)
        // leaving the plan (back to the setup, another screen) ends a quick listen still playing
        .onDisappear { ride.stopPreview() }
        .alert(ex("rides_rename"), isPresented: $renaming) {
            TextField(ex("rides_rename"), text: $newName)
            Button(ex("rides_save")) { ride.renameSaved(newName) }
            Button(ex("ex_cancel"), role: .cancel) {}
        }
    }

    /// "Saved automatically · Keep · Rename", or "Saved in My rides · Rename" once kept.
    private func savedLine(_ saved: SavedRideSummary) -> some View {
        HStack {
            Text(saved.auto ? ex("rides_saved_auto") : ex("rides_saved_kept"))
                .font(.footnote).foregroundStyle(.secondary)
            Spacer()
            if saved.auto {
                Button(ex("rides_keep")) { ride.keepSaved() }.frame(minHeight: touchSize)
            }
            Button(ex("rides_rename_short")) {
                newName = saved.name
                renaming = true
            }
            .frame(minHeight: touchSize)
        }
    }
}

private struct SegmentRow: View {
    let segment: RideSegment
    let bike: BikeProfile
    /// The part's watts and course speed; nil in the cadence mode.
    let course: PartCourse?
    let showSpeed: Bool
    let songs: [(index: Int, song: PlannedSong)]
    let swappable: Bool
    @Environment(RideSession.self) private var ride
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let zone = segment.kind.zoneColor(scheme)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle().fill(zone).frame(width: 10, height: 10)
                Text(segment.kind.displayName).font(.subheadline.weight(.semibold))
                Spacer()
                Text(ex("ex_segment_line_unit", rideClock(Int(segment.seconds)), shownRange, Int(segment.effort)))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(songs, id: \.index) { item in songRow(item.index, item.song) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    /// The part's target: "≈ 150 W · 30 km/h" (watts mode), or its cadence range in the bike's unit ("70-80 RPM").
    private var shownRange: String {
        if let course {
            let watts = ex("ex_stat_power_value", Int(course.powerW))
            return showSpeed ? watts + " · " + courseSpeedText(kph: course.speedKph, miles: bike.usesMiles) : watts
        }
        return cadenceRange
    }

    private var cadenceRange: String {
        exerciseShownTarget(bike: bike, minRpm: segment.minRpm, maxRpm: segment.maxRpm).rangeWithUnit
    }

    private func songRow(_ index: Int, _ song: PlannedSong) -> some View {
        HStack(spacing: 10) {
            // a song downloaded since the plan was made shows its file's cover (no internet needed)
            RideCover(url: song.entry.coverUrl, localPath: library.localCopy(song.entry)?.path, size: coverSize)
            // the song gets the row's width: title (two lines), artist, then the beat pill under them
            VStack(alignment: .leading, spacing: 2) {
                Text(song.entry.title).font(.body.weight(.semibold)).lineLimit(2)
                Text(song.entry.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                BpmFit(song: song).padding(.top, 4)
            }
            Spacer(minLength: 0)
            previewButton(index, song)
            if swappable { swapButton(index, song) }
        }
    }

    /// Listen to a bit of the song: a spinner while it loads (Tidal fetches it first), then a stop button.
    private func previewButton(_ index: Int, _ song: PlannedSong) -> some View {
        let listening = ride.previewing.flatMap { $0.song == index ? $0 : nil }
        return Button {
            if listening != nil { ride.stopPreview() } else { ride.previewSong(index) }
        } label: {
            Group {
                if listening?.loading == true {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: listening != nil ? "stop.fill" : "play.fill").foregroundStyle(listening != nil ? Color.accentColor : .primary)
                }
            }
            .frame(width: touchSize, height: touchSize)
        }
        .accessibilityLabel(
            listening?.loading == true ? ex("ex_preview_loading", song.entry.title)
                : (listening != nil ? ex("ex_preview_stop_cd") : ex("ex_preview_cd", song.entry.title)),
        )
    }

    /// One swap at a time: the song being replaced shows a spinner, the others wait.
    private func swapButton(_ index: Int, _ song: PlannedSong) -> some View {
        Group {
            if ride.swapping == index {
                ProgressView().controlSize(.small).frame(width: touchSize, height: touchSize)
            } else {
                Button {
                    ride.swapSong(segmentIndex: index, current: false)
                } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(width: touchSize, height: touchSize)
                }
                .disabled(ride.swapping != nil)
                .accessibilityLabel(ex("ex_swap_plan_cd"))
            }
        }
    }
}

/// "128 BPM · 1:1 → 128", warning-coloured when the song is outside the cadence range.
private struct BpmFit: View {
    let song: PlannedSong

    var body: some View {
        let text: String
        if let bpm = song.bpm, let fit = song.fit {
            text = ex("ex_bpm_fit", Int(bpm), fit.ratio.displayName, Int(fit.rpm.rounded()))
        } else {
            text = ex("ex_bpm_metronome")
        }
        let off = song.fit.map { $0.errorRpm > 0 } ?? false
        // green when the song's beat fits the cadence, amber when it is off or only the metronome is left
        return TintedPill(text: text, color: (off || song.fit == nil) ? fitOff : fitOk)
    }
}

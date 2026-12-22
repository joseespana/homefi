import SwiftUI

// Settings → Train: every option of Exercise mode (the core's JSON, same rows as the desktop's page and Android's
// `ExerciseSettings.kt`). The core clamps again when `ExerciseSettingsStore` saves. The TV rows come with the ride
// on TV from the phone, which is not on iPhone yet.

// Ranges mirror the core's `exercise::settings` constants.
private let minMinutes = 10, maxMinutes = 90, minutesStep = 5
private let minHistory = 5, maxHistory = 200, historyStep = 5
private let minToleranceRpm = 2, maxToleranceRpm = 12
private let maxAnalysisBudget = 50, analysisStep = 5
private let maxCountdownS = 10
private let minNoticeS = 5, maxNoticeS = 30
private let percent = 100, volumeStepPct = 5
private let maxOffsetMs = 500, offsetStepMs = 50
private let maxCrossfadeS = 8
private let maxLevels = 32
private let climbStepChoices = [0, 2, 3, 4]
private let consoleChoices: [ConsoleUnit] = [.rpm, .kph, .mph, .none]

/// Settings → Train summary: "30 min · First ride".
func exerciseSettingsSummary(_ s: ExerciseSettings) -> String {
    ex("ex_set_summary", Int(s.rideMinutes), s.defaultPreset.displayName)
}

struct ExerciseSettingsView: View {
    @Environment(RideSession.self) private var ride
    @State private var calibrating = false

    var body: some View {
        let store = ride.settings
        let s = store.settings
        Form {
            Section(ex("ex_set_group_ride")) {
                ToggleRow(title: ex("ex_set_entry"), hint: ex("ex_set_entry_hint"), value: s.showEntry) { v in store.update { $0.showEntry = v } }
                SegmentedRow(title: ex("ex_set_style"), options: [PresetId.firstRide, .easy, .classic, .intervals], selection: s.defaultPreset, label: \.displayName) { v in
                    store.update { $0.defaultPreset = v }
                }
                CountRow(
                    title: ex("ex_set_minutes"), value: Int(s.rideMinutes), range: minMinutes...maxMinutes, step: minutesStep,
                    readout: { ex("ex_minutes_value", $0) },
                ) { v in store.update { $0.rideMinutes = UInt16(clamping: v) } }
                CountRow(
                    title: ex("rides_set_history"), hint: ex("rides_set_history_hint"), value: Int(s.rideHistoryMax),
                    range: minHistory...maxHistory, step: historyStep, readout: { ex("rides_set_history_value", $0) },
                ) { v in store.update { $0.rideHistoryMax = UInt16(clamping: v) } }
                ToggleRow(title: ex("rides_set_auto_download"), hint: ex("rides_set_auto_download_hint"), value: s.autoDownloadRides) { v in
                    store.update { $0.autoDownloadRides = v }
                }
                SegmentedRow(
                    title: ex("ex_set_climb_steps"), hint: ex("ex_set_climb_steps_hint"), options: climbStepChoices, selection: Int(s.climbSteps),
                    label: { $0 == 0 ? ex("ex_set_steps_off") : "\($0)" },
                ) { v in store.update { $0.climbSteps = UInt8(clamping: v) } }
                ToggleRow(title: ex("ex_set_swap"), hint: ex("ex_set_swap_hint"), value: s.rideSwap) { v in store.update { $0.rideSwap = v } }
                ToggleRow(title: ex("ex_set_swap_ai"), hint: ex("ex_set_swap_ai_hint"), value: s.swapUsesAi, enabled: s.rideSwap) { v in
                    store.update { $0.swapUsesAi = v }
                }
            }

            Section(ex("ex_set_group_rider")) {
                RiderRows(rider: s.rider, miles: s.bike.usesMiles) { next in store.update { $0.rider = next } }
            }

            bikeSection(store, s)

            Section(ex("ex_music")) {
                SegmentedRow(title: ex("ex_set_sources"), options: [SourcesMode.libraryFirst, .tidalFirst, .libraryOnly], selection: s.sources, label: { $0.displayName }) { v in
                    store.update { $0.sources = v }
                }
                CountRow(
                    title: ex("ex_set_tolerance"), hint: ex("ex_set_tolerance_hint"), value: Int(s.cadenceToleranceRpm),
                    range: minToleranceRpm...maxToleranceRpm, step: 1, readout: { ex("ex_set_rpm_value", $0) },
                ) { v in store.update { $0.cadenceToleranceRpm = UInt8(clamping: v) } }
                ToggleRow(title: ex("ex_set_half_time"), hint: ex("ex_set_half_time_hint"), value: s.allowHalfTime) { v in store.update { $0.allowHalfTime = v } }
                ToggleRow(title: ex("ex_set_double_time"), hint: ex("ex_set_double_time_hint"), value: s.allowDoubleTime) { v in store.update { $0.allowDoubleTime = v } }
                ToggleRow(title: ex("ex_set_explicit"), value: s.allowExplicit) { v in store.update { $0.allowExplicit = v } }
                CountRow(
                    title: ex("ex_set_budget"), hint: ex("ex_set_budget_hint"), value: Int(s.analysisBudget),
                    range: 0...maxAnalysisBudget, step: analysisStep, readout: { ex("ex_set_songs_value", $0) },
                ) { v in store.update { $0.analysisBudget = UInt8(clamping: v) } }
            }

            Section(ex("ex_set_group_cues")) {
                ToggleRow(title: ex("ex_set_cues"), hint: ex("ex_set_cues_hint"), value: s.audibleCues) { v in store.update { $0.audibleCues = v } }
                CountRow(
                    title: ex("ex_set_cue_volume"), value: Int((s.cueVolume * Float(percent)).rounded()), range: 0...percent, step: volumeStepPct,
                    readout: { "\($0)%" },
                ) { v in store.update { $0.cueVolume = Float(v) / Float(percent) } }
                CountRow(
                    title: ex("ex_set_countdown"), value: Int(s.countdownSeconds), range: 0...maxCountdownS, step: 1,
                    readout: { ex("ex_set_seconds_value", $0) },
                ) { v in store.update { $0.countdownSeconds = UInt8(clamping: v) } }
                CountRow(
                    title: ex("ex_set_notice"), value: Int(s.segmentNoticeSeconds), range: minNoticeS...maxNoticeS, step: 1,
                    readout: { ex("ex_set_seconds_value", $0) },
                ) { v in store.update { $0.segmentNoticeSeconds = UInt8(clamping: v) } }
                ToggleRow(title: ex("ex_set_click"), hint: ex("ex_set_click_hint"), value: s.metronomeClick) { v in store.update { $0.metronomeClick = v } }
                SegmentedRow(title: ex("ex_set_pulse"), options: [PulseStyle.ring, .bar, .flash], selection: s.pulseStyle, label: { $0.displayName }) { v in
                    store.update { $0.pulseStyle = v }
                }
                CountRow(
                    title: ex("ex_set_offset"), hint: ex("ex_set_offset_hint"), value: Int(s.pulseOffsetMs),
                    range: -maxOffsetMs...maxOffsetMs, step: offsetStepMs, readout: { ex("ex_set_ms_value", $0) },
                ) { v in store.update { $0.pulseOffsetMs = Int16(clamping: v) } }
                CountRow(
                    title: ex("ex_set_crossfade"), hint: ex("ex_set_crossfade_hint"), value: Int(s.crossfadeSeconds.rounded()),
                    range: 0...maxCrossfadeS, step: 1,
                    readout: { $0 == 0 ? ex("ex_set_crossfade_off") : ex("ex_set_seconds_value", $0) },
                ) { v in store.update { $0.crossfadeSeconds = Float(v) } }
            }

            Section(ex("ex_set_group_screen")) {
                ToggleRow(title: ex("ex_set_always_dark"), value: s.rideAlwaysDark) { v in store.update { $0.rideAlwaysDark = v } }
                ToggleRow(title: ex("ex_set_haptics"), value: s.hapticCues) { v in store.update { $0.hapticCues = v } }
                ToggleRow(title: ex("ex_set_keep_on"), value: s.keepScreenOn) { v in store.update { $0.keepScreenOn = v } }
                SegmentedRow(
                    title: ex("ex_set_course_look"), hint: ex("ex_set_course_look_hint"), options: [CourseLook.ribbon, .alpine, .stage],
                    selection: s.courseLook, label: { $0.displayName },
                ) { v in store.update { $0.courseLook = v } }
                ToggleRow(title: ex("ex_set_course_summits"), value: s.courseSummits) { v in store.update { $0.courseSummits = v } }
                SegmentedRow(
                    title: ex("ex_set_rider"), options: [CourseRider.homefito, .bike, .dot], selection: s.courseRider, label: { $0.displayName },
                ) { v in store.update { $0.courseRider = v } }
                SegmentedRow(
                    title: ex("ex_set_big_number"), hint: ex("ex_set_big_number_hint"), options: [BigNumber.watts, .cadence],
                    selection: s.rideBigNumber, label: { $0.displayName },
                ) { v in store.update { $0.rideBigNumber = v } }
                ToggleRow(title: ex("ex_set_course_speed"), hint: ex("ex_set_course_speed_hint"), value: s.showCourseSpeed) { v in
                    store.update { $0.showCourseSpeed = v }
                }
                ToggleRow(title: ex("ex_set_big_controls"), hint: ex("ex_set_big_controls_hint"), value: s.rideBigControls) { v in store.update { $0.rideBigControls = v } }
                ToggleRow(title: ex("ex_set_karaoke"), hint: ex("ex_set_karaoke_hint"), value: s.rideKaraoke) { v in store.update { $0.rideKaraoke = v } }
                ToggleRow(title: ex("ex_set_callouts"), hint: ex("ex_set_callouts_hint"), value: s.rideCallouts) { v in store.update { $0.rideCallouts = v } }
            }

            Section(ex("ex_set_group_health")) {
                ActionRow(title: ex("ex_set_health"), hint: ex("ex_set_health_hint"), button: ex("ex_set_health_again"), enabled: s.healthNoticeSeen) {
                    store.update { $0.healthNoticeSeen = false }
                }
                ActionRow(title: ex("ex_set_reset"), button: ex("ex_set_reset_do"), role: .destructive) { store.set(exerciseDefaultSettings()) }
            }
        }
        .navigationTitle(ex("ex_title"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $calibrating) {
            BikeCalibrationSheet(bike: s.bike) { bike in store.update { $0.bike = bike } }
        }
    }

    /// "My bike": what the console shows, how many knob positions it has and the speed calibration.
    @ViewBuilder
    private func bikeSection(_ store: ExerciseSettingsStore, _ s: ExerciseSettings) -> some View {
        let bike = s.bike
        let speedConsole = bike.console.isSpeed
        Section(ex("ex_set_group_bike")) {
            SegmentedRow(title: ex("ex_set_console"), hint: ex("ex_set_console_hint"), options: consoleChoices, selection: bike.console, label: { $0.displayName }) { v in
                store.update { $0.bike.console = v }
                // km/h or mph means nothing until HomeFi knows this bike's speed per RPM: calibrate right away
                if v.isSpeed && bike.kphPerRpm <= 0 { calibrating = true }
            }
            CountRow(
                title: ex("ex_set_levels"), hint: ex("ex_set_levels_hint"), value: Int(bike.resistanceLevels), range: 0...maxLevels, step: 1,
                readout: { $0 == 0 ? ex("ex_set_levels_unknown") : "\($0)" },
            ) { v in store.update { $0.bike.resistanceLevels = UInt8(clamping: v) } }
            ActionRow(
                title: ex("ex_set_calibrate"),
                hint: !speedConsole ? ex("ex_cal_needs_console")
                    : (bike.kphPerRpm > 0 ? ex("ex_set_calibrate_done", String(format: "%.2f", bike.kphPerRpm)) : ex("ex_set_calibrate_none")),
                button: ex("ex_set_calibrate_do"), enabled: speedConsole,
            ) { calibrating = true }
        }
    }
}

// MARK: - rows

private struct ToggleRow: View {
    let title: String
    var hint: String?
    let value: Bool
    var enabled = true
    let set: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { value }, set: set)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let hint { Text(hint).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .disabled(!enabled)
        .frame(minHeight: 44)
    }
}

struct SegmentedRow<Option: Hashable>: View {
    let title: String
    var hint: String?
    let options: [Option]
    let selection: Option
    let label: (Option) -> String
    let set: (Option) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            Picker(title, selection: Binding(get: { selection }, set: set)) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if let hint { Text(hint).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 4)
    }
}

struct CountRow: View {
    let title: String
    var hint: String?
    let value: Int
    let range: ClosedRange<Int>
    let step: Int
    let readout: (Int) -> String
    let set: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(readout(value)).foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(
                value: Binding(get: { Double(min(max(value, range.lowerBound), range.upperBound)) }, set: { set(Int($0.rounded())) }),
                in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step),
            )
            .accessibilityLabel(title)
            .accessibilityValue(readout(value))
            if let hint { Text(hint).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 2)
    }
}

private struct ActionRow: View {
    let title: String
    var hint: String?
    let button: String
    var enabled = true
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let hint { Text(hint).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer()
            Button(button, role: role, action: action).disabled(!enabled).buttonStyle(.borderless)
        }
        .frame(minHeight: 44)
    }
}

// MARK: - labels

extension SourcesMode {
    var displayName: String {
        switch self {
        case .libraryFirst: ex("ex_sources_library_first")
        case .tidalFirst: ex("ex_sources_tidal_first")
        case .libraryOnly: ex("ex_sources_library_only")
        }
    }
}

extension PulseStyle {
    var displayName: String {
        switch self {
        case .ring: ex("ex_pulse_ring")
        case .bar: ex("ex_pulse_bar")
        case .flash: ex("ex_pulse_flash")
        }
    }
}

extension BigNumber {
    var displayName: String {
        switch self {
        case .watts: ex("ex_big_watts")
        case .cadence: ex("ex_big_cadence")
        }
    }
}

extension CourseLook {
    var displayName: String {
        switch self {
        case .ribbon: ex("ex_look_ribbon")
        case .alpine: ex("ex_look_alpine")
        case .stage: ex("ex_look_stage")
        }
    }
}

extension CourseRider {
    var displayName: String {
        switch self {
        case .homefito: ex("ex_rider_homefito")
        case .bike: ex("ex_rider_bike")
        case .dot: ex("ex_rider_dot")
        }
    }
}

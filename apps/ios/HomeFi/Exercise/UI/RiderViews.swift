import SwiftUI

// The rider ("¿Qué ciclista eres?"): level, weight and FTP. The watts to hold and the course speed come from the core's
// `RiderProfile`; the weight is stored in kg and shown in pounds when the console shows mph.

private let minWeightKg: Float = 30
private let maxWeightKg: Float = 200
private let minFtpW = 50
private let maxFtpW = 600
private let ftpStepW = 5
private let kphToMph: Float = 0.621371

extension RiderLevel {
    var displayName: String {
        switch self {
        case .beginner: ex("ex_level_beginner")
        case .medium: ex("ex_level_medium")
        case .advanced: ex("ex_level_advanced")
        }
    }

    /// One line that helps the first-time ask: who each level is.
    var askText: String {
        switch self {
        case .beginner: ex("ex_ask_level_beginner")
        case .medium: ex("ex_ask_level_medium")
        case .advanced: ex("ex_ask_level_advanced")
        }
    }
}

extension BikeProfile {
    /// Weight and course speed follow the console: pounds and mph when it shows mph.
    var usesMiles: Bool { console == .mph }
}

/// "75 kg", or "165 lb" on a console that shows mph.
func riderWeightText(_ kg: Float, miles: Bool) -> String {
    miles ? ex("ex_weight_lb", Int(exerciseKgToLb(kg: kg))) : ex("ex_weight_kg", Int(kg.rounded()))
}

/// "31 km/h" (or "19 mph") for a speed the core gives in km/h.
func courseSpeedText(kph: Float, miles: Bool) -> String {
    miles ? ex("ex_speed_mph", String(format: "%.0f", kph * kphToMph)) : ex("ex_speed_kph", String(format: "%.0f", kph))
}

/// "31 km/h · 5 %": the course speed and grade at the marker, or nil when the setting is off.
func courseSpeedLine(_ course: CourseView, _ settings: ExerciseSettings) -> String? {
    guard settings.showCourseSpeed else { return nil }
    return ex("ex_course_speed_grade", courseSpeedText(kph: course.speedKph, miles: settings.bike.usesMiles), String(format: "%.0f", course.gradePct))
}

/// "Medium · 75 kg · FTP ≈ 188 W": the chip on the setup.
func riderChipText(_ rider: RiderProfile, miles: Bool) -> String {
    ex("ex_rider_chip", rider.level.displayName, riderWeightText(rider.weightKg, miles: miles), Int(exerciseRiderFtp(rider: rider)))
}

/// The rider's rows: level, weight and (in Settings) the FTP. The edits go through `change`, which clamps in the core.
struct RiderRows: View {
    let rider: RiderProfile
    let miles: Bool
    var showsFtp = true
    var levelHints = false
    let change: (RiderProfile) -> Void

    var body: some View {
        SegmentedRow(title: ex("ex_set_level"), options: exerciseRiderLevels(), selection: rider.level, label: { $0.displayName }) { v in
            var next = rider
            next.level = v
            change(next)
        }
        if levelHints {
            Text(rider.level.askText).font(.footnote).foregroundStyle(.secondary)
        }
        weightRow
        if showsFtp { ftpRow }
    }

    private var weightRow: some View {
        let range = miles
            ? Int(exerciseKgToLb(kg: minWeightKg))...Int(exerciseKgToLb(kg: maxWeightKg))
            : Int(minWeightKg)...Int(maxWeightKg)
        let value = miles ? Int(exerciseKgToLb(kg: rider.weightKg)) : Int(rider.weightKg.rounded())
        return CountRow(
            title: ex("ex_set_weight"), value: value, range: range, step: 1,
            readout: { miles ? ex("ex_weight_lb", $0) : ex("ex_weight_kg", $0) },
        ) { v in
            var next = rider
            next.weightKg = miles ? exerciseLbToKg(lb: Float(v)) : Float(v)
            change(next)
        }
    }

    private var ftpRow: some View {
        CountRow(
            title: ex("ex_set_ftp"), hint: ex("ex_set_ftp_hint"), value: Int(rider.ftpW), range: 0...maxFtpW, step: ftpStepW,
            readout: { $0 == 0 ? ex("ex_ftp_estimated", Int(exerciseRiderFtp(rider: rider))) : ex("ex_watts_value", $0) },
        ) { v in
            // 0 is "estimated"; the core takes 50 W at least, so one step up from 0 lands on 50 and one down from 50 on 0
            let ftp = v > 0 && v < minFtpW ? (v > Int(rider.ftpW) ? minFtpW : 0) : v
            var next = rider
            next.ftpW = UInt16(clamping: ftp)
            change(next)
        }
    }
}

/// "¿Qué ciclista eres?": asked once when Train opens, and again from the chip on the setup.
struct RiderSheet: View {
    @Environment(RideSession.self) private var ride
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let store = ride.settings
        let rider = store.settings.rider
        NavigationStack {
            Form {
                Section { Text(ex("ex_ask_sub")).foregroundStyle(.secondary) }
                Section {
                    RiderRows(rider: rider, miles: store.settings.bike.usesMiles, showsFtp: false, levelHints: true) { next in
                        store.update { $0.rider = next }
                    }
                }
            }
            .navigationTitle(ex("ex_ask_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ex("ex_ask_save")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        // however it closes (Save or a swipe down), the rider has been asked
        .onDisappear { store.update { $0.riderAsked = true } }
    }
}

/// The chip on the setup: the rider at a glance; a tap opens the sheet.
struct RiderChipButton: View {
    let rider: RiderProfile
    let miles: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: "figure.outdoor.cycle")
                Text(riderChipText(rider, miles: miles)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color.secondary.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(ex("ex_rider_chip_hint"))
    }
}

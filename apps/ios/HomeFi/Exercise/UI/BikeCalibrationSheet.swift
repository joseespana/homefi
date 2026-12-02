import SwiftUI

/// "Calibrate speed": clicks at the calibration cadence for `exerciseCalibration()`'s seconds; the rider pedals to
/// them and types the speed the console shows. The core turns that into km/h per RPM (`exerciseCalibrate`); one point
/// is enough, a spinning bike's speed sensor sits on the flywheel. `onSave` gets the bike with the new factor
/// (0 = cleared).
struct BikeCalibrationSheet: View {
    let bike: BikeProfile
    let onSave: (BikeProfile) -> Void
    @Environment(RideSession.self) private var ride
    @Environment(\.dismiss) private var dismiss
    @State private var spec = exerciseCalibration()
    @State private var startedAt: Date?
    @State private var typed = ""
    @State private var invalid = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(ex("ex_cal_body", Int(spec.seconds), Int(spec.rpm))).foregroundStyle(.secondary)
                    if ride.calibrating, let startedAt {
                        Button {
                            stop()
                        } label: {
                            TimelineView(.periodic(from: startedAt, by: 1)) { timeline in
                                let left = max(0, Int(spec.seconds) - Int(timeline.date.timeIntervalSince(startedAt)))
                                Text("\(ex("ex_cal_stop")) · \(ex("ex_cal_left", left))").frame(maxWidth: .infinity, minHeight: 44)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            startedAt = Date()
                            ride.playClickTrain(seconds: Int(spec.seconds), rpm: Int(spec.rpm))
                        } label: {
                            Text(ex("ex_cal_start")).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                    TextField(ex("ex_cal_speed", bike.console.displayName), text: $typed)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .padding(12)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        .onChange(of: typed) { _, _ in invalid = false }
                    if invalid { Text(ex("ex_cal_invalid")).font(.footnote).foregroundStyle(.red) }
                    HStack {
                        Button(ex("ex_cal_clear")) {
                            var cleared = bike
                            cleared.kphPerRpm = 0
                            onSave(cleared)
                            close()
                        }
                        .disabled(bike.kphPerRpm <= 0)
                        Spacer()
                        Button(ex("ex_cal_save"), action: save)
                            .buttonStyle(.borderedProminent)
                            .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .frame(minHeight: 44)
                }
                .padding(24)
            }
            .navigationTitle(ex("ex_set_calibrate"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ex("ex_cancel")) { close() } }
            }
        }
        .presentationDetents([.medium, .large])
        .onDisappear { ride.stopClickTrain() }
    }

    private func save() {
        let speed = Float(typed.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        guard let speed, let factor = exerciseCalibrate(console: bike.console, rpm: spec.rpm, speed: speed) else {
            invalid = true
            return
        }
        var calibrated = bike
        calibrated.kphPerRpm = factor
        onSave(calibrated)
        close()
    }

    private func stop() {
        ride.stopClickTrain()
        startedAt = nil
    }

    private func close() {
        ride.stopClickTrain()
        dismiss()
    }
}

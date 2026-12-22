import SwiftUI

private let summaryMountainHeight: CGFloat = 140

extension RideRecap {
    /// "≈ 12.4 km" (or miles on a bike that shows mph): about how far the ride went.
    var distanceText: String {
        ex(miles ? "ex_stat_distance_mi" : "ex_stat_distance_km", String(format: "%.1f", distance))
    }

    /// The line under the summary's title: the whole ride, or how much of it was ridden.
    var lead: String {
        completed
            ? ex("ex_done_lead")
            : ex("ex_ended_lead", Int(partsDone), Int(partsTotal), rideClock(Int(totalS) - Int(elapsedS)))
    }
}

/// The ride's summary, ridden to its end or ended early: the mountain, what was done and about how far.
struct RideSummaryView: View {
    let plan: RidePlan
    let recap: RideRecap
    let marker: ProfilePoint?
    @Environment(RideSession.self) private var ride

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(recap.completed ? ex("ex_done") : ex("ex_ended")).font(.title2.weight(.bold))
                    Text(recap.lead).font(.body).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                MountainProfile(profile: plan.profile, marker: marker, segments: plan.workout.segments)
                    .frame(height: summaryMountainHeight)
                // 2 x 2 (and a third row): the numbers of the ride
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow {
                        Stat(label: ex("ex_stat_time"), value: rideClock(Int(recap.elapsedS)))
                        Stat(label: ex("ex_stat_distance"), value: recap.distanceText)
                    }
                    GridRow {
                        Stat(label: ex("ex_stat_power"), value: recap.averageW > 0 ? ex("ex_stat_power_value", Int(recap.averageW)) : "-")
                        Stat(label: ex("ex_stat_cadence"), value: ex("ex_stat_cadence_value", Int(recap.averageRpm)))
                    }
                    GridRow {
                        Stat(label: ex("ex_stat_parts"), value: ex("ex_stat_parts_value", Int(recap.partsDone), Int(recap.partsTotal)))
                        Stat(label: ex("ex_stat_climbs"), value: "\(recap.climbsDone)")
                    }
                    GridRow {
                        Stat(label: ex("ex_stat_sprints"), value: "\(recap.sprintsDone)")
                        Color.clear
                    }
                }
                Text(ex("ex_recap_note") + " " + ex("ex_guide"))
                    .font(.footnote).foregroundStyle(.secondary)
                Button { ride.again() } label: { Text(ex("ex_again")).frame(maxWidth: .infinity, minHeight: 48) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button { ride.leave() } label: { Text(ex("ex_finish")).frame(maxWidth: .infinity, minHeight: 40) }
                    .buttonStyle(.bordered).controlSize(.large)
            }
            .padding(16)
        }
    }
}

private struct Stat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

private let barTintAlpha = 0.16

/// The ride while its screen is hidden: one bar over the mini player on every tab, like the song that plays. The part
/// and its colour, the time left in it and the target; a tap opens the ride again, the button pauses or resumes it.
/// It draws nothing when there is no ride going on.
struct RideBar: View {
    @Environment(RideSession.self) private var ride
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let current = ride.frame, ride.ui.isRiding {
            let v = current.view
            let zone = v.kind.zoneColor(scheme)
            let open = ex("ex_open_ride")
            HStack(spacing: 12) {
                Button { ride.open() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "bicycle")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(.black)
                            .frame(width: 36, height: 36).background(zone, in: Circle())
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(v.kind.displayName) · \(rideClock(Int(v.remainingS)))")
                                .font(.subheadline.weight(.bold)).lineLimit(1)
                            Text("\(v.shown.withUnit) · \(open)")
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(v.kind.displayName), \(rideClock(Int(v.remainingS)))")
                .accessibilityHint(open)
                Button { ride.togglePause() } label: {
                    Image(systemName: current.playing ? "pause.fill" : "play.fill")
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44).background(zone, in: Circle())
                }
                .accessibilityLabel(current.playing ? ex("ex_pause") : ex("ex_resume"))
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(minHeight: 56)
            .background(zone.opacity(barTintAlpha))
            .background(.bar)
        }
    }
}

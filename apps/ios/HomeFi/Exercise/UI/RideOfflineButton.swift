import SwiftUI

private let minTarget: CGFloat = 44
private let iconSize: CGFloat = 18

/// "Download for offline" of one ride (`key`: its saved id, else its playlist id): queues the Tidal songs that are not
/// on the phone under the ride's `name`, shows "Downloading 3 of 12" with a spinner while they come (it can't be
/// pressed twice), and "Ready offline" once every song plays from a file. Nothing shows for a ride with no song to play.
struct RideOfflineButton: View {
    let key: String
    let name: String
    let songs: [RideSongSource]
    @Environment(RideSession.self) private var ride

    var body: some View {
        let downloads = ride.rideDownloads
        if downloads.available {
            switch downloads.state(key: key, songs: songs) {
            case .empty:
                EmptyView()
            case .ready:
                Label(ex("rides_offline_ready"), systemImage: "checkmark.icloud")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(minHeight: minTarget)
                    .accessibilityLabel(ex("rides_offline_ready_desc"))
            case .missing(let count):
                Button {
                    Haptics.tap()
                    downloads.download(key: key, name: name, songs: songs)
                } label: {
                    Label(ex("rides_offline_get"), systemImage: "arrow.down.circle")
                        .frame(minHeight: minTarget)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(exPlural("rides_offline_missing", count))
            case .downloading(let done, let of, let started):
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(started ? ex("rides_offline_progress", min(done + 1, of), of) : ex("rides_offline_waiting"))
                        .font(.subheadline)
                }
                .frame(minHeight: minTarget)
                .padding(.horizontal, 12)
                .background(Color.secondary.opacity(0.14), in: Capsule())
            }
        }
    }
}

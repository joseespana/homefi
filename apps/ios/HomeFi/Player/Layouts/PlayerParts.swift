import SwiftUI

// Pieces every layout shares: the cover, the song's info, the transport and the track-change slide.

/// The cover of a song filling its frame: the embedded art of a file, Tidal's picture for a stream,
/// a note on grey while there is none.
struct CoverFill: View {
    let item: PlayItem?
    @State private var local: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            switch item?.source {
            case .file(let path):
                if let local { Image(uiImage: local).resizable().scaledToFill() } else { note }
                Color.clear.task(id: path) {
                    local = nil
                    local = await Task.detached { Covers.local(path) }.value
                }
            case .tidal:
                AsyncImage(url: item?.coverURL) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { note }
                }
            case nil:
                note
            }
        }
        .accessibilityHidden(true)
    }

    private var note: some View {
        Image(systemName: "music.note").font(.system(size: 48)).foregroundStyle(.secondary)
    }
}

/// A square cover with rounded corners, as big as the space it is given (or `size`).
struct SquareCover: View {
    let item: PlayItem?
    var radius: CGFloat = 16
    var size: CGFloat?

    var body: some View {
        CoverFill(item: item)
            .aspectRatio(1, contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// The cover blurred behind the player; `strong` (Immersive) lets the album show through and fades
/// it into the background towards the controls.
struct PlayerBackdrop: View {
    let item: PlayItem?
    let strong: Bool

    var body: some View {
        ZStack {
            Color(.systemBackground)
            if item != nil {
                GeometryReader { geo in
                    CoverFill(item: item)
                        .frame(width: geo.size.width, height: strong ? geo.size.height : geo.size.height)
                        .blur(radius: strong ? 0 : 60)
                        .opacity(strong ? 1 : 0.55)
                        .clipped()
                }
                .accessibilityHidden(true)
                if strong {
                    LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: Color(.systemBackground).opacity(0.85), location: 0.7),
                                           .init(color: Color(.systemBackground), location: 1)], startPoint: .top, endPoint: .bottom)
                } else {
                    Color(.systemBackground).opacity(0.35)
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - track change

private struct TrackForwardKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// True when the queue moved forward (next, or wrapping to the first): the new song slides in from the right.
    var trackForward: Bool {
        get { self[TrackForwardKey.self] }
        set { self[TrackForwardKey.self] = newValue }
    }
}

/// `content` for the song, replaced with a slide in the direction the queue moved (a fade with Reduce Motion).
struct TrackChange<Content: View>: View {
    let item: PlayItem?
    var alignment: Alignment = .center
    @ViewBuilder var content: (PlayItem?) -> Content
    @Environment(\.trackForward) private var forward
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: alignment) {
            content(item)
                .id(item?.id)
                .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35), value: item?.id)
        .clipped()
    }
}

// MARK: - info

/// Title, artist · album, then where it plays from and its quality on one line.
struct PlayerInfo: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.playerCompact) private var compact
    var centered = true
    var large = false

    var body: some View {
        let item = player.current
        VStack(alignment: centered ? .center : .leading, spacing: compact ? PlayerSpace.xs : PlayerSpace.s) {
            TrackChange(item: item, alignment: centered ? .top : .topLeading) { shown in
                VStack(alignment: centered ? .center : .leading, spacing: 2) {
                    Text(shown?.title ?? "")
                        .font(.system(size: large && !compact ? 26 : (compact && !large ? 18 : 22), weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text([shown?.artist ?? "", shown?.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            }
            .frame(height: compact ? 44 : 52)
            HStack(spacing: PlayerSpace.s) {
                if let item { SourceChip(item: item) }
                if let q = item?.quality, !q.isEmpty { QualityPill(text: q) }
                // a Tidal song can be downloaded from here, as on Android's info line
                if let item, let id = item.tidalId {
                    DownloadButton(name: item.title, link: "track/\(id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

struct SourceChip: View {
    let item: PlayItem

    var body: some View {
        let local = item.tidalId == nil
        Label {
            Text(local ? "On this device" : "Streaming from Tidal", tableName: "Player").lineLimit(1)
        } icon: {
            Image(systemName: local ? "iphone" : "cloud").foregroundStyle(local ? Color.green : Color.homefiAccent)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(.quaternary, in: Capsule())
    }
}

struct QualityPill: View {
    let text: String

    var body: some View {
        Text(text).font(.caption.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.green.opacity(0.15), in: Capsule()).foregroundStyle(.green)
    }
}

// MARK: - transport

/// Shuffle, previous, play, next, repeat, one even gap between all of them. Shuffle and repeat show
/// when the player has them (`ShuffleRepeatControlling`).
struct PlayerTransport: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.playerCompact) private var compact

    var body: some View {
        let play: CGFloat = compact ? 64 : 76
        let skip: CGFloat = compact ? 52 : 56
        let extras = player as ShuffleRepeatControlling?
        HStack(spacing: compact ? PlayerSpace.s : PlayerSpace.xs) {
            if let extras {
                TransportButton(symbol: "shuffle", label: "Shuffle", size: 48, glyph: 20, active: extras.isShuffled, action: extras.toggleShuffle)
            }
            TransportButton(symbol: "backward.fill", label: "Previous", size: skip, glyph: compact ? 26 : 30) { player.previous() }
            Button {
                Haptics.tap()
                player.toggle()
            } label: {
                ZStack {
                    Circle().fill(Color.homefiAccent)
                    if player.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: compact ? 30 : 36)).foregroundStyle(.white)
                    }
                }
                .frame(width: play, height: play)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? Text("Pause", tableName: "Player") : Text("Play", tableName: "Player"))
            TransportButton(symbol: "forward.fill", label: "Next", size: skip, glyph: compact ? 26 : 30) { player.next() }
            if let extras {
                TransportButton(symbol: extras.repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", size: 48, glyph: 20,
                                active: extras.repeatMode != .off, action: extras.cycleRepeat)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TransportButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let size: CGFloat
    let glyph: CGFloat
    var active = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: glyph))
                .foregroundStyle(active ? Color.homefiAccent : Color.primary)
                .frame(width: size, height: size).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label, tableName: "Player"))
    }
}

/// Spacing under the controls: tighter on a short screen.
struct LayoutBottom: View {
    @Environment(\.playerCompact) private var compact
    var body: some View { Spacer().frame(height: compact ? PlayerSpace.s : PlayerSpace.l) }
}

import SwiftUI

// Pieces the retro skins share. Only the look of the early-2000s players is borrowed (colours,
// bevels, LCDs); no names or logos.

/// A seek surface: draws `content` for the played fraction (the finger's while dragging) and seeks on
/// tap or drag. Each skin only draws its own groove and thumb.
struct SeekArea<Content: View>: View {
    @Environment(PlayerController.self) private var player
    @ViewBuilder var content: (_ fraction: Double, _ size: CGSize) -> Content
    @State private var dragging: Double?

    var body: some View {
        GeometryReader { geo in
            let duration = max(player.durationMs, 1)
            let fraction = dragging ?? min(max(player.positionMs / duration, 0), 1)
            content(fraction, geo.size)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { dragging = min(max($0.location.x / max(geo.size.width, 1), 0), 1) }
                        .onEnded {
                            player.seek(to: min(max($0.location.x / max(geo.size.width, 1), 0), 1) * duration)
                            Haptics.tap()
                            dragging = nil
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Progress", tableName: "Player"))
        .accessibilityValue(Text("\(PlayerClock.text(player.positionMs)) of \(PlayerClock.text(player.durationMs))"))
        .accessibilityAdjustableAction { direction in
            let step = 10_000.0
            player.seek(to: min(max(player.positionMs + (direction == .increment ? step : -step), 0), player.durationMs))
        }
    }
}

/// Text that slides sideways when it is longer than the room it has (long titles scroll instead of being cut).
struct MarqueeText: View {
    let text: String
    var font: Font = .body
    var color: Color = .primary
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let pointsPerSecond = 30.0
    private static let pauseSeconds = 1.5

    var body: some View {
        let overflow = max(textWidth - boxWidth, 0)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: overflow == 0 || reduceMotion)) { timeline in
            let travel = overflow / Self.pointsPerSecond
            let cycle = travel * 2 + Self.pauseSeconds * 2
            let t = cycle > 0 ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) : 0
            let x: Double = {
                if t < Self.pauseSeconds { return 0 }
                if t < Self.pauseSeconds + travel { return -(t - Self.pauseSeconds) * Self.pointsPerSecond }
                if t < Self.pauseSeconds * 2 + travel { return -overflow }
                return -overflow + (t - Self.pauseSeconds * 2 - travel) * Self.pointsPerSecond
            }()
            Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
                .background(GeometryReader { g in Color.clear.onAppear { textWidth = g.size.width }.onChange(of: g.size.width) { _, w in textWidth = w } })
                .offset(x: overflow > 0 && !reduceMotion ? x : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GeometryReader { g in Color.clear.onAppear { boxWidth = g.size.width }.onChange(of: g.size.width) { _, w in boxWidth = w } })
        .clipped()
    }
}

/// A round skinned button with an SF Symbol: the skins give the `face` and the `ink`.
struct SymbolButton<Face: View>: View {
    let symbol: String
    let label: LocalizedStringKey
    let size: CGFloat
    var ink: Color
    var glyphScale: CGFloat = 0.5
    var enabled = true
    @ViewBuilder var face: Face
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            ZStack {
                face
                Image(systemName: symbol).font(.system(size: size * glyphScale, weight: .semibold)).foregroundStyle(ink)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.38)
        .accessibilityLabel(Text(label, tableName: "Player"))
    }
}

/// What the skins call for the symbol of the play button.
extension PlayerController {
    var playSymbol: String { isPlaying ? "pause.fill" : "play.fill" }
}

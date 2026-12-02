import SwiftUI

// ALUMINUM: the brushed-metal jukebox of 2008: round metal buttons, a pale LCD and Cover Flow.

private enum Metal {
    static let ink = Color(playerHex: 0x2E2E2E)
    static let blue = Color(playerHex: 0x2E6FD8)
}

struct AluminumLayout: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        let item = player.current
        VStack(spacing: 0) {
            // transport on the left of the bar
            HStack(spacing: 6) {
                MetalButton(symbol: "backward.fill", label: "Previous", size: 40) { player.previous() }
                MetalButton(symbol: player.playSymbol, label: player.isPlaying ? "Pause" : "Play", size: 52) { player.toggle() }
                MetalButton(symbol: "forward.fill", label: "Next", size: 40) { player.next() }
                Spacer()
                if let extras = player as ShuffleRepeatControlling? {
                    MetalButton(symbol: "shuffle", label: "Shuffle", size: 34, on: extras.isShuffled, action: extras.toggleShuffle)
                    MetalButton(symbol: extras.repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", size: 34, on: extras.repeatMode != .off, action: extras.cycleRepeat)
                }
            }
            Spacer().frame(height: 10)
            // the pale LCD
            VStack(spacing: 0) {
                Text(item?.title ?? "").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(playerHex: 0x1E1E1E)).lineLimit(1)
                Text([item?.artist ?? "", item?.album ?? ""].filter { !$0.isEmpty }.joined(separator: " — "))
                    .font(.system(size: 12)).foregroundStyle(Color(playerHex: 0x4A4A4A)).lineLimit(1)
                Spacer().frame(height: 6)
                HStack(spacing: 6) {
                    Text(PlayerClock.text(player.positionMs)).font(.system(size: 10)).foregroundStyle(Color(playerHex: 0x3A3A3A))
                    SeekArea { f, size in
                        ZStack(alignment: .leading) {
                            Rectangle().strokeBorder(Color(playerHex: 0x555555), lineWidth: 1).frame(height: 7)
                            Rectangle().fill(Color(playerHex: 0x555555)).frame(width: size.width * f, height: 7)
                            Rectangle().fill(Color(playerHex: 0x222222)).frame(width: 8, height: 8).rotationEffect(.degrees(45))
                                .offset(x: (size.width - 8) * f)
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 24)
                    Text("-" + PlayerClock.text(max(player.durationMs - player.positionMs, 0)))
                        .font(.system(size: 10)).foregroundStyle(Color(playerHex: 0x3A3A3A))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(LinearGradient(colors: [Color(playerHex: 0xF2F4E6), Color(playerHex: 0xD8DCC4)], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(playerHex: 0x8C8C8C), lineWidth: 1))
            Spacer().frame(height: 10)
            CoverFlow().frame(maxHeight: .infinity)
            Spacer().frame(height: 8)
        }
    }
}

private struct MetalButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let size: CGFloat
    var on = false
    let action: () -> Void

    var body: some View {
        SymbolButton(symbol: symbol, label: label, size: size, ink: on ? Metal.blue : Metal.ink, glyphScale: 0.42, face: {
            Circle().fill(LinearGradient(colors: [Color(playerHex: 0xFDFDFD), Color(playerHex: 0xC9C9C9), Color(playerHex: 0xA0A0A0)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Color(playerHex: 0x6E6E6E), lineWidth: 1))
        }, action: action)
    }
}

/// The iPod's Cover Flow over the songs of the queue: the one in front face-on with its reflection,
/// the rest turned away. Swiping only browses (the music never changes); tapping a side cover brings
/// it forward; tapping the one in front plays it.
private struct CoverFlow: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = 0.0
    @State private var dragBase: Double?
    @State private var touchedAt = Date.distantPast

    private static let reflection: CGFloat = 0.35
    /// Browsing pauses following the song playing for this long.
    private static let followAfterSeconds = 8.0

    var body: some View {
        GeometryReader { geo in
            let items = player.queue
            let captionHeight: CGFloat = 52
            let side = max(min(geo.size.width * 0.52, (geo.size.height - captionHeight) / (1 + Self.reflection + 0.12)), 40)
            let spacing = side * 0.66
            let step = side * 0.16
            let top = max((geo.size.height - (side * (1 + Self.reflection) + captionHeight)) / 2, 0)
            let visible = Int((geo.size.width / 2 - spacing) / step) + 3
            let front = items.isEmpty ? 0 : min(max(Int(position.rounded()), 0), items.count - 1)
            ZStack(alignment: .top) {
                // far ones first, so the front one is drawn on top
                ForEach(Array(items.enumerated()).filter { abs(Double($0.offset) - position) < Double(visible) }.sorted { abs(Double($0.offset) - position) > abs(Double($1.offset) - position) }, id: \.element.id) { i, item in
                    let d = Double(i) - position
                    let near = min(max(d, -1), 1)
                    let x = abs(d) <= 1 ? spacing * d : (spacing + step * (abs(d) - 1)) * (d < 0 ? -1 : 1)
                    let scale = 1 - 0.18 * abs(near)
                    Flowed(item: item, side: side)
                        .rotation3DEffect(.degrees(-62 * near), axis: (0, 1, 0), perspective: 0.35)
                        .scaleEffect(scale)
                        .opacity(min(max(Double(visible) - abs(d), 0), 1))
                        .offset(x: x, y: top)
                        .onTapGesture {
                            touchedAt = Date()
                            Haptics.selection()
                            if i == front {
                                if i != player.index { player.skip(to: i) }
                            } else {
                                withAnimation(spring) { position = Double(i) }
                            }
                        }
                        .accessibilityLabel(Text(item.title))
                }
                if items.indices.contains(front) {
                    VStack(spacing: 2) {
                        Text(items[front].title).font(.system(size: 14, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(items[front].artist).font(.system(size: 12)).foregroundStyle(Color(playerHex: 0xB0B0B0)).lineLimit(1)
                    }
                    .frame(width: geo.size.width - 32, height: captionHeight)
                    .offset(y: top + side * (1 + Self.reflection))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if dragBase == nil { dragBase = position }
                        touchedAt = Date()
                        position = min(max((dragBase ?? 0) - Double(value.translation.width / spacing), -0.4), Double(items.count - 1) + 0.4)
                    }
                    .onEnded { value in
                        let predicted = (dragBase ?? position) - Double(value.predictedEndTranslation.width / spacing) * 0.5
                        dragBase = nil
                        touchedAt = Date()
                        let target = min(max(predicted.rounded(), 0), Double(max(items.count - 1, 0)))
                        withAnimation(spring) { position = target }
                    }
            )
        }
        .background(LinearGradient(colors: [Color(playerHex: 0x2A2A2A), .black], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        // a new song started: glide to it, unless you are browsing
        .onChange(of: player.index, initial: true) { _, i in
            guard i >= 0, dragBase == nil, Date().timeIntervalSince(touchedAt) > Self.followAfterSeconds else { return }
            withAnimation(spring) { position = Double(i) }
        }
    }

    private var spring: Animation { reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.85) }
}

/// One cover with its reflection on the glossy floor.
private struct Flowed: View {
    let item: PlayItem
    let side: CGFloat
    private static let reflection: CGFloat = 0.35

    var body: some View {
        VStack(spacing: 0) {
            CoverFill(item: item).frame(width: side, height: side).clipped()
            CoverFill(item: item).frame(width: side, height: side).clipped()
                .scaleEffect(x: 1, y: -1)
                .frame(width: side, height: side * Self.reflection, alignment: .top)
                .clipped()
                .opacity(0.35)
                .overlay(LinearGradient(colors: [.black.opacity(0.3), .black], startPoint: .top, endPoint: .bottom))
        }
        .frame(width: side)
    }
}

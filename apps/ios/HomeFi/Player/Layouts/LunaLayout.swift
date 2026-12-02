import SwiftUI

// LUNA: a glossy blue 2001 desktop player: rays around the album, a green seek pill, round orbs.

struct LunaLayout: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        let item = player.current
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                // "ambience": rays around the album
                ZStack {
                    LunaRays(playing: player.isPlaying)
                    GeometryReader { geo in
                        CoverFill(item: item)
                            .frame(width: geo.size.width * 0.48, height: geo.size.width * 0.48)
                            .clipShape(Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(PlayerSpace.m)
                }
                .frame(maxHeight: .infinity)
                HStack {
                    Text([item?.artist ?? "", item?.title ?? ""].filter { !$0.isEmpty }.joined(separator: " : "))
                        .font(.system(size: 13)).foregroundStyle(.white).lineLimit(1)
                    Spacer()
                    Text(PlayerClock.text(player.positionMs)).font(.system(size: 12)).foregroundStyle(Color(playerHex: 0x9EC5FF))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color(playerHex: 0x1D2D5C))
            }
            .background(Color(playerHex: 0x0A1450))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(playerHex: 0x0B2A80), lineWidth: 2))
            .frame(maxHeight: .infinity)
            Spacer().frame(height: 10)
            LunaSeek().frame(height: 22)
            Spacer().frame(height: 10)
            HStack(spacing: 10) {
                LunaOrb(symbol: player.playSymbol, label: player.isPlaying ? "Pause" : "Play", size: 64) { player.toggle() }
                LunaOrb(symbol: "backward.fill", label: "Previous", size: 40) { player.previous() }
                LunaOrb(symbol: "forward.fill", label: "Next", size: 40) { player.next() }
                Spacer()
                if let extras = player as ShuffleRepeatControlling? {
                    LunaOrb(symbol: "shuffle", label: "Shuffle", size: 34, on: extras.isShuffled, action: extras.toggleShuffle)
                    LunaOrb(symbol: extras.repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", size: 34, on: extras.repeatMode != .off, action: extras.cycleRepeat)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(LinearGradient(colors: [Color(playerHex: 0xE8EEF8), Color(playerHex: 0xA9BDE0)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(playerHex: 0x5C7CC0), lineWidth: 1))
            Spacer().frame(height: 12)
        }
    }
}

private struct LunaRays: View {
    let playing: Bool
    private static let rays = 64

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { timeline in
            let half = Self.rays / 2
            let levels = VisualLevels.bands(count: half, at: timeline.date.timeIntervalSinceReferenceDate, playing: playing)
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                ctx.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .radialGradient(Gradient(colors: [Color(playerHex: 0x1C3AA8), Color(playerHex: 0x000033)]),
                                               center: c, startRadius: 0, endRadius: max(size.width, size.height) / 1.4))
                let base = min(size.width, size.height)
                let r0 = base * 0.27
                for i in 0..<Self.rays {
                    let a = 2 * Double.pi * Double(i) / Double(Self.rays)
                    let v = levels[i % half]
                    let r1 = r0 + 8 + CGFloat(v) * base * 0.2
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + r0 * cos(a), y: c.y + r0 * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
                    ctx.stroke(p, with: .color(Color(playerHex: 0x7FD4FF, opacity: 0.35 + v * 0.6)), lineWidth: 4)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LunaSeek: View {
    var body: some View {
        SeekArea { f, size in
            let pill = CGSize(width: 26, height: 14)
            ZStack(alignment: .leading) {
                Capsule().fill(Color(playerHex: 0x0E2366)).frame(height: 6)
                Capsule().fill(Color(playerHex: 0x7FD4FF)).frame(width: max(size.width * f, 6), height: 6)
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(playerHex: 0xB8F0A8), Color(playerHex: 0x2E9A36)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(playerHex: 0x1C5A20), lineWidth: 1))
                    .frame(width: pill.width, height: pill.height)
                    .offset(x: (size.width - pill.width) * f)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

private struct LunaOrb: View {
    let symbol: String
    let label: LocalizedStringKey
    let size: CGFloat
    var on = false
    let action: () -> Void

    var body: some View {
        SymbolButton(symbol: symbol, label: label, size: size, ink: Color(playerHex: 0x14326E), face: {
            Circle().fill(on
                ? RadialGradient(colors: [Color(playerHex: 0xD6FFD0), Color(playerHex: 0x3CB043)], center: .center, startRadius: 0, endRadius: size / 2)
                : RadialGradient(colors: [.white, Color(playerHex: 0x9DB8E6), Color(playerHex: 0x3D6CC8)], center: .center, startRadius: 0, endRadius: size / 2))
                .overlay(Circle().strokeBorder(Color(playerHex: 0x2E4E9A), lineWidth: 1))
                // the glossy highlight on the upper half
                .overlay(Circle().inset(by: size / 10).fill(LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0), .init(color: .clear, location: 0.5)], startPoint: .top, endPoint: .bottom)))
        }, action: action)
    }
}

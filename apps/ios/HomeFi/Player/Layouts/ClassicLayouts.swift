import SwiftUI

// The four plain layouts over the same controls: Classic, Immersive, Vinyl and Studio.

/// Cover (or the mascot) on top, everything centered.
struct ClassicLayout: View {
    @Environment(\.playerCompact) private var compact

    var body: some View {
        VStack(spacing: 0) {
            PlayerStage().frame(maxHeight: .infinity).padding(.vertical, compact ? PlayerSpace.xs : PlayerSpace.s)
            PlayerInfo(centered: true)
            Spacer().frame(height: compact ? PlayerSpace.s : PlayerSpace.m)
            StyledSeekBar()
            if !compact { Spacer().frame(height: PlayerSpace.s) }
            PlayerTransport()
            LayoutBottom()
        }
    }
}

/// The album fills the screen behind; text and controls sit on the fade.
struct ImmersiveLayout: View {
    @Environment(\.playerCompact) private var compact

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            PlayerInfo(centered: false, large: true)
            Spacer().frame(height: compact ? PlayerSpace.s : PlayerSpace.l)
            StyledSeekBar()
            if !compact { Spacer().frame(height: PlayerSpace.s) }
            PlayerTransport()
            Spacer().frame(height: compact ? PlayerSpace.m : PlayerSpace.xl)
        }
    }
}

/// A record turning on the platter while the music plays.
struct VinylLayout: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.playerCompact) private var compact

    var body: some View {
        VStack(spacing: 0) {
            VinylRecord(item: player.current, spinning: player.isPlaying)
                .padding(.vertical, compact ? PlayerSpace.xs : PlayerSpace.m)
                .frame(maxHeight: .infinity)
            PlayerInfo(centered: true)
            Spacer().frame(height: compact ? PlayerSpace.s : PlayerSpace.m)
            StyledSeekBar()
            if !compact { Spacer().frame(height: PlayerSpace.s) }
            PlayerTransport()
            LayoutBottom()
        }
    }
}

/// Hi-fi deck: track strip, spectrum and VU meters.
struct StudioLayout: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.playerCompact) private var compact

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlayerSpace.m) {
                SquareCover(item: player.current, radius: 10, size: compact ? 52 : 64)
                PlayerInfo(centered: false)
            }
            .padding(.vertical, compact ? PlayerSpace.xs : PlayerSpace.s)
            // the spectrum takes what is left; the meters shrink with the screen, never past 150 pt
            GeometryReader { geo in
                let vu = min(max(geo.size.height * 0.42, 72), 150)
                VStack(spacing: PlayerSpace.s) {
                    StudioPanel { SpectrumBars(playing: player.isPlaying) }.frame(maxHeight: .infinity)
                    VuMeters(playing: player.isPlaying).frame(height: vu)
                }
            }
            Spacer().frame(height: compact ? PlayerSpace.s : PlayerSpace.m)
            StyledSeekBar()
            if !compact { Spacer().frame(height: PlayerSpace.s) }
            PlayerTransport()
            LayoutBottom()
        }
    }
}

private struct StudioPanel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(PlayerSpace.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.secondarySystemBackground).opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - stage

/// Album or the mascot: swipe, tap, or pick with the icons below. Remembers the choice (`stage`).
struct PlayerStage: View {
    @Environment(PlayerController.self) private var player
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: PlayerSpace.xs) {
            TabView(selection: $settings.stage) {
                TrackChange(item: player.current) { shown in
                    SquareCover(item: shown, radius: 16)
                }
                .padding(.horizontal, PlayerSpace.m)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation { settings.stage = .mascot } }
                .tag(Stage.cover)
                if let item = player.current {
                    MascotStage(item: item)
                        .contentShape(Rectangle())
                        .tag(Stage.mascot)
                } else {
                    Color.clear.tag(Stage.mascot)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: PlayerSpace.xs) {
                stageButton(.cover, symbol: "opticaldisc", label: "Album cover")
                stageButton(.mascot, symbol: "face.smiling", label: "Mascot")
            }
        }
    }

    private func stageButton(_ stage: Stage, symbol: String, label: LocalizedStringKey) -> some View {
        Button {
            Haptics.selection()
            withAnimation { settings.stage = stage }
        } label: {
            Image(systemName: symbol).font(.system(size: 18))
                .foregroundStyle(settings.stage == stage ? Color.homefiAccent : Color.secondary.opacity(0.7))
                .frame(width: 44, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label, tableName: "Player"))
        .accessibilityAddTraits(settings.stage == stage ? [.isSelected] : [])
    }
}

// MARK: - vinyl

/// Keeps the angle of the record across pauses: a plain class advanced inside the timeline.
private final class Spin {
    var angle = 0.0
    var last: TimeInterval?

    func advance(now: TimeInterval, spinning: Bool, degreesPerSecond: Double) -> Double {
        defer { last = spinning ? now : nil }
        if spinning, let last { angle = (angle + (now - last) * degreesPerSecond).truncatingRemainder(dividingBy: 360) }
        return angle
    }
}

/// A black record with grooves and the cover as its label, turning at 33 rpm (200 degrees a second, like Android).
struct VinylRecord: View {
    let item: PlayItem?
    let spinning: Bool
    @State private var spin = Spin()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let degreesPerSecond = 200.0

    var body: some View {
        TimelineView(.animation(paused: !spinning || reduceMotion)) { timeline in
            let angle = spin.advance(now: timeline.date.timeIntervalSinceReferenceDate, spinning: spinning && !reduceMotion, degreesPerSecond: Self.degreesPerSecond)
            ZStack {
                Canvas { ctx, size in
                    let r = min(size.width, size.height) / 2
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    ctx.fill(disc, with: .radialGradient(Gradient(colors: [Color(playerHex: 0x2A2A2E), Color(playerHex: 0x0B0B0D)]),
                                                         center: c, startRadius: 0, endRadius: r))
                    var gr = r * 0.95
                    while gr > r * 0.4 {
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
                                   with: .color(.white.opacity(0.06)), lineWidth: 1.2)
                        gr -= r * 0.035
                    }
                    // light catching the grooves
                    var arc = Path()
                    arc.move(to: c)
                    arc.addArc(center: c, radius: r, startAngle: .degrees(-60), endAngle: .degrees(-10), clockwise: false)
                    arc.closeSubpath()
                    ctx.fill(arc, with: .color(.white.opacity(0.10)))
                }
                GeometryReader { geo in
                    let d = min(geo.size.width, geo.size.height) * 0.38
                    ZStack {
                        CoverFill(item: item).frame(width: d, height: d).clipShape(Circle())
                        Circle().fill(Color(.systemBackground)).frame(width: 10, height: 10)
                    }
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            }
            .rotationEffect(.degrees(angle))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - studio meters

/// A row of bars riding the levels (a visual: see `VisualLevels`).
struct SpectrumBars: View {
    let playing: Bool
    private static let bars = 32

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { timeline in
            let levels = VisualLevels.bands(count: Self.bars, at: timeline.date.timeIntervalSinceReferenceDate, playing: playing)
            Canvas { ctx, size in
                let gap: CGFloat = 3
                let w = (size.width - gap * CGFloat(Self.bars - 1)) / CGFloat(Self.bars)
                let gradient = Gradient(colors: [Color(playerHex: 0x10B981), Color(playerHex: 0x0891B2), Color(playerHex: 0x1D4ED8)])
                for (i, v) in levels.enumerated() {
                    let h = max(CGFloat(v) * size.height, 3)
                    let rect = CGRect(x: CGFloat(i) * (w + gap), y: size.height - h, width: w, height: h)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: min(w / 2, 4)),
                             with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: size.height - h), endPoint: CGPoint(x: 0, y: size.height)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Two needle meters (left and right), a visual like `SpectrumBars`.
struct VuMeters: View {
    let playing: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let bands = VisualLevels.bands(count: 8, at: t, playing: playing)
            let left = bands.prefix(4).reduce(0, +) / 4
            let right = bands.suffix(4).reduce(0, +) / 4
            HStack(spacing: PlayerSpace.s) {
                Meter(level: left, name: "L")
                Meter(level: right, name: "R")
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Meter: View {
    let level: Double
    let name: String

    var body: some View {
        Canvas { ctx, size in
            let face = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12)
            ctx.fill(face, with: .linearGradient(Gradient(colors: [Color(playerHex: 0xF4EBC8), Color(playerHex: 0xD9CC96)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let pivot = CGPoint(x: size.width / 2, y: size.height * 1.05)
            let length = size.height * 0.85
            // the scale: nine ticks across a 90 degree sweep, the last two red
            for k in 0...8 {
                let a = Angle.degrees(-135 + Double(k) * 11.25).radians
                let inner = length * 0.9, outer = length
                var tick = Path()
                tick.move(to: CGPoint(x: pivot.x + inner * cos(a), y: pivot.y + inner * sin(a)))
                tick.addLine(to: CGPoint(x: pivot.x + outer * cos(a), y: pivot.y + outer * sin(a)))
                ctx.stroke(tick, with: .color(k >= 7 ? Color(playerHex: 0xB3261E) : Color(playerHex: 0x3A3A3A)), lineWidth: 1.5)
            }
            let needle = Angle.degrees(-135 + 90 * min(max(level, 0), 1)).radians
            var n = Path()
            n.move(to: pivot)
            n.addLine(to: CGPoint(x: pivot.x + length * cos(needle), y: pivot.y + length * sin(needle)))
            ctx.stroke(n, with: .color(Color(playerHex: 0x222222)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            ctx.draw(Text(name).font(.caption.bold()).foregroundStyle(Color(playerHex: 0x3A3A3A)), at: CGPoint(x: 14, y: 14))
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

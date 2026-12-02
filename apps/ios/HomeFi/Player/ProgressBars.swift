import SwiftUI

/// Colours of a progress bar: `played`, the `rest` of the track and the text under it.
struct ProgressColors {
    var played: Color
    var rest: Color
    var text: Color

    static let standard = ProgressColors(played: .homefiAccent, rest: Color.primary.opacity(0.18), text: .secondary)

    init(played: Color, rest: Color, text: Color) {
        self.played = played; self.rest = rest; self.text = text
    }

    init(_ palette: LyricsPalette) {
        self.init(played: palette.fill, rest: palette.ink.opacity(0.18), text: palette.label)
    }
}

/// The player's seek bar in the style picked in Settings, with the times under it. Tap or drag to seek.
struct StyledSeekBar: View {
    @Environment(PlayerController.self) private var player
    @Environment(PlayerSettingsStore.self) private var prefs
    var colors: ProgressColors = .standard
    @State private var seeking: Double?

    var body: some View {
        let duration = max(player.durationMs, 1)
        let fraction = seeking ?? min(max(player.positionMs / duration, 0), 1)
        VStack(spacing: 0) {
            ProgressTrack(
                fraction: fraction,
                style: prefs.progressStyle,
                thickness: prefs.progressThickness,
                animate: prefs.progressAnimated && player.isPlaying && seeking == nil,
                seed: player.mediaId ?? "",
                colors: colors
            )
            .frame(height: 32)
            .contentShape(Rectangle())
            .overlay {
                GeometryReader { geo in
                    Color.clear.contentShape(Rectangle()).gesture(seekGesture(width: geo.size.width, duration: duration))
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Progress", tableName: "Player"))
            .accessibilityValue(Text("\(PlayerClock.text(player.positionMs)) of \(PlayerClock.text(player.durationMs))"))
            .accessibilityAdjustableAction { direction in
                let step = 10_000.0
                player.seek(to: min(max(player.positionMs + (direction == .increment ? step : -step), 0), player.durationMs))
            }
            HStack {
                Text(PlayerClock.text(seeking.map { $0 * duration } ?? player.positionMs))
                Spacer()
                Text(PlayerClock.text(player.durationMs))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(colors.text)
        }
    }

    private func seekGesture(width: CGFloat, duration: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                seeking = min(max(value.location.x / max(width, 1), 0), 1)
            }
            .onEnded { value in
                let f = min(max(value.location.x / max(width, 1), 0), 1)
                player.seek(to: f * duration)
                Haptics.tap()
                seeking = nil
            }
    }
}

/// The bar alone: also used for the previews in Settings.
struct ProgressTrack: View {
    let fraction: Double
    let style: ProgressStyle
    let thickness: ProgressThickness
    let animate: Bool
    let seed: String
    var colors: ProgressColors = .standard

    @State private var ramp = AmplitudeRamp()
    @State private var settling = false
    @State private var heights: [Double] = []

    private static let waveLengthPoints: CGFloat = 26
    private static let wavePeriodSeconds = 1.4
    private static let waveformBars = 64
    private static let ledSegments = 40

    var body: some View {
        // only the wavy / waveform / neon looks move: everything else is drawn once
        let moves = style == .wavy || style == .waveform || style == .neon
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !(moves && (animate || settling)))) { timeline in
            Canvas { ctx, size in
                draw(&ctx, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .onChange(of: animate, initial: true) { _, on in
            ramp.set(on)
            settling = true
            Task { try? await Task.sleep(for: .milliseconds(500)); if !animate { settling = false } }
        }
        .onChange(of: seed, initial: true) { _, s in heights = Self.heights(for: s) }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let t = thickness.points
        let y = size.height / 2
        let x = size.width * fraction
        let phase = (time / Self.wavePeriodSeconds).truncatingRemainder(dividingBy: 1) * 2 * .pi
        switch style {
        case .classic:
            line(&ctx, colors.rest, 0, size.width, y, t)
            line(&ctx, colors.played, 0, x, y, t)
            let r = t * 1.6 + 3
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(colors.played))
        case .wavy:
            line(&ctx, colors.rest, x, size.width, y, t)
            var wave = Path()
            let amp = 4 * ramp.value(at: Date(timeIntervalSinceReferenceDate: time)) 
            wave.move(to: CGPoint(x: 0, y: y))
            var px: CGFloat = 0
            while px <= x {
                wave.addLine(to: CGPoint(x: px, y: y + amp * sin(px / Self.waveLengthPoints * 2 * .pi - phase)))
                px += 2
            }
            ctx.stroke(wave, with: .color(colors.played), style: StrokeStyle(lineWidth: t, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(roundedRect: CGRect(x: x - t / 2, y: y - 9, width: t, height: 18), cornerRadius: t), with: .color(colors.played))
        case .waveform:
            let n = Self.waveformBars
            let w = size.width / CGFloat(n)
            let live = animate
            for i in 0..<n {
                let cx = CGFloat(i) * w + w / 2
                let near = 1 - min(max(abs(cx - x) / (size.width * 0.15), 0), 1)
                let base = heights.indices.contains(i) ? heights[i] : 0.5
                let level = live ? 0.5 + 0.5 * sin(time * 6 + Double(i) * 0.7) : 0
                let h = min(max(base * (1 - near * 0.4) + level * near * 0.8, 0.1), 1) * size.height * 0.9
                let bar = CGRect(x: cx - w * 0.3, y: y - h / 2, width: w * 0.6, height: h)
                ctx.fill(Path(roundedRect: bar, cornerRadius: w * 0.3), with: .color(cx <= x ? colors.played : colors.rest))
            }
        case .neon:
            line(&ctx, colors.rest, 0, size.width, y, t)
            let gradient = Gradient(colors: [Color(playerHex: 0x1D4ED8), Color(playerHex: 0x0891B2), Color(playerHex: 0x10B981)])
            let shading = GraphicsContext.Shading.linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
            if x > 0 {
                var glow = Path(); glow.move(to: CGPoint(x: 0, y: y)); glow.addLine(to: CGPoint(x: x, y: y))
                var glowCtx = ctx
                glowCtx.opacity = 0.25
                glowCtx.stroke(glow, with: shading, style: StrokeStyle(lineWidth: t * 3, lineCap: .round))
                ctx.stroke(glow, with: shading, style: StrokeStyle(lineWidth: t, lineCap: .round))
            }
            let pulse = animate ? 0.7 + 0.3 * sin(phase * 2) : 1
            let halo = t * 4, core = t * 1.4
            ctx.fill(Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                     with: .color(Color(playerHex: 0x10B981, opacity: 0.35 * pulse)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - core, y: y - core, width: core * 2, height: core * 2)), with: .color(.white))
        case .led:
            let segments = Self.ledSegments
            let gap: CGFloat = 2
            let w = (size.width - gap * CGFloat(segments - 1)) / CGFloat(segments)
            let h = t * 2.2
            for i in 0..<segments {
                let lit = (Double(i) + 0.5) / Double(segments) <= fraction
                let c: Color
                if !lit { c = colors.rest }
                else if Double(i) > Double(segments) * 0.85 { c = Color(playerHex: 0xE5484D) }
                else if Double(i) > Double(segments) * 0.65 { c = Color(playerHex: 0xE5C04D) }
                else { c = Color(playerHex: 0x3DD68C) }
                ctx.fill(Path(CGRect(x: CGFloat(i) * (w + gap), y: y - h / 2, width: w, height: h)), with: .color(c))
            }
        case .minimal:
            line(&ctx, colors.rest, 0, size.width, y, t * 0.6)
            line(&ctx, colors.played, 0, x, y, t * 0.6)
        }
    }

    private func line(_ ctx: inout GraphicsContext, _ color: Color, _ from: CGFloat, _ to: CGFloat, _ y: CGFloat, _ width: CGFloat) {
        guard to > from else { return }
        var p = Path()
        p.move(to: CGPoint(x: from, y: y))
        p.addLine(to: CGPoint(x: to, y: y))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// The same pseudo-random heights for the same song (a stable "waveform").
    private static func heights(for seed: String) -> [Double] {
        var state = UInt64(truncatingIfNeeded: seed.utf8.reduce(1469598103934665603 as UInt64) { ($0 ^ UInt64($1)) &* 1099511628211 })
        return (0..<waveformBars).map { _ in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return 0.25 + Double(state >> 40) / Double(1 << 24) * 0.75
        }
    }
}

/// The wave flattens smoothly when playback pauses (and rises again): a 0...1 value that eases over
/// `duration` seconds. A plain class, read inside the timeline.
@MainActor
final class AmplitudeRamp {
    private var from = 0.0
    private var target = 0.0
    private var changedAt = Date.distantPast
    private static let duration = 0.4

    func set(_ on: Bool) {
        let now = Date()
        from = value(at: now)
        target = on ? 1 : 0
        changedAt = now
    }

    func value(at date: Date) -> Double {
        let k = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        return from + (target - from) * k
    }
}

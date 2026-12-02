import SwiftUI

private let glowAlpha: Double = 0.34
private let pulseDecay: Double = 2.5
private let flashAlpha: Double = 0.28
private let ringRestAlpha: Double = 0.25
private let ringSwell: CGFloat = 0.07
/// Frames a second while motion is calm (the glow still follows the beat, nothing scales).
private let calmFrameInterval: TimeInterval = 1.0 / 15

/// The beat the rider pedals to. [positionNow] gives the song's position now (ms) on every frame; the pulse is
/// computed from the beat grid, not detected. [content] sits inside (the big RPM). With reduced motion the ring
/// does not swell: only its glow follows the beat (the "subtle" motion level of docs/EXERCISE_UI.md section 8).
struct BeatPulse<Content: View>: View {
    let pulse: RidePulse
    let active: Bool
    let positionNow: () -> Double
    let offsetMs: Int
    let style: PulseStyle
    let color: Color
    var ringWidth: CGFloat = 8
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moving: Bool { active && pulse.strokeMs > 0 }

    /// 0 on the stroke, rising to 1 just before the next.
    private func phase() -> Double {
        guard moving else { return 0 }
        let p = (positionNow() - Double(offsetMs) - pulse.firstBeatMs) / pulse.strokeMs
        return ((p.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1)
    }

    /// 1 on the stroke, fading out.
    private func hit() -> Double { moving ? pow(1 - phase(), pulseDecay) : 0 }

    var body: some View {
        ZStack {
            switch style {
            case .flash:
                TimelineView(.animation(minimumInterval: reduceMotion ? calmFrameInterval : nil, paused: !moving)) { _ in
                    // capped well under the flash limits of docs/EXERCISE_UI.md section 8
                    color.opacity(hit() * (reduceMotion ? flashAlpha / 2 : flashAlpha))
                }
                .allowsHitTesting(false)
            case .ring:
                TimelineView(.animation(minimumInterval: reduceMotion ? calmFrameInterval : nil, paused: !moving)) { _ in
                    Canvas { ctx, size in
                        let k = hit()
                        let swell = reduceMotion ? 0 : ringSwell
                        let r = min(size.width, size.height) / 2 - ringWidth * 2
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        func circle(_ radius: CGFloat) -> Path {
                            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                        }
                        ctx.fill(circle(r * (1 + CGFloat(k) * swell)), with: .color(color.opacity(k * glowAlpha)))
                        ctx.stroke(circle(r), with: .color(color.opacity(ringRestAlpha)), lineWidth: ringWidth)
                        ctx.stroke(
                            circle(r * (1 + CGFloat(k) * swell)),
                            with: .color(color.opacity(ringRestAlpha + k * (1 - ringRestAlpha))),
                            lineWidth: ringWidth * (reduceMotion ? 1 : (1 + CGFloat(k))),
                        )
                    }
                }
                .allowsHitTesting(false)
            case .bar:
                EmptyView()
            }
            content
            if style == .bar {
                VStack {
                    Spacer()
                    TimelineView(.animation(minimumInterval: reduceMotion ? calmFrameInterval : nil, paused: !moving)) { _ in
                        Canvas { ctx, size in
                            let round = size.height / 2
                            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: round), with: .color(color.opacity(ringRestAlpha)))
                            ctx.fill(
                                Path(roundedRect: CGRect(x: 0, y: 0, width: size.width * CGFloat(phase()), height: size.height), cornerRadius: round),
                                with: .color(color),
                            )
                        }
                    }
                    .frame(height: ringWidth)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

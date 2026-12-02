import SwiftUI

// Kinetic type, like a title in a video edit: the words slam in big, upper case, with a hard shadow, while copies of
// them burst out above and below and fade. One spec with the desktop (`RideCallout.svelte`) and the TV (`ride.html`):
// keep the numbers in sync with Android's `RideCallout.kt`.

/// The whole entrance (the echoes spreading and fading).
private let kineticSeconds: Double = 0.9
/// The share of it the words take to land.
private let slamShare: Double = 0.4
/// The words start this big and land at 1.
private let slamFrom: CGFloat = 1.45
/// The echoes: copies at these steps above (-) and below (+), each `echoSpread` of the line apart at the end.
private let echoSteps = [-2, -1, 1, 2]
private let echoSpread: CGFloat = 0.8
private let echoAlpha: Double = 0.35
/// The hard shadow, a fraction of the type size down and right.
private let shadowShare: CGFloat = 0.07
private let scrimAlpha: Double = 0.55
private let countScrimAlpha: Double = 0.75
private let fadeSeconds: Double = 0.16
private let countDigitSize: CGFloat = 180
private let countLabelSize: CGFloat = 30
private let shortChars = 8
private let mediumChars = 18
private let shortSize: CGFloat = 76
private let mediumSize: CGFloat = 52
private let longSize: CGFloat = 36
private let cheerCount = 4

/// The big message in the middle of the ride (`RideView.callout`): "Sprint in 3 · 2 · 1" over a dimmed screen on the
/// countdown's beeps, then "GO!", cheers and the last seconds, and the ride's last words. Draws only; taps go through.
struct RideCalloutLayer: View {
    let callout: RideCallout?
    let zone: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let c = callout {
                Group {
                    if c.kind == .countdown { Countdown(digit: Int(c.n)) } else { Message(callout: c, zone: zone) }
                }
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: fadeSeconds), value: callout != nil)
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Countdown: View {
    let digit: Int

    var body: some View {
        let sprint = SegmentKind.sprint.zoneColor(.dark)
        let label = ex("ex_callout_sprint_in")
        ZStack {
            Color.black.opacity(countScrimAlpha)
            VStack(spacing: 0) {
                KineticText(text: label, color: sprint, size: countLabelSize, echoes: false).id(label)
                // a new text is a new view: its clock starts again
                KineticText(text: String(digit), color: sprint, size: countDigitSize).id(digit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(digit)")
    }
}

private struct Message: View {
    let callout: RideCallout
    let zone: Color

    var body: some View {
        let n = Int(callout.n)
        let sprinting = callout.kind == .go || callout.kind == .cheer || callout.kind == .secondsLeft
        let color = sprinting ? SegmentKind.sprint.zoneColor(.dark) : zone
        let text: String = switch callout.kind {
        case .go: ex("ex_callout_go")
        case .cheer: ex("ex_cheer_\(((n % cheerCount) + cheerCount) % cheerCount)")
        case .secondsLeft: exPlural("ex_callout_seconds_left", n)
        case .goodJob: ex("ex_callout_good_job")
        case .almostDone: ex("ex_callout_almost")
        case .stretch: ex("ex_callout_stretch")
        case .seeYou: ex("ex_callout_see_you")
        case .countdown: String(n)
        }
        let size = text.count <= shortChars ? shortSize : (text.count <= mediumChars ? mediumSize : longSize)
        ZStack {
            // a soft dark pool under the words: readable over the ring, the mountain or the lyrics
            RadialGradient(colors: [.black.opacity(scrimAlpha), .clear], center: .center, startRadius: 0, endRadius: 260)
            KineticText(text: text, color: color, size: size).id(text).padding(.horizontal, 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// [text] in upper case, [size] big, landing from `slamFrom` with a hard shadow; with [echoes], copies burst out above
/// and below and fade. A new [text] plays it again. Motion off: the words, still.
private struct KineticText: View {
    let text: String
    let color: Color
    let size: CGFloat
    var echoes = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let p = reduceMotion ? 1 : min(1, timeline.date.timeIntervalSince(start) / kineticSeconds)
            let slam = ease(min(1, p / slamShare))
            let spread = ease(p)
            let upper = text.uppercased()
            let font = Font.system(size: size, weight: .black)
            ZStack {
                if echoes && !reduceMotion && p < 1 {
                    ForEach(echoSteps, id: \.self) { step in
                        Text(upper).font(font).foregroundStyle(color)
                            .offset(y: CGFloat(step) * echoSpread * size * CGFloat(spread))
                            .opacity(echoAlpha * (1 - p) / Double(abs(step)))
                    }
                }
                Text(upper).font(font).foregroundStyle(color)
                    .shadow(color: .black, radius: 0, x: size * shadowShare, y: size * shadowShare)
                    .scaleEffect(slamFrom + (1 - slamFrom) * CGFloat(slam))
                    .opacity(min(1, slam * 2))
            }
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.5)
        }
    }

    /// FastOutSlowIn, as Compose's easing of the same name.
    private func ease(_ t: Double) -> Double {
        UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1)).value(at: t)
    }
}

import SwiftUI

// HomeFito on a bike: the mascot (a white house with headphones) riding the course, pedalling with the part. Port of
// Android `CourseHomefito.kt`; one spec with the desktop (`lib/homefito-rider.ts`) and the TV (`ride.html`).
//
// Units: the rear wheel touches the ground at (REAR_X, 0), x forward, y down (up is negative), HEIGHT units tall.
// The legs follow the crank (two-bone reach to the pedals), the body leans and bobs with the effort, and on hard
// parts the eyes squeeze and sweat flies back; in easy ones he smiles upright.

let homefitoHeight: CGFloat = 30
let homefitoRearX: CGFloat = 4.5

/// How the rider feels a part.
enum Strain {
    case easy, normal, hard

    var cadenceHz: CGFloat {
        switch self {
        case .easy: 1.1
        case .normal: 1.45
        case .hard: 1.2
        }
    }

    var lean: CGFloat {
        switch self {
        case .easy: 0
        case .normal: 0.1
        case .hard: 0.24
        }
    }
}

extension Optional where Wrapped == SegmentKind {
    var strain: Strain {
        switch self {
        case .seatedClimb, .standingClimb, .sprint, .jumps: .hard
        case .warmUp, .recovery, .coolDown: .easy
        default: .normal
        }
    }
}

private let rear = CGPoint(x: 4.5, y: -4.5)
private let front = CGPoint(x: 19.5, y: -4.5)
private let crankAt = CGPoint(x: 11, y: -4.5)
private let crankR: CGFloat = 2.2
private let seat = CGPoint(x: 9.2, y: -11.6)
private let head = CGPoint(x: 16.6, y: -10.6)
private let bar = CGPoint(x: 17.6, y: -12.8)
private let hipAt = CGPoint(x: 9.8, y: -12.9)
private let thigh: CGFloat = 5
private let shin: CGFloat = 5
private let shoulderAt = CGPoint(x: 12.6, y: -15.4)
private let wheelR: CGFloat = 4.5
private let wallL: CGFloat = 4.6
private let wallR: CGFloat = 14.6
private let wallTop: CGFloat = -20.5
private let eave: CGFloat = 1
private let ridgeY: CGFloat = -25.5
private let cupRx: CGFloat = 1.3
private let cupRy: CGFloat = 2
private let cupY: CGFloat = -17.6
private let bandTop: CGFloat = -30
private let eyeY: CGFloat = -16.6
private let eyeL: CGFloat = 9.4
private let eyeR: CGFloat = 12.4
private let eyeSize: CGFloat = 0.95
private let stillCrank: CGFloat = .pi / 4
private let bobAmp: CGFloat = 0.35
private let farAlpha: CGFloat = 0.55
private let pausedAlpha: CGFloat = 0.6
private let sweat = Color(rideHex: 0x7FD3FF)

/// The knee of a leg from [hip] to [foot]: the two-bone solution that bends forward (towards +x).
private func knee(_ hip: CGPoint, _ foot: CGPoint) -> CGPoint {
    let dx = foot.x - hip.x
    let dy = foot.y - hip.y
    let d = min(hypot(dx, dy), thigh + shin - 0.01)
    let a = atan2(dy, dx)
    let b = acos(clampf((thigh * thigh + d * d - shin * shin) / (2 * thigh * d), -1, 1))
    let k1 = CGPoint(x: hip.x + thigh * cos(a - b), y: hip.y + thigh * sin(a - b))
    let k2 = CGPoint(x: hip.x + thigh * cos(a + b), y: hip.y + thigh * sin(a + b))
    return k1.x >= k2.x ? k1 : k2
}

/// [p] turned by [ang] (radians) around [o].
private func turn(_ p: CGPoint, _ o: CGPoint, _ ang: CGFloat) -> CGPoint {
    let c = cos(ang), s = sin(ang)
    let dx = p.x - o.x, dy = p.y - o.y
    return CGPoint(x: o.x + dx * c - dy * s, y: o.y + dx * s + dy * c)
}

private let housePath: Path = {
    var p = Path()
    p.move(to: CGPoint(x: wallL, y: hipAt.y + 0.4))
    p.addLine(to: CGPoint(x: wallL, y: wallTop))
    p.addLine(to: CGPoint(x: wallL - eave, y: wallTop))
    p.addLine(to: CGPoint(x: (wallL + wallR) / 2, y: ridgeY))
    p.addLine(to: CGPoint(x: wallR + eave, y: wallTop))
    p.addLine(to: CGPoint(x: wallR, y: wallTop))
    p.addLine(to: CGPoint(x: wallR, y: hipAt.y + 0.4))
    p.closeSubpath()
    return p
}()

private let bandPath: Path = {
    var p = Path()
    p.move(to: CGPoint(x: wallL - 0.3, y: cupY - cupRy))
    p.addQuadCurve(to: CGPoint(x: wallR + 0.3, y: cupY - cupRy), control: CGPoint(x: (wallL + wallR) / 2, y: bandTop))
    return p
}()

extension GraphicsContext {
    /// Draws HomeFito riding with the context already placed: (0, 0) is where the rear wheel meets the ridge, scaled to
    /// units and turned to the slope. [clock] is the animation clock in seconds (nil: a still picture).
    func drawHomefito(zone: Color, ink: Color, strain: Strain, clock: CGFloat?, paused: Bool) {
        let moving = clock != nil && !paused
        let crank = moving ? (clock ?? 0) * strain.cadenceHz * 2 * .pi : stillCrank
        let lean = strain.lean
        let bob = moving ? bobAmp * sin(crank * 2) : 0
        let base: Double = paused ? Double(pausedAlpha) : 1
        let inkEdge = ink.opacity(0.85 * base)
        let inkSolid = ink.opacity(base)
        let white = Color.white.opacity(base)
        let zoneC = zone.opacity(base)
        let g = self

        func line(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ c: Color) {
            var p = Path()
            p.move(to: a)
            p.addLine(to: b)
            g.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: w, lineCap: .round))
        }
        func dot(_ p: CGPoint, _ r: CGFloat, _ c: Color) {
            g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(c))
        }
        // a limb: white with an ink edge, like the mascot's arms and legs
        func limb(_ points: [CGPoint], _ alpha: Double) {
            var path = Path()
            path.move(to: points[0])
            for q in points.dropFirst() { path.addLine(to: q) }
            g.stroke(path, with: .color(ink.opacity(0.85 * alpha)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            g.stroke(path, with: .color(Color.white.opacity(alpha)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
        }
        func pedal(_ phase: CGFloat) -> CGPoint {
            CGPoint(x: crankAt.x + crankR * cos(crank + phase), y: crankAt.y + crankR * sin(crank + phase))
        }
        let hip = CGPoint(x: hipAt.x, y: hipAt.y + bob)

        // the far leg, behind the bike
        let farFoot = pedal(.pi)
        limb([hip, knee(hip, farFoot), farFoot], base * Double(farAlpha))
        dot(farFoot, 0.8, ink.opacity(base * Double(farAlpha)))

        // wheels and frame, in the zone's colour
        for hub in [rear, front] {
            g.stroke(Path(ellipseIn: CGRect(x: hub.x - (wheelR - 0.4), y: hub.y - (wheelR - 0.4), width: (wheelR - 0.4) * 2, height: (wheelR - 0.4) * 2)), with: .color(ink.opacity(0.9 * base)), lineWidth: 1.3)
            g.stroke(Path(ellipseIn: CGRect(x: hub.x - (wheelR - 0.4), y: hub.y - (wheelR - 0.4), width: (wheelR - 0.4) * 2, height: (wheelR - 0.4) * 2)), with: .color(zoneC), lineWidth: 0.6)
            dot(hub, 0.6, zoneC)
        }
        line(rear, crankAt, 1.1, zoneC)
        line(crankAt, seat, 1.1, zoneC)
        line(seat, rear, 1, zoneC)
        line(seat, head, 1.1, zoneC)
        line(crankAt, head, 1.1, zoneC)
        line(head, front, 1, zoneC)
        line(head, bar, 1, zoneC)
        line(CGPoint(x: seat.x - 1.4, y: seat.y - 0.3), CGPoint(x: seat.x + 1.4, y: seat.y - 0.3), 1.2, inkSolid)

        // the body: the house leaning from the hip, bobbing with the stroke
        var body = g
        body.translateBy(x: 0, y: bob)
        body.translateBy(x: hipAt.x, y: hipAt.y)
        body.rotate(by: .radians(Double(lean)))
        body.translateBy(x: -hipAt.x, y: -hipAt.y)
        body.fill(housePath, with: .color(white))
        body.stroke(housePath, with: .color(inkEdge), style: StrokeStyle(lineWidth: 0.6, lineJoin: .round))
        // headphones: the band over the roof, a cup on each side in the zone's colour
        body.stroke(bandPath, with: .color(ink.opacity(0.9 * base)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        for cx in [wallL - 0.3, wallR + 0.3] {
            let cup = CGRect(x: cx - cupRx, y: cupY - cupRy, width: cupRx * 2, height: cupRy * 2)
            body.fill(Path(ellipseIn: cup), with: .color(zoneC))
            body.stroke(Path(ellipseIn: cup), with: .color(ink.opacity(0.9 * base)), lineWidth: 0.5)
        }
        // the face: round eyes and a smile; on a hard part squeezed eyes and a tight mouth
        func bodyLine(_ a: CGPoint, _ b: CGPoint) {
            var p = Path()
            p.move(to: a)
            p.addLine(to: b)
            body.stroke(p, with: .color(inkSolid), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))
        }
        if strain == .hard {
            for ex in [eyeL, eyeR] {
                bodyLine(CGPoint(x: ex - 0.8, y: eyeY - 0.5), CGPoint(x: ex + 0.8, y: eyeY))
                bodyLine(CGPoint(x: ex + 0.8, y: eyeY), CGPoint(x: ex - 0.8, y: eyeY + 0.5))
            }
            bodyLine(CGPoint(x: eyeL + 0.1, y: eyeY + 2.4), CGPoint(x: eyeR - 0.1, y: eyeY + 2.4))
        } else {
            for ex in [eyeL, eyeR] {
                body.fill(Path(ellipseIn: CGRect(x: ex - eyeSize, y: eyeY - eyeSize, width: eyeSize * 2, height: eyeSize * 2)), with: .color(inkSolid))
            }
            let r: CGFloat = strain == .easy ? 1.2 : 0.9
            let centre = CGPoint(x: (eyeL + eyeR) / 2, y: eyeY + 1.3)
            var smile = Path()
            smile.addArc(center: centre, radius: r, startAngle: .degrees(45), endAngle: .degrees(135), clockwise: false)
            body.stroke(smile, with: .color(inkSolid), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))
        }

        // the near arm to the bars (the shoulder moves with the lean and the bob), then the near leg over the frame
        let shoulder = turn(CGPoint(x: shoulderAt.x, y: shoulderAt.y + bob), hip, lean)
        limb([shoulder, bar], base)
        dot(bar, 0.75, white)
        let foot = pedal(0)
        line(crankAt, foot, 0.8, inkSolid)
        limb([hip, knee(hip, foot), foot], base)
        dot(foot, 0.8, inkSolid)

        // sweat flying back off the roof on a hard part
        if strain == .hard, moving, let clock {
            for i in 0..<2 {
                let p = (clock * 1.3 + CGFloat(i) * 0.5).truncatingRemainder(dividingBy: 1)
                dot(CGPoint(x: wallL - 1 - 4 * p, y: wallTop - 1 + 3 * p * p), 0.55, sweat.opacity(base * Double(1 - p)))
            }
        }
    }
}

import SwiftUI

// The course mountain's pure geometry (docs/MOUNTAIN.md; port of Android `CourseGeometry.kt`, which mirrors
// apps/desktop/src/lib/course-render.ts): resampling, smoothing, the ridge's texture, zone colours and light.
// Units are points; nothing here draws.

/// One elevation sample of the course: second and height (0..1).
struct CoursePoint {
    let tS: CGFloat
    let elevation: CGFloat
}

/// A part of the course; [kind] is nil for a saved ride whose parts are not stored.
struct CoursePart {
    let kind: SegmentKind?
    let startS: CGFloat
    let seconds: CGFloat
}

/// What the course is: the core's profile and parts; `totalS` is never below 1.
struct CourseModel {
    let profile: [CoursePoint]
    let parts: [CoursePart]
    let totalS: CGFloat
    /// Changes when the course does: the key of the cached layers.
    let signature: Int

    init(profile points: [ProfilePoint], segments: [RideSegment]?) {
        var at: CGFloat = 0
        var parts: [CoursePart] = []
        for seg in segments ?? [] {
            parts.append(CoursePart(kind: seg.kind, startS: at, seconds: CGFloat(seg.seconds)))
            at += CGFloat(seg.seconds)
        }
        let profile = points.map { CoursePoint(tS: CGFloat($0.tS), elevation: CGFloat($0.elevation)) }
        self.profile = profile
        self.parts = parts
        self.totalS = max(1, profile.last?.tS ?? parts.reduce(0) { $0 + $1.seconds })
        var hasher = Hasher()
        for p in points { hasher.combine(p) }
        for s in segments ?? [] { hasher.combine(s.kind); hasher.combine(s.seconds) }
        self.signature = hasher.finalize()
    }
}

/// Under this height: no ribbon, ticks or pin.
let courseMiniHeight: CGFloat = 72
private let tickStepsS = [60, 120, 300, 600, 900, 1200, 1800]
private let ticksMost = 9
private let ticksMostNarrow = 4
private let narrowWidth: CGFloat = 450
private let summitMax = 3
private let summitProminence: CGFloat = 0.16
private let minSamples = 160
private let maxSamples = 700
private let pxPerSample: CGFloat = 2
private let smoothSigma: CGFloat = 0.0055
private let noiseSeed = 5

func clampf(_ v: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { v < a ? a : (v > b ? b : v) }

func smooth01(_ t: CGFloat) -> CGFloat {
    let u = clampf(t, 0, 1)
    return u * u * (3 - 2 * u)
}

/// A colour as three channels (0..1), so the geometry can mix and dim without SwiftUI.
struct CourseRGB: Equatable {
    var r: CGFloat
    var g: CGFloat
    var b: CGFloat

    init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) { self.r = r; self.g = g; self.b = b }
    init(hex: UInt32) {
        self.init(CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
    }

    func color(_ alpha: CGFloat = 1) -> Color {
        Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b), opacity: Double(alpha))
    }

    static func mix(_ a: CourseRGB, _ b: CourseRGB, _ t: CGFloat) -> CourseRGB {
        CourseRGB(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
    }

    static let white = CourseRGB(1, 1, 1)
    static let slate = CourseRGB(52 / 255, 66 / 255, 118 / 255)
    static let neutral = CourseRGB(hex: 0xB9C6E6)

    /// Past (ridden) colours: desaturated toward slate blue, not toward black or grey.
    var dimmed: CourseRGB {
        let l = 0.3 * r + 0.59 * g + 0.11 * b
        return .mix(.mix(CourseRGB(l, l, l), self, 0.25), .slate, 0.52)
    }
}

/// The zones, fixed: the mountain is a night scene in every theme.
private let zoneRGB: [SegmentKind: CourseRGB] = [
    .warmUp: CourseRGB(hex: 0x5EB1FF), .seatedFlat: CourseRGB(hex: 0x3DDC97), .seatedClimb: CourseRGB(hex: 0xFFC233),
    .standingClimb: CourseRGB(hex: 0xFF8A3D), .jumps: CourseRGB(hex: 0xB983FF), .sprint: CourseRGB(hex: 0xFF4D70),
    .recovery: CourseRGB(hex: 0x2FD6C4), .coolDown: CourseRGB(hex: 0x9AA8FF),
]

extension Optional where Wrapped == SegmentKind {
    var rgb: CourseRGB { self.flatMap { zoneRGB[$0] } ?? .neutral }
}

private func hnoise(_ n: Int, _ seed: Int) -> CGFloat {
    let r = sin(Double(n) * 127.1 + Double(seed) * 311.7) * 43758.5453
    return CGFloat(r - r.rounded(.down))
}

private func vnoise(_ x: CGFloat, _ seed: Int) -> CGFloat {
    let i = x.rounded(.down)
    let f = smooth01(x - i)
    return hnoise(Int(i), seed) * (1 - f) + hnoise(Int(i) + 1, seed) * f
}

func courseFbm(_ x: CGFloat, _ seed: Int) -> CGFloat {
    vnoise(x, seed) * 0.62 + vnoise(x * 2.3 + 11, seed + 3) * 0.28 + vnoise(x * 5.1 + 29, seed + 7) * 0.1
}

func elevationAt(_ points: [CoursePoint], _ t: CGFloat) -> CGFloat {
    for i in 1..<max(1, points.count) {
        let c = points[i]
        if t <= c.tS {
            let a = points[i - 1]
            let span = c.tS - a.tS
            return span <= 0 ? c.elevation : a.elevation + (c.elevation - a.elevation) * (t - a.tS) / span
        }
    }
    return points.last?.elevation ?? 0
}

func partIndexAt(_ parts: [CoursePart], _ t: CGFloat) -> Int {
    for i in parts.indices.reversed() where t >= parts[i].startS { return i }
    return 0
}

/// The first later part of a different kind than the current one: split parts of one kind are not "next".
func nextDifferent(_ parts: [CoursePart], _ current: Int) -> Int {
    let kind = parts.indices.contains(current) ? parts[current].kind : nil
    for i in (current + 1)..<max(current + 1, parts.count) where parts[i].kind != kind { return i }
    return -1
}

private func gaussSmooth(_ raw: [CGFloat], _ sigma: CGFloat) -> [CGFloat] {
    let n = raw.count
    let r = max(1, Int((sigma * 3).rounded(.up)))
    let k = (0...(2 * r)).map { CGFloat(exp(-Double(($0 - r) * ($0 - r)) / Double(2 * sigma * sigma))) }
    return (0..<n).map { i in
        var acc: CGFloat = 0
        var wsum: CGFloat = 0
        for j in -r...r {
            let w = k[j + r]
            acc += raw[min(max(i + j, 0), n - 1)] * w
            wsum += w
        }
        return acc / wsum
    }
}

/// The zone colour at [t]: every boundary is a short smoothstep blend, so washes and ridges show no seams.
private func zoneColourAt(_ parts: [CoursePart], _ t: CGFloat, _ total: CGFloat) -> CourseRGB {
    if parts.isEmpty { return .neutral }
    let p = partIndexAt(parts, t)
    let part = parts[p]
    var c = part.kind.rgb
    let bw = total * 0.006
    let ds = t - part.startS
    let de = part.startS + part.seconds - t
    if ds < bw && p > 0 {
        c = .mix(parts[p - 1].kind.rgb, c, 0.5 + 0.5 * smooth01(ds / bw))
    } else if de < bw && p < parts.count - 1 {
        c = .mix(parts[p + 1].kind.rgb, c, 0.5 + 0.5 * smooth01(de / bw))
    }
    return c
}

/// Local maxima over 6 % of the ride with enough prominence: tallest first, at most three, 12 % apart.
func summitsOf(_ e: [CGFloat]) -> [Int] {
    let m = e.count
    let w = Int((CGFloat(m) * 0.06).rounded())
    var candidates: [Int] = []
    if m > 2 * w {
        for i in w..<(m - w) {
            if (-w...w).contains(where: { e[i + $0] > e[i] }) { continue }
            var minL: CGFloat = 9
            var minR: CGFloat = 9
            var j = 0
            while CGFloat(j) < CGFloat(m) * 0.3 && i - j >= 0 { minL = min(minL, e[i - j]); j += 1 }
            j = 0
            while CGFloat(j) < CGFloat(m) * 0.3 && i + j < m { minR = min(minR, e[i + j]); j += 1 }
            if e[i] - max(minL, minR) > summitProminence { candidates.append(i) }
        }
    }
    candidates.sort { e[$0] > e[$1] }
    var out: [Int] = []
    for c in candidates {
        if out.count >= summitMax { break }
        if out.allSatisfy({ abs(CGFloat($0 - c)) >= CGFloat(m) * 0.12 }) { out.append(c) }
    }
    return out
}

/// Ticks: the smallest step that gives at most 9 labels (4 on a narrow card).
func tickStep(total: CGFloat, width: CGFloat) -> Int {
    let most = width < narrowWidth ? ticksMostNarrow : ticksMost
    return tickStepsS.first { total / CGFloat($0) <= CGFloat(most) } ?? tickStepsS.last!
}

/// Where the plot starts on the left (and ends on the right): room for the rider glyph at both ends.
func plotPad(_ w: CGFloat, _ h: CGFloat) -> CGFloat {
    h >= courseMiniHeight ? clampf(h * 0.1, 18, 40) : clampf(w * 0.012, 8, 16)
}

/// The card's measures and the ridge's samples, with a flat run-out sample at each end.
struct CourseLayout {
    let w: CGFloat
    let h: CGFloat
    let mini: Bool
    let tick: CGFloat
    let band: CGFloat
    let floor: CGFloat
    let yLo: CGFloat
    let yHi: CGFloat
    let r: CGFloat
    let padX: CGFloat
    let m: Int
    let emin: CGFloat
    let emax: CGFloat
    /// x, textured ridge y, smooth ridge y, elevation, zone colour, light.
    let xs: [CGFloat]
    let ys: [CGFloat]
    let ys0: [CGFloat]
    let eh: [CGFloat]
    let zc: [CourseRGB]
    let light: [CGFloat]
    let summits: [Int]
    let peak: Int

    func xOfT(_ t: CGFloat, _ total: CGFloat) -> CGFloat { padX + clampf(t / total, 0, 1) * (w - 2 * padX) }

    /// The textured ridge's y at [x] (linear between samples).
    func ridgeY(_ x: CGFloat) -> CGFloat {
        let cx = clampf(x, 0, w)
        var lo = 0
        var hi = xs.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) >> 1
            if xs[mid] <= cx { lo = mid } else { hi = mid }
        }
        let span = xs[hi] - xs[lo]
        return span <= 0 ? ys[lo] : ys[lo] + (ys[hi] - ys[lo]) * (cx - xs[lo]) / span
    }

    /// The highest (smallest y) ridge point between two x positions.
    func ridgeTop(_ x0: CGFloat, _ x1: CGFloat) -> CGFloat {
        var top = min(ridgeY(x0), ridgeY(x1))
        for i in xs.indices where xs[i] >= x0 && xs[i] <= x1 { top = min(top, ys[i]) }
        return top
    }
}

func layoutCourse(_ model: CourseModel, w: CGFloat, h: CGFloat) -> CourseLayout {
    let mini = h < courseMiniHeight
    let total = model.totalS
    let tick: CGFloat = mini ? 0 : clampf(h * 0.085, 11, 20)
    let band: CGFloat = mini ? 0 : clampf(h * 0.05, 4, 12)
    let floor = h - tick
    let yLo = floor - band - h * 0.045
    let yHi = h * (mini ? 0.12 : (h < 130 ? 0.2 : 0.21))
    let range = yLo - yHi
    let padX = plotPad(w, h)
    let m = min(max(Int((w / pxPerSample).rounded()), minSamples), maxSamples)

    let raw = (0..<m).map { clampf(elevationAt(model.profile, total * CGFloat($0) / CGFloat(m - 1)), 0, 1) }
    let sm = gaussSmooth(raw, CGFloat(m) * smoothSigma)
    // the gaussian shaves the summits, and the peaks are the point: stretch back to the data's own range
    let rlo = raw.min() ?? 0
    let rhi = raw.max() ?? 0
    let slo = sm.min() ?? 0
    let shi = sm.max() ?? 0
    let e = sm.map { shi > slo ? rlo + ($0 - slo) / (shi - slo) * (rhi - rlo) : $0 }

    let amp = clampf(h * 0.011, 0, 3.6)
    let n = m + 2
    var xs = [CGFloat](repeating: 0, count: n)
    var ys = xs, ys0 = xs, eh = xs
    var zc = [CourseRGB](repeating: .neutral, count: n)
    for i in 0..<m {
        let u = CGFloat(i) / CGFloat(m - 1)
        let noise = (courseFbm(u * 60, noiseSeed) - 0.5) * 2 * amp * (0.35 + e[i])
        xs[i + 1] = padX + u * (w - 2 * padX)
        ys0[i + 1] = yLo - e[i] * range
        ys[i + 1] = ys0[i + 1] + noise
        eh[i + 1] = e[i]
        zc[i + 1] = zoneColourAt(model.parts, total * u, total)
    }
    // flat run-outs to the card edges, so the terrain is edge to edge
    xs[0] = 0; ys0[0] = ys0[1]; ys[0] = ys[1]; zc[0] = zc[1]; eh[0] = eh[1]
    xs[n - 1] = w; ys0[n - 1] = ys0[n - 2]; ys[n - 1] = ys[n - 2]; zc[n - 1] = zc[n - 2]; eh[n - 1] = eh[n - 2]

    // light from the left: a ridge rising to the right faces the sun
    let light: [CGFloat] = (0..<n).map { i in
        let a = max(0, i - 2)
        let b = min(n - 1, i + 2)
        let slope = (ys0[b] - ys0[a]) / max(1, xs[b] - xs[a])
        return clampf(-slope * 1.1, -1, 1)
    }
    var peak = 0
    for i in 1..<m where e[i] > e[peak] { peak = i }
    return CourseLayout(
        w: w, h: h, mini: mini, tick: tick, band: band, floor: floor, yLo: yLo, yHi: yHi, r: range, padX: padX, m: m,
        emin: rlo, emax: rhi, xs: xs, ys: ys, ys0: ys0, eh: eh, zc: zc, light: light,
        summits: summitsOf(e).map { $0 + 1 }, peak: peak + 1,
    )
}

/// m:ss
func mmss(_ seconds: CGFloat) -> String {
    let n = max(0, Int(seconds.rounded()))
    return "\(n / 60):" + String(format: "%02d", n % 60)
}

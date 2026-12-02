import SwiftUI

// The course mountain's painter (docs/MOUNTAIN.md; port of Android `CourseRender.kt`). Three expensive images
// (backdrop, ridden, to-ride) are built once per size, course and look (`buildCourseLayers`); a frame is a few
// image draws plus the overlay (`drawCourse`): rider, beacon, trail, pin, ticks. Geometry is in points.

struct LookPreset {
    let ground: [(CGFloat, CourseRGB)]
    /// Alpha of the zone wash at the ridge and at the foot.
    let wash: (CGFloat, CGFloat)
    /// The ridge is a lit rim over the zone colour (alpine, stage) instead of the zone colour itself (ribbon).
    let lightRidge: Bool
    let snow: CGFloat
    let sky: [(CGFloat, CourseRGB)]
    let glow: CourseRGB
    let currentGlow: CGFloat
    let currentRim: CGFloat
}

let courseLookPresets: [CourseLook: LookPreset] = [
    .ribbon: LookPreset(
        ground: [(0, CourseRGB(hex: 0x0A2740)), (0.25, CourseRGB(hex: 0x143F6E)), (0.5, CourseRGB(hex: 0x35409A)),
                 (0.75, CourseRGB(hex: 0x74408F)), (0.92, CourseRGB(hex: 0xB2527F)), (1, CourseRGB(hex: 0xE58A66))],
        wash: (0.16, 0), lightRidge: false, snow: 0.7,
        sky: [(0, CourseRGB(hex: 0x060A1A)), (0.45, CourseRGB(hex: 0x101847)), (0.78, CourseRGB(hex: 0x38285F)), (1, CourseRGB(hex: 0x7D4A78))],
        glow: CourseRGB(hex: 0xFFB48A), currentGlow: 0.34, currentRim: 0.12,
    ),
    .alpine: LookPreset(
        ground: [(0, CourseRGB(hex: 0x0A1322)), (0.5, CourseRGB(hex: 0x1C2B47)), (1, CourseRGB(hex: 0x4A6288))],
        wash: (0.24, 0), lightRidge: true, snow: 1,
        sky: [(0, CourseRGB(hex: 0x06111D)), (0.5, CourseRGB(hex: 0x0F2C47)), (0.82, CourseRGB(hex: 0x265673)), (1, CourseRGB(hex: 0x6C97A6))],
        glow: CourseRGB(hex: 0xBFE6FF), currentGlow: 0.2, currentRim: 0.5,
    ),
    .stage: LookPreset(
        ground: [(0, CourseRGB(hex: 0x080E22)), (1, CourseRGB(hex: 0x1C2754))],
        wash: (0.6, 0.1), lightRidge: true, snow: 0,
        sky: [(0, CourseRGB(hex: 0x060A1A)), (0.5, CourseRGB(hex: 0x111A44)), (0.8, CourseRGB(hex: 0x2C2660)), (1, CourseRGB(hex: 0x6A4678))],
        glow: CourseRGB(hex: 0xFF9FB0), currentGlow: 0.2, currentRim: 0.5,
    ),
]

private let ink = CourseRGB(4 / 255, 6 / 255, 18 / 255)
private let footerColor = Color(.sRGB, red: 7 / 255, green: 10 / 255, blue: 20 / 255, opacity: 0.9)
private let tickText = Color(.sRGB, red: 205 / 255, green: 213 / 255, blue: 230 / 255, opacity: 0.55)
private let pinText = Color(rideHex: 0x06080F)
private let warmWhite = CourseRGB(255 / 255, 244 / 255, 230 / 255)
private let snowLit = CourseRGB(232 / 255, 240 / 255, 255 / 255)
private let snowShade = CourseRGB(128 / 255, 150 / 255, 214 / 255)
private let breathNextRadS: CGFloat = 2.4
private let beaconHz: CGFloat = 1
private let maxImageScale: CGFloat = 3

/// The cached layers of one (size, course, look); rebuilt only when one of them changes.
struct CourseLayers {
    let g: CourseLayout
    let look: CourseLook
    let terrain: Path
    let back: Image
    let dim: Image
    let lit: Image
}

private func gradient(_ stops: [(CGFloat, Color)]) -> Gradient {
    Gradient(stops: stops.sorted { $0.0 < $1.0 }.map { Gradient.Stop(color: $0.1, location: Double($0.0)) })
}

private func vertical(_ stops: [(CGFloat, Color)], _ y0: CGFloat, _ y1: CGFloat) -> GraphicsContext.Shading {
    .linearGradient(gradient(stops), startPoint: CGPoint(x: 0, y: y0), endPoint: CGPoint(x: 0, y: y1 > y0 + 0.5 ? y1 : y0 + 0.5))
}

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path { Path(CGRect(x: x, y: y, width: w, height: h)) }

@MainActor
private func paintImage(size: CGSize, scale: CGFloat, _ paint: @escaping (inout GraphicsContext) -> Void) -> Image {
    let canvas = Canvas { ctx, _ in paint(&ctx) }.frame(width: size.width, height: size.height)
    let renderer = ImageRenderer(content: canvas)
    renderer.scale = scale
    return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "mountain.2")
}

/// Builds the three images; call on the main actor when the size, the course or the look changes.
@MainActor
func buildCourseLayers(_ model: CourseModel, look: CourseLook, size: CGSize, scale: CGFloat) -> CourseLayers {
    let g = layoutCourse(model, w: size.width, h: size.height)
    let d = min(scale, maxImageScale)
    var terrain = Path()
    terrain.move(to: CGPoint(x: 0, y: g.floor))
    for i in g.xs.indices { terrain.addLine(to: CGPoint(x: g.xs[i], y: g.ys[i])) }
    terrain.addLine(to: CGPoint(x: g.w, y: g.floor))
    terrain.closeSubpath()
    let preset = courseLookPresets[look] ?? courseLookPresets[.ribbon]!
    let back = paintImage(size: size, scale: d) { paintBackdrop(&$0, g, preset) }
    let dim = paintImage(size: size, scale: d) { paintTerrain(&$0, g, model, preset, terrain, dim: true, dpr: d) }
    let lit = paintImage(size: size, scale: d) { paintTerrain(&$0, g, model, preset, terrain, dim: false, dpr: d) }
    return CourseLayers(g: g, look: look, terrain: terrain, back: back, dim: dim, lit: lit)
}

private struct FarRange {
    let top: CGFloat
    let seed: Int
    let shift: CGFloat
    let k: CGFloat
    let c: CourseRGB
    let a: CGFloat
}

private func paintBackdrop(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ p: LookPreset) {
    let skyStops = p.sky.map { ($0.0, $0.1.color()) }
    ctx.fill(rect(0, 0, g.w, g.h), with: vertical(skyStops, 0, g.floor))
    if g.mini { return }
    // a few seeded stars (the same sequence on every draw)
    var seed: UInt32 = 7
    func rnd() -> CGFloat {
        seed = seed &* 1_103_515_245 &+ 12_345
        return CGFloat((seed >> 8) & 0xFFFF) / 65536
    }
    for _ in 0..<Int((g.w / 14).rounded()) {
        let sx = rnd() * g.w
        let sy = rnd() * g.floor * 0.5
        let sr = 0.4 + rnd() * (g.h > 200 ? 0.9 : 0.5)
        let alpha = 0.18 + rnd() * 0.4
        ctx.fill(Path(ellipseIn: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2)), with: .color(.white.opacity(Double(alpha))))
    }
    // the glow behind the highest summit
    let px = g.xs[g.peak]
    let py = g.ys[g.peak] + g.r * 0.15
    let gr = max(g.r * 1.1, g.w * 0.12)
    ctx.fill(
        rect(0, 0, g.w, g.h),
        with: .radialGradient(
            gradient([(0, p.glow.color(0.34)), (0.45, p.glow.color(0.1)), (1, p.glow.color(0))]),
            center: CGPoint(x: px, y: py), startRadius: 0, endRadius: gr,
        ),
    )
    // two far ranges, hazier with distance, shaped from the same course so they rhyme with it
    let haze = p.sky.last!.1
    let e = Array(g.eh[1...g.m])
    let ranges = [
        FarRange(top: 0.04, seed: 21, shift: 0.31, k: 0.55, c: CourseRGB(86 / 255, 96 / 255, 160 / 255), a: 0.42),
        FarRange(top: 0.2, seed: 33, shift: 0.62, k: 0.5, c: CourseRGB(52 / 255, 64 / 255, 130 / 255), a: 0.62),
    ]
    for (li, l) in ranges.enumerated() {
        let topY = g.yHi + l.top * g.r
        let steps = Int((g.w / 3).rounded())
        var path = Path()
        path.move(to: CGPoint(x: 0, y: g.floor))
        for i in 0...steps {
            let u = CGFloat(i) / CGFloat(steps)
            // mirrored where it would wrap, so the range has no cliff
            let wv = (u * 0.85 + l.shift).truncatingRemainder(dividingBy: 2)
            let idx = Int(((wv > 1 ? 2 - wv : wv) * CGFloat(g.m - 1)).rounded())
            let pe = e[min(max(idx, 0), g.m - 1)]
            let v = clampf(l.k * pe + (1 - l.k) * courseFbm(u * 6 + l.shift * 9, l.seed) * 1.25, 0, 1)
            path.addLine(to: CGPoint(x: u * g.w, y: g.floor - (0.28 + 0.72 * v) * (g.floor - topY)))
        }
        path.addLine(to: CGPoint(x: g.w, y: g.floor))
        path.closeSubpath()
        ctx.fill(path, with: vertical([(0, l.c.color(l.a)), (1, CourseRGB.mix(l.c, haze, 0.7).color(l.a * 0.6))], topY, g.floor))
        ctx.stroke(path, with: .color(CourseRGB.mix(l.c, .white, 0.45).color(0.16 + CGFloat(li) * 0.06)), lineWidth: 1)
        let mistTop = g.floor - g.r * 0.6
        ctx.fill(rect(0, mistTop, g.w, g.r * 0.6), with: vertical([(0, haze.color(0)), (1, haze.color(0.32))], mistTop, g.floor))
    }
}

/// The near terrain; [dim] is the "already ridden" version.
private func paintTerrain(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ model: CourseModel, _ p: LookPreset, _ terrain: Path, dim: Bool, dpr: CGFloat) {
    let n = g.xs.count
    func c(_ col: CourseRGB) -> CourseRGB { dim ? col.dimmed : col }
    // strips snap to whole device pixels, so neighbours never overlap (no hairline seams) or leave gaps
    func colX(_ i: Int) -> CGFloat { (g.xs[i] * dpr).rounded(.down) / dpr }
    var inside = ctx
    inside.clip(to: terrain)
    // 1) ground, by elevation: cool at the foot, warm on the summits (ribbon) or a calm slate
    let span = g.floor - g.yHi
    var stops: [(CGFloat, Color)] = []
    for k in p.ground.indices.reversed() {
        let (e, col) = p.ground[k]
        stops.append((clampf((g.yLo - e * g.r - g.yHi) / span, 0, 1), c(col).color()))
    }
    stops.append((1, c(p.ground[0].1).color()))
    inside.fill(rect(0, 0, g.w, g.floor), with: vertical(stops, g.yHi, g.floor))
    // 2) the zone washes the slope, strongest at the ridge and fading to the foot
    if p.wash.0 > 0 {
        for i in 0..<(n - 1) {
            let x0 = colX(i), x1 = colX(i + 1)
            if x1 <= x0 { continue }
            let y = g.ys0[i]
            let col = c(g.zc[i])
            inside.fill(
                rect(x0, y - 5, x1 - x0, g.floor - y + 5),
                with: vertical([(0, col.color(p.wash.0 * (dim ? 0.8 : 1))), (1, col.color(p.wash.1))], y, g.floor),
            )
        }
    }
    // 3) sun from the left: slopes that rise to the right catch light, the others sink
    for i in 0..<(n - 1) {
        let x0 = colX(i), x1 = colX(i + 1)
        if x1 <= x0 { continue }
        let l = g.light[i]
        let y = g.ys0[i]
        let depth = (g.floor - y) * 0.62
        let top = l >= 0 ? warmWhite.color(0.2 * l * (dim ? 0.45 : 1)) : ink.color(0.34 * -l)
        let bottom = l >= 0 ? warmWhite.color(0) : ink.color(0)
        inside.fill(rect(x0, y - 5, x1 - x0, depth + 5), with: vertical([(0, top), (1, bottom)], y, y + depth))
    }
    // 4) snow on the high ground (above 80 % of the ride's own elevation range)
    if p.snow > 0 && g.emax > 0.7 {
        let th = g.emin + (g.emax - g.emin) * 0.8
        for i in 0..<(n - 1) {
            let eh = g.eh[i]
            if eh <= th { continue }
            let depth = (eh - th) / (g.emax - th) * g.r * 0.3 + (courseFbm(CGFloat(i) * 0.06, 9) - 0.4) * g.r * 0.08
            let x0 = colX(i), x1 = colX(i + 1)
            if depth < 1 || x1 <= x0 { continue }
            let sc = CourseRGB.mix(snowLit, snowShade, clampf(0.5 - g.light[i] * 0.5, 0, 1))
            let sa = p.snow * (dim ? 0.3 : 1)
            inside.fill(
                rect(x0, g.ys0[i] - 5, x1 - x0, depth + 5),
                with: vertical([(0, sc.color(0.95 * sa)), (0.6, sc.color(0.5 * sa)), (1, sc.color(0))], g.ys0[i], g.ys0[i] + depth),
            )
        }
    }
    // 5) the ridge: a dark under-line for contrast, then the zone colour (ribbon) or a lit rim (alpine, stage)
    let rw = clampf(g.h * 0.016, 2, 5)
    var line = Path()
    line.move(to: CGPoint(x: g.xs[0], y: g.ys[0]))
    for q in 1..<n { line.addLine(to: CGPoint(x: g.xs[q], y: g.ys[q])) }
    ctx.stroke(
        line, with: .color(ink.color(p.lightRidge ? 0.35 : 0.55)),
        style: StrokeStyle(lineWidth: rw + (p.lightRidge ? 3 : 2.6), lineCap: .round, lineJoin: .round),
    )
    for i in 0..<(n - 1) {
        let zc = c(g.zc[i])
        let col = p.lightRidge
            ? CourseRGB.mix(zc, .white, dim ? 0.25 : 0.55).color(dim ? 0.8 : 0.95)
            : zc.color(dim ? 0.8 : 1)
        let width = p.lightRidge ? max(1.2, rw * 0.55) : rw
        var seg = Path()
        seg.move(to: CGPoint(x: g.xs[i], y: g.ys[i]))
        seg.addLine(to: CGPoint(x: g.xs[i + 1], y: g.ys[i + 1]))
        ctx.stroke(seg, with: .color(col), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
    if g.mini { return }
    // the tick strip is a calm footer, not sky
    ctx.fill(rect(0, g.floor, g.w, g.h - g.floor), with: .color(footerColor))
    // 6) the base ribbon: one capsule per part, hard-edged so the zones stay countable
    let by = g.floor - g.band
    let bh = g.band - 1
    ctx.fill(rect(0, by - 1, g.w, g.band + 1), with: .color(.white.opacity(0.05)))
    for part in model.parts {
        let bx0 = g.xOfT(part.startS, model.totalS) + 1
        let bx1 = g.xOfT(part.startS + part.seconds, model.totalS) - 1
        if bx1 - bx0 < 1 { continue }
        let radius = min(bh / 2, (bx1 - bx0) / 2)
        ctx.fill(
            Path(roundedRect: CGRect(x: bx0, y: by, width: bx1 - bx0, height: bh), cornerRadius: radius),
            with: .color(c(part.kind.rgb).color(dim ? 0.85 : 1)),
        )
    }
}

/// What changes from frame to frame (the course, the size and the look are in `CourseLayers`).
struct CourseScene {
    /// Seconds ridden: before it the terrain is dimmed. Nil = nothing ridden (all lit); at the end = all dim.
    var ridden: CGFloat?
    /// The current part, whose slope glows.
    var current: Int?
    /// The next different part: a dashed ridge and a pin with `pinText`.
    var pinPart: Int?
    var pinText: String
    var summits: Bool
    /// Animation clock in seconds; nil = calm: steady dot with a static double ring, halo at its middle value.
    var clock: CGFloat?
    /// The rider's drawing on the ridge (a thumbnail always gets the dot).
    var rider: CourseRider
    /// The climbs' resistance steps, drawn as tags on the ridge; empty draws none.
    var hotPoints: [HotPoint]
    /// The ride is paused: the rider glyph dims.
    var paused: Bool
}

private func strokeRidge(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ xa: CGFloat, _ xb: CGFloat, shading: GraphicsContext.Shading, width: CGFloat, dash: [CGFloat] = []) {
    var started = false
    var path = Path()
    for i in g.xs.indices {
        if g.xs[i] < xa - 1 || g.xs[i] > xb + 1 { continue }
        if !started {
            path.move(to: CGPoint(x: xa, y: g.ridgeY(xa)))
            started = true
        }
        path.addLine(to: CGPoint(x: g.xs[i], y: g.ys[i]))
    }
    if !started { return }
    path.addLine(to: CGPoint(x: xb, y: g.ridgeY(xb)))
    ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
}

private func label(_ ctx: GraphicsContext, _ text: String, _ size: CGFloat, _ weight: Font.Weight) -> GraphicsContext.ResolvedText {
    ctx.resolve(Text(text).font(.system(size: size, weight: weight)))
}

private func measured(_ resolved: GraphicsContext.ResolvedText) -> CGSize {
    resolved.measure(in: CGSize(width: 10_000, height: 1_000))
}

/// One frame: the layers and the overlay, in the coordinates of [layers] scaled to the canvas [size].
func drawCourse(_ canvas: inout GraphicsContext, size: CGSize, layers: CourseLayers, model: CourseModel, scene: CourseScene) {
    let g = layers.g
    var ctx = canvas
    ctx.scaleBy(x: size.width / g.w, y: size.height / g.h)
    let preset = courseLookPresets[layers.look] ?? courseLookPresets[.ribbon]!
    let total = model.totalS
    let full = CGRect(x: 0, y: 0, width: g.w, height: g.h)
    ctx.draw(layers.back, in: full)

    let ridden = scene.ridden.map { clampf($0, 0, total) } ?? 0
    let xr = g.xOfT(ridden, total)
    if let at = scene.ridden, at >= total {
        ctx.draw(layers.dim, in: full)
    } else if scene.ridden == nil || scene.ridden! <= 0 {
        ctx.draw(layers.lit, in: full)
    } else {
        ctx.draw(layers.dim, in: full)
        // the lit (still to ride) terrain, with a soft edge at the rider
        let fadeW = clampf(g.w * 0.02, 10, 34)
        let x0 = xr - fadeW * 0.25
        let x1 = xr + fadeW
        ctx.drawLayer { layer in
            layer.clip(to: rect(x1, 0, max(0, g.w - x1), g.h))
            layer.draw(layers.lit, in: full)
        }
        ctx.drawLayer { layer in
            layer.clip(to: rect(x0, 0, x1 - x0, g.h))
            layer.draw(layers.lit, in: full)
            layer.blendMode = .destinationIn
            layer.fill(
                rect(x0, 0, x1 - x0, g.h),
                with: .linearGradient(Gradient(colors: [.clear, .black]), startPoint: CGPoint(x: x0, y: 0), endPoint: CGPoint(x: x1, y: 0)),
            )
        }
    }
    drawOverlay(&ctx, layers, model, scene, preset, xr)
}

private func drawOverlay(_ ctx: inout GraphicsContext, _ layers: CourseLayers, _ model: CourseModel, _ scene: CourseScene, _ preset: LookPreset, _ xr: CGFloat) {
    let g = layers.g
    let total = model.totalS
    let parts = model.parts
    let h = g.h
    let clock = scene.clock
    let live = scene.current != nil
    let rw = clampf(h * 0.016, 2, 5)
    let glowPart = scene.current.flatMap { parts.indices.contains($0) ? parts[$0] : nil }

    // the current part: its slope glows in its own colour, and its stretch of ridge is thicker
    if let part = glowPart {
        let zc = part.kind.rgb
        let px0 = g.xOfT(part.startS, total)
        let px1 = g.xOfT(part.startS + part.seconds, total)
        var inside = ctx
        inside.clip(to: layers.terrain)
        inside.fill(
            rect(px0, 0, px1 - px0, g.floor),
            with: vertical([(0, zc.color(preset.currentGlow)), (1, zc.color(0))], g.yHi, g.floor),
        )
        strokeRidge(&ctx, g, px0, px1, shading: .color(zc.color(0.28)), width: rw * 3)
        strokeRidge(
            &ctx, g, px0, px1, shading: .color(CourseRGB.mix(zc, .white, preset.currentRim).color()),
            width: preset.lightRidge ? max(1.4, rw * 0.7) : rw,
        )
    }

    // the trail: a bright thread along the ridge that fades out behind the rider
    let trailW = min(xr, g.w * 0.28)
    if live && trailW > 4 {
        strokeRidge(
            &ctx, g, xr - trailW, xr,
            shading: .linearGradient(
                Gradient(colors: [.white.opacity(0), .white.opacity(0.95)]),
                startPoint: CGPoint(x: xr - trailW, y: 0), endPoint: CGPoint(x: xr, y: 0),
            ),
            width: max(1.4, h * 0.009),
        )
    }

    // the next different part: dashed bright ridge over it, a pin with the name and the countdown
    var pinBox: CGRect?
    if let index = scene.pinPart, parts.indices.contains(index), !g.mini {
        let next = parts[index]
        let nc = next.kind.rgb
        let nx0 = g.xOfT(next.startS, total)
        let nx1 = g.xOfT(next.startS + next.seconds, total)
        let pulse: CGFloat = clock.map { 0.5 + 0.5 * sin($0 * breathNextRadS) } ?? 0.6
        let dash = [clampf(h * 0.035, 5, 10), clampf(h * 0.025, 4, 7)]
        strokeRidge(&ctx, g, nx0, nx1, shading: .color(nc.color(0.25 + 0.2 * pulse)), width: rw * 3, dash: dash)
        strokeRidge(&ctx, g, nx0, nx1, shading: .color(CourseRGB.mix(nc, .white, 0.2).color()), width: max(1.6, rw * 0.8), dash: dash)
        let fs = clampf(h * 0.058, 10, 19)
        let ph = fs * 1.7
        let stem = clampf(h * 0.05, 5, 14)
        var text = label(ctx, scene.pinText, fs, .bold)
        text.shading = .color(pinText)
        let tsize = measured(text)
        let pw = tsize.width + fs * 1.5
        let ry = g.ridgeY(nx0)
        let pxl = clampf(nx0 - fs * 0.75, 3, max(3, g.w - pw - 3))
        // lift the pin above every ridge point under it, so it never hides the climb it names
        var hiY = ry
        var qx = pxl
        while qx <= pxl + pw {
            hiY = min(hiY, g.ridgeY(qx))
            qx += 4
        }
        let py0 = max(2, hiY - stem * 0.6 - ph)
        var stemPath = Path()
        stemPath.move(to: CGPoint(x: nx0, y: ry))
        stemPath.addLine(to: CGPoint(x: nx0, y: py0 + ph))
        ctx.stroke(stemPath, with: .color(nc.color(0.9)), lineWidth: 1.4)
        ctx.fill(Path(roundedRect: CGRect(x: pxl - 2, y: py0 - 2, width: pw + 4, height: ph + 4), cornerRadius: ph / 2 + 2), with: .color(nc.color(0.3)))
        ctx.fill(Path(roundedRect: CGRect(x: pxl, y: py0, width: pw, height: ph), cornerRadius: ph / 2), with: .color(nc.color()))
        pinBox = CGRect(x: pxl, y: py0, width: pw, height: ph)
        ctx.draw(text, at: CGPoint(x: pxl + fs * 0.75, y: py0 + ph / 2), anchor: .leading)
        let dotR = max(2.2, rw * 0.9)
        ctx.fill(Path(ellipseIn: CGRect(x: nx0 - dotR, y: ry - dotR, width: dotR * 2, height: dotR * 2)), with: .color(nc.color()))
    }

    // summit labels (a setting): a small triangle and the time, only when there is width
    if scene.summits && g.w >= 500 && !g.mini {
        let size = clampf(h * 0.05, 10, 14)
        for s in g.summits {
            let sx = g.xs[s]
            let sy = g.ys[s]
            let nearRider = live && abs(sx - xr) < 34
            let nearTag = scene.hotPoints.contains { abs(sx - g.xOfT(CGFloat($0.tS), total)) < tagClear }
            let underPin = pinBox.map { sx + 20 > $0.minX && sx - 20 < $0.maxX && sy - 28 < $0.maxY } ?? false
            if nearRider || underPin || nearTag { continue }
            let col: Color = (scene.ridden != nil && sx < xr)
                ? Color(.sRGB, red: 190 / 255, green: 200 / 255, blue: 225 / 255, opacity: 0.5)
                : .white.opacity(0.9)
            var tri = Path()
            tri.move(to: CGPoint(x: sx, y: sy - 5))
            tri.addLine(to: CGPoint(x: sx - 3.5, y: sy - 11))
            tri.addLine(to: CGPoint(x: sx + 3.5, y: sy - 11))
            tri.closeSubpath()
            ctx.fill(tri, with: .color(col))
            var text = label(ctx, mmss(CGFloat(s - 1) / CGFloat(g.m - 1) * total), size, .semibold)
            text.shading = .color(col)
            ctx.draw(text, at: CGPoint(x: sx, y: sy - 15), anchor: .bottom)
        }
    }

    if !g.mini { drawHotPoints(&ctx, g, model, scene) }
    if live { drawRider(&ctx, g, xr, glowPart?.kind, clock, scene.rider, paused: scene.paused) }
    if !g.mini { drawTicks(&ctx, g, model) }
}

private func drawTicks(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ model: CourseModel) {
    let total = model.totalS
    let step = tickStep(total: total, width: g.w)
    let size = clampf(g.h * 0.05, 9, 14)
    let midY = g.floor + g.tick / 2
    func draw(_ text: String, x: CGFloat, anchor: UnitPoint) {
        var resolved = label(ctx, text, size, .semibold)
        resolved.shading = .color(tickText)
        ctx.draw(resolved, at: CGPoint(x: x, y: midY), anchor: anchor)
    }
    var t = 0
    while CGFloat(t) < total {
        if !(t > 0 && total - CGFloat(t) < CGFloat(step) * 0.5) {
            draw(mmss(CGFloat(t)), x: t == 0 ? g.padX : g.xOfT(CGFloat(t), total), anchor: t == 0 ? .leading : .center)
        }
        t += step
    }
    draw(mmss(total), x: g.w - g.padX, anchor: .trailing)
}

private let riderSlopeSpan: CGFloat = 9
private let riderMaxTilt: CGFloat = 0.6
private let riderOutlineAlpha: CGFloat = 0.55
private let riderPausedAlpha: CGFloat = 0.6
private let glyphUnits: CGFloat = 24
private let riderAnchorX: CGFloat = 5
private let riderHeightPerDot: CGFloat = 2.4
/// HomeFito's height = this x the dot's radius (taller than the bike: his face has to read).
private let homefitoScale: CGFloat = 6

/// The "you are here" marker: a still halo, a hairline down to the ribbon, the rider on the ridge, the dot and its beacon.
private func drawRider(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ xr: CGFloat, _ kind: SegmentKind?, _ clock: CGFloat?, _ rider: CourseRider, paused: Bool) {
    let zc = kind.rgb
    let yr = g.ridgeY(xr)
    let h = g.h
    let dr = clampf(h * 0.035, 4, 9)
    let hr = clampf(h * 0.13, 12, 36)
    let c = CGPoint(x: xr, y: yr)
    func circle(_ center: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)) }
    if !g.mini {
        var hair = Path()
        hair.move(to: CGPoint(x: xr, y: yr + dr))
        hair.addLine(to: CGPoint(x: xr, y: g.floor - g.band))
        ctx.stroke(hair, with: .color(zc.color(0.55)), lineWidth: 1)
    }
    ctx.fill(
        circle(c, hr),
        with: .radialGradient(
            Gradient(stops: [
                .init(color: zc.color(0.7), location: 0), .init(color: zc.color(0.22), location: 0.4), .init(color: zc.color(0), location: 1),
            ]),
            center: c, startRadius: 0, endRadius: hr,
        ),
    )
    let blink: CGFloat
    let ringWidth = max(1.5, 0.3 * dr)
    if let clock {
        let p = (clock * beaconHz).truncatingRemainder(dividingBy: 1)
        // the beacon: a ring expanding from the dot, fading as it goes
        let reach = clampf(h * 0.15, 14, 40)
        let a = 0.85 * (1 - p) * sqrt(1 - p)
        ctx.stroke(circle(c, dr + (reach - dr) * p), with: .color(zc.color(a)), lineWidth: ringWidth)
        blink = 0.775 + 0.225 * cos(2 * .pi * p)
    } else {
        ctx.stroke(circle(c, dr * 2), with: .color(zc.color(0.55)), lineWidth: ringWidth)
        ctx.stroke(circle(c, dr * 3.2), with: .color(zc.color(0.28)), lineWidth: ringWidth)
        blink = 1
    }
    // the rider sits on the ridge just ahead of the dot; a thumbnail or "Dot" keeps the dot alone
    if !g.mini && rider != .dot {
        let ang = clampf(
            atan2(g.ridgeY(xr + riderSlopeSpan) - g.ridgeY(xr - riderSlopeSpan), 2 * riderSlopeSpan),
            -riderMaxTilt, riderMaxTilt,
        )
        if rider == .homefito {
            var rc = ctx
            let k = homefitoScale * dr / homefitoHeight
            rc.translateBy(x: xr, y: yr - dr)
            rc.rotate(by: .radians(Double(ang)))
            rc.scaleBy(x: k, y: k)
            rc.translateBy(x: -homefitoRearX, y: 0)
            rc.drawHomefito(zone: zc.color(), ink: ink.color(), strain: kind.strain, clock: clock, paused: paused)
        } else {
            drawRiderGlyph(&ctx, xr, yr - dr, dr, ang, zc, paused ? riderPausedAlpha : 1)
        }
    }
    ctx.fill(circle(c, dr + 0.75), with: .color(ink.color(0.55 * blink)))
    ctx.fill(circle(c, dr), with: .color(zc.color(blink)))
    ctx.fill(circle(c, dr * 0.5), with: .color(.white.opacity(Double(blink))))
}

// Box 0..24, rider faces right, one path, non-zero fill; rear wheel (5, 24) is the anchor.
private let riderPathData = "M0 19a5 5 0 1 0 10 0a5 5 0 1 0 -10 0ZM1.1 19a3.9 3.9 0 1 1 7.8 0a3.9 3.9 0 1 1 -7.8 0ZM14 19a5 5 0 1 0 10 0a5 5 0 1 0 -10 0ZM15.1 19a3.9 3.9 0 1 1 7.8 0a3.9 3.9 0 1 1 -7.8 0ZM5.5 19.24L9.5 10.84L8.5 10.36L4.5 18.76ZM4.98 19.55L10.98 19.75L11.02 18.65L5.02 18.45ZM8.46 10.72L10.46 19.32L11.54 19.08L9.54 10.48ZM9.02 11.2L16.62 11L16.58 9.8L8.98 10ZM11.55 19.55L17.15 10.75L16.05 10.05L10.45 18.85ZM16.02 10.56L18.42 19.16L19.58 18.84L17.18 10.24ZM7.6 10.1L11.4 10.1L11.4 8.9L7.6 8.9ZM10.32 9.42L15.32 5.92L13.88 3.88L8.88 7.38ZM14.01 5.28L17.01 9.98L18.19 9.22L15.19 4.52ZM8.83 9.11L13.23 13.91L14.77 12.49L10.37 7.69ZM13.18 12.96L11.38 19.16L13.02 19.64L14.82 13.44ZM17.06 10.78L18.06 9.58L17.14 8.82L16.14 10.02ZM8.2 8.4a1.4 1.4 0 1 0 2.8 0a1.4 1.4 0 1 0 -2.8 0ZM13 13.2a1 1 0 1 0 2 0a1 1 0 1 0 -2 0ZM13.3 4.9a1.3 1.3 0 1 0 2.6 0a1.3 1.3 0 1 0 -2.6 0ZM16.7 9.3a0.9 0.9 0 1 0 1.8 0a0.9 0.9 0 1 0 -1.8 0ZM14.8 2.5a2.1 2.1 0 1 0 4.2 0a2.1 2.1 0 1 0 -4.2 0Z"
private let riderPath = Path(svg: riderPathData)

// The hot-point tag: unit box 16 x 14, tip at (8, 14).
private let tagPathData = "M3.5 0H12.5A3.5 3.5 0 0 1 16 3.5V7.5A3.5 3.5 0 0 1 12.5 11H10L8 14L6 11H3.5A3.5 3.5 0 0 1 0 7.5V3.5A3.5 3.5 0 0 1 3.5 0Z"
private let tagPath = Path(svg: tagPathData)

/// The shared rider silhouette (the desktop and the TV draw the same path): rear-wheel contact point at (px, py),
/// height 2.4 x [dr], rotated by [ang] to the slope, the zone colour with a 1 pt ink outline.
private func drawRiderGlyph(_ ctx: inout GraphicsContext, _ px: CGFloat, _ py: CGFloat, _ dr: CGFloat, _ ang: CGFloat, _ col: CourseRGB, _ alpha: CGFloat) {
    let k = riderHeightPerDot * dr / glyphUnits
    var c = ctx
    c.translateBy(x: px, y: py)
    c.rotate(by: .radians(Double(ang)))
    c.scaleBy(x: k, y: k)
    c.translateBy(x: -riderAnchorX, y: -glyphUnits)
    c.fill(riderPath, with: .color(col.color(alpha)), style: FillStyle())
    c.stroke(riderPath, with: .color(ink.color(riderOutlineAlpha * alpha)), style: StrokeStyle(lineWidth: 1 / k, lineJoin: .round))
}

private let tagW: CGFloat = 16
private let tagH: CGFloat = 14
private let tagTipX: CGFloat = 8
private let tagLift: CGFloat = 3
private let tagScaleMin: CGFloat = 1.25
private let tagScaleMax: CGFloat = 1.7
private let tagActiveScale: CGFloat = 1.15
private let tagGlowRadius: CGFloat = 1.6
private let tagUpcomingAlpha: CGFloat = 0.92
private let tagPassedAlpha: CGFloat = 0.8
private let tagClear: CGFloat = 22
private let tagLabel = "+1"
private let tagLabelUnits: CGFloat = 7
private let tagLabelY: CGFloat = 5.5

/// A tag per resistance step on the ridge: upcoming, the active one (glowing, a little bigger) and passed (dimmed).
private func drawHotPoints(_ ctx: inout GraphicsContext, _ g: CourseLayout, _ model: CourseModel, _ scene: CourseScene) {
    if scene.hotPoints.isEmpty { return }
    let total = model.totalS
    let base = clampf(g.h * 0.085, tagScaleMin, tagScaleMax)
    // the active step is the last one the rider has passed
    let active = scene.ridden.map { ridden in scene.hotPoints.lastIndex { CGFloat($0.tS) <= ridden } ?? -1 } ?? -1
    for (i, point) in scene.hotPoints.enumerated() {
        let x = g.xOfT(CGFloat(point.tS), total)
        let part = model.parts.isEmpty ? nil : model.parts[partIndexAt(model.parts, CGFloat(point.tS))].kind
        let zc = part.rgb
        let passed = scene.ridden != nil && i < active
        let on = i == active
        let k = base * (on ? tagActiveScale : 1)
        let tipY = g.ridgeY(x) - tagLift
        let left = x - tagTipX * k
        let top = tipY - tagH * k
        if on {
            let r = tagW * k * tagGlowRadius
            let centre = CGPoint(x: x, y: top + tagH * k / 2)
            ctx.fill(
                Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: r * 2, height: r * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: zc.color(0.7), location: 0), .init(color: zc.color(0.22), location: 0.4), .init(color: zc.color(0), location: 1),
                    ]),
                    center: centre, startRadius: 0, endRadius: r,
                ),
            )
        }
        let fill = passed ? zc.dimmed.color(tagPassedAlpha) : zc.color(tagUpcomingAlpha)
        var c = ctx
        c.translateBy(x: left, y: top)
        c.scaleBy(x: k, y: k)
        c.fill(tagPath, with: .color(fill))
        c.stroke(tagPath, with: .color(ink.color(riderOutlineAlpha)), style: StrokeStyle(lineWidth: 1 / k, lineJoin: .round))
        // each step is one more turn of resistance: the label is the literal "+1"
        var text = label(ctx, tagLabel, tagLabelUnits * k, .heavy)
        text.shading = .color(ink.color())
        ctx.draw(text, at: CGPoint(x: x, y: top + tagLabelY * k), anchor: .center)
    }
}

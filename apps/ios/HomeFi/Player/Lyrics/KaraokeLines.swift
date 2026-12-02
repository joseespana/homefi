import SwiftUI

// Timing and drawing of karaoke lines, shared by the player's lyrics view and the ride (no touch
// handling lives here).

/// A break longer than this between two lines shows the notes and a countdown in karaoke.
private let karaokeGapMs: Int64 = 4_000
/// A position report this far from the per-frame estimate moves the estimate (a seek, a stall).
private let karaokeResyncMs = 150.0

/// Where the song is for the lyrics, moved every frame while it plays: the player only reports its
/// position a few times a second. A plain class read inside a `TimelineView`; it keeps no observed state.
final class LyricsClock {
    private var anchorPosition = 0.0
    private var anchorTime: TimeInterval = -1
    private var lastSample = -1.0

    /// The song's position in ms at `now` (a `TimelineView` date), from the last report `sample`.
    func estimate(now: TimeInterval, sample: Double, playing: Bool) -> Double {
        guard playing else {
            anchorTime = -1
            lastSample = sample
            return sample
        }
        if anchorTime < 0 {
            anchorPosition = sample
            anchorTime = now
            lastSample = sample
        }
        var estimate = anchorPosition + (now - anchorTime) * 1000
        if sample != lastSample {
            lastSample = sample
            if abs(sample - estimate) > karaokeResyncMs {
                anchorPosition = sample
                anchorTime = now
                estimate = sample
            }
        }
        return estimate
    }
}

/// What karaoke shows at a moment: the line sung big (`line`, -1 during a break), the one before faint
/// above, the one after small below, and when a break ends (`gapUntil`).
struct KaraokeFrame: Equatable {
    let line: Int
    let previous: Int
    let next: Int
    var gapUntil: Int64?

    /// Changes when the picture has to be swapped (not on every frame of the same line).
    var key: String { "\(line)/\(gapUntil ?? -1)" }

    static func at(_ t: Int64, in l: Lyrics) -> KaraokeFrame {
        let i = l.lineAt(t)
        if i >= 0, !l.lines[i].isBlank {
            let next = l.nextSung(after: i)
            let end = l.endOf(i)
            // sung, and a long instrumental follows
            if t > end, next >= 0, l.timeOf(next) - end > karaokeGapMs {
                return KaraokeFrame(line: -1, previous: i, next: next, gapUntil: l.timeOf(next))
            }
            return KaraokeFrame(line: i, previous: l.previousSung(before: i), next: next)
        }
        let next = l.nextSung(after: i)
        if next < 0 { return KaraokeFrame(line: -1, previous: l.previousSung(before: l.lines.count), next: -1) } // over
        // before the first line, or a long break marked with an empty line
        if i < 0 || l.timeOf(next) - l.timeOf(i) > karaokeGapMs {
            return KaraokeFrame(line: -1, previous: l.previousSung(before: next), next: next, gapUntil: l.timeOf(next))
        }
        // a short break: the next line waits, still unfilled
        return KaraokeFrame(line: next, previous: l.previousSung(before: next), next: l.nextSung(after: next))
    }

    /// How much of line `index` has been sung at `t`, 0...1.
    static func progress(_ l: Lyrics, line index: Int, at t: Int64) -> Double {
        let start = l.timeOf(index)
        if t <= start { return 0 }
        let end = l.endOf(index)
        return min(max(Double(t - start) / Double(max(end - start, 1)), 0), 1)
    }
}

/// The karaoke lines for the song at `positionMs`: the one before faint above, the one being sung big
/// (filling with the accent as it goes) or the break's countdown, the next one small below.
/// Reusable on any screen: give it the player's position (it smooths it per frame) and the palette.
struct KaraokeLinesView: View {
    let lyrics: Lyrics
    let positionMs: Double
    let isPlaying: Bool
    /// > 0 shows the lyrics later.
    var offsetMs = 0
    var palette: LyricsPalette
    var size: LyricsSize = .medium
    /// Scales the text down on a short screen.
    var scale: CGFloat = 1
    /// Reports whether a line is being sung right now (for the mascot).
    var onSinging: ((Bool) -> Void)?

    @State private var clock = LyricsClock()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isPlaying)) { timeline in
            let t = Int64(clock.estimate(now: timeline.date.timeIntervalSinceReferenceDate, sample: positionMs, playing: isPlaying)) - Int64(offsetMs)
            let frame = KaraokeFrame.at(t, in: lyrics)
            VStack(spacing: 16) {
                if frame.previous >= 0 {
                    Text(lyrics.lines[frame.previous].text)
                        .font(.system(size: size.companion * scale, weight: .medium))
                        .foregroundStyle(palette.dim.opacity(0.6))
                        .multilineTextAlignment(.center).lineLimit(2)
                }
                if frame.line >= 0 {
                    SungLine(text: lyrics.lines[frame.line].text, fontSize: size.karaoke * scale, palette: palette,
                             progress: KaraokeFrame.progress(lyrics, line: frame.line, at: t))
                } else {
                    BreakCountdown(until: frame.gapUntil, time: t, fontSize: size.karaoke * scale, palette: palette)
                }
                if frame.next >= 0, frame.next != frame.line {
                    Text(lyrics.lines[frame.next].text)
                        .font(.system(size: size.companion * scale, weight: .medium))
                        .foregroundStyle(palette.dim)
                        .multilineTextAlignment(.center).lineLimit(2)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(frame.key)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 14)))
            .animation(.easeOut(duration: 0.3), value: frame.key)
            .onChange(of: frame.line >= 0 && isPlaying, initial: true) { _, singing in onSinging?(singing) }
        }
    }
}

/// "♪ ♪ ♪" during a break, three dots going out one per second before the singing comes back.
private struct BreakCountdown: View {
    let until: Int64?
    let time: Int64
    let fontSize: CGFloat
    let palette: LyricsPalette

    var body: some View {
        let dots = until.map { min(max(Int(ceil(Double($0 - time) / 1000)), 0), 3) } ?? 0
        VStack(spacing: 12) {
            Text("♪ ♪ ♪", tableName: "Player")
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(palette.fill)
                .offset(y: CGFloat(sin(Double(time) / 260)) * 4) // a gentle bob
            if until != nil {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { k in
                        Circle().fill(k < dots ? palette.fill : palette.dim.opacity(0.4)).frame(width: 10, height: 10)
                    }
                }
            }
        }
    }
}

/// A line in the dim colour, then again in the accent up to `progress`: word by word, across the
/// wrapped lines one after the other.
struct SungLine: View {
    let text: String
    let fontSize: CGFloat
    let palette: LyricsPalette
    /// 0...1
    let progress: Double

    var body: some View {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        let total = Double(max(words.reduce(0) { $0 + $1.count + 1 }, 1))
        FlowLayout(spacing: fontSize * 0.28, lineSpacing: fontSize * 0.2) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                let start = Double(words[..<i].reduce(0) { $0 + $1.count + 1 }) / total
                let end = start + Double(word.count + 1) / total
                let p = min(max((progress - start) / max(end - start, 0.0001), 0), 1)
                let font = Font.system(size: fontSize, weight: .bold)
                Text(word)
                    .font(font)
                    .foregroundStyle(palette.dim)
                    .overlay(alignment: .leading) {
                        Text(word)
                            .font(font)
                            .foregroundStyle(LinearGradient(colors: [palette.fill, palette.fillEnd], startPoint: .leading, endPoint: .trailing))
                            .mask(alignment: .leading) {
                                GeometryReader { g in Rectangle().frame(width: g.size.width * p) }
                            }
                    }
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// Words flowing onto as many centred rows as the width needs.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let w = view.sizeThatFits(.unspecified).width
            if x > 0, x + w > width { rows.append([]); x = 0 }
            rows[rows.count - 1].append(i)
            x += w + spacing
        }
        return rows
    }

    private func rowSize(_ row: [Int], _ subviews: Subviews) -> CGSize {
        var w: CGFloat = 0, h: CGFloat = 0
        for i in row {
            let s = subviews[i].sizeThatFits(.unspecified)
            w += s.width; h = max(h, s.height)
        }
        return CGSize(width: w + spacing * CGFloat(max(row.count - 1, 0)), height: h)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let sizes = rows(subviews, width: width).map { rowSize($0, subviews) }
        let h = sizes.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(sizes.count - 1, 0))
        return CGSize(width: min(sizes.map(\.width).max() ?? 0, width), height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let size = rowSize(row, subviews)
            var x = bounds.minX + (bounds.width - size.width) / 2
            for i in row {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (size.height - s.height) / 2), proposal: .unspecified)
                x += s.width + spacing
            }
            y += size.height + lineSpacing
        }
    }
}

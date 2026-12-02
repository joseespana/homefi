import SwiftUI

// RETRO_AMP: a 1999 player in a bevelled gray case with a green LCD.

private enum Amp {
    static let face = Color(playerHex: 0x2E2E40)
    static let light = Color(playerHex: 0x5C5C78)
    static let dark = Color(playerHex: 0x12121A)
    static let lcd = Color.black
    static let green = Color(playerHex: 0x00E000)
    static let key = Color(playerHex: 0xB8B8C8)
    static let keyLight = Color(playerHex: 0xF0F0FA)
    static let keyDark = Color(playerHex: 0x55556A)
    static let ink = Color(playerHex: 0x22222E)
    static let mono = Font.system(.footnote, design: .monospaced)
}

struct RetroAmpLayout: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        let item = player.current
        let (bits, khz) = qualityParts(item?.quality)
        VStack(spacing: 4) {
            AmpPanel(title: "H O M E F I") {
                HStack(alignment: .top, spacing: 6) {
                    // the LCD: play state, time, spectrum
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: player.isPlaying ? "play.fill" : "pause.fill").font(.system(size: 12)).foregroundStyle(Amp.green)
                            Text(PlayerClock.text(player.positionMs))
                                .font(.system(size: 30, weight: .bold, design: .monospaced)).foregroundStyle(Amp.green)
                                .shadow(color: Amp.green.opacity(0.6), radius: 4)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        AmpSpectrum(playing: player.isPlaying).frame(height: 30)
                    }
                    .padding(6)
                    .frame(width: 140)
                    .bevel(face: Amp.lcd, light: Amp.dark, dark: Amp.light, sunken: true, width: 2)
                    VStack(alignment: .trailing, spacing: 6) {
                        MarqueeText(
                            text: "\(player.index + 1). \(item?.artist ?? "") - \(item?.title ?? "") (\(PlayerClock.text(player.durationMs)))",
                            font: Font.system(size: 12, design: .monospaced), color: Amp.green
                        )
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .bevel(face: Amp.lcd, light: Amp.dark, dark: Amp.light, sunken: true, width: 2)
                        HStack(spacing: 0) {
                            LcdBox(text: bits)
                            Text(" bit").font(.system(size: 10, design: .monospaced)).foregroundStyle(Color(playerHex: 0xB0B0C8))
                            Spacer().frame(width: 6)
                            LcdBox(text: khz)
                            Text(" kHz").font(.system(size: 10, design: .monospaced)).foregroundStyle(Color(playerHex: 0xB0B0C8))
                        }
                        Text("stereo").font(.system(size: 10, design: .monospaced)).foregroundStyle(Amp.green)
                    }
                }
                Spacer().frame(height: 8)
                AmpSeek()
                Spacer().frame(height: 8)
                HStack(spacing: 3) {
                    AmpButton(symbol: "backward.fill", label: "Previous") { player.previous() }
                    AmpButton(symbol: "play.fill", label: "Play") { if !player.isPlaying { player.toggle() } }
                    AmpButton(symbol: "pause.fill", label: "Pause") { if player.isPlaying { player.toggle() } }
                    AmpButton(symbol: "forward.fill", label: "Next") { player.next() }
                    Spacer()
                    if let extras = player as ShuffleRepeatControlling? {
                        AmpToggle(text: "SHUF", on: extras.isShuffled, action: extras.toggleShuffle)
                        AmpToggle(text: extras.repeatMode == .one ? "REP1" : "REP", on: extras.repeatMode != .off, action: extras.cycleRepeat)
                    }
                }
            }
            AmpPanel(title: "S P E C T R U M") { AmpEq(playing: player.isPlaying) }
            AmpPanel(title: "P L A Y L I S T") { AmpPlaylist().frame(maxHeight: .infinity) }
                .frame(maxHeight: .infinity)
            Spacer().frame(height: 8)
        }
    }

    /// `16`, `44.1` from "FLAC · 16-bit / 44.1 kHz".
    private func qualityParts(_ quality: String?) -> (String, String) {
        let q = quality ?? ""
        func match(_ pattern: String) -> String? {
            guard let range = q.range(of: pattern, options: .regularExpression) else { return nil }
            return String(q[range]).filter { $0.isNumber || $0 == "." }
        }
        return (match(#"\d+(?=-bit)"#) ?? "16", match(#"[\d.]+(?=\s*kHz)"#) ?? "44.1")
    }
}

private struct AmpPanel<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(2)
                .foregroundStyle(Color(playerHex: 0xE8E0B0))
                .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16)
                .background(LinearGradient(colors: [Color(playerHex: 0x3A3A55), Color(playerHex: 0x8A7A3A), Color(playerHex: 0x3A3A55)], startPoint: .leading, endPoint: .trailing))
            VStack(spacing: 0) { content }.padding(6)
        }
        .padding(3)
        .bevel(face: Amp.face, light: Amp.light, dark: Amp.dark)
    }
}

private struct LcdBox: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Amp.green)
            .padding(.horizontal, 4).padding(.vertical, 1)
            .bevel(face: Amp.lcd, light: Amp.dark, dark: Amp.light, sunken: true, width: 2)
    }
}

/// The LCD's bars: 19 columns of 8 green / yellow / red segments.
private struct AmpSpectrum: View {
    let playing: Bool
    private static let columns = 19
    private static let segments = 8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !playing)) { timeline in
            let levels = VisualLevels.bands(count: Self.columns, at: timeline.date.timeIntervalSinceReferenceDate, playing: playing)
            Canvas { ctx, size in
                let w = size.width / CGFloat(Self.columns)
                let h = size.height / CGFloat(Self.segments)
                for (i, v) in levels.enumerated() {
                    let lit = Int(v * Double(Self.segments))
                    for s in 0..<lit {
                        let c: Color = s >= 6 ? Color(playerHex: 0xE03020) : (s >= 4 ? Color(playerHex: 0xE0D020) : Color(playerHex: 0x20C020))
                        ctx.fill(Path(CGRect(x: CGFloat(i) * w + 1, y: size.height - CGFloat(s + 1) * h + 1, width: w - 2, height: h - 2)), with: .color(c))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct AmpSeek: View {
    var body: some View {
        SeekArea { f, size in
            let thumb: CGFloat = 28
            ZStack(alignment: .leading) {
                Color(playerHex: 0x1A1A26)
                Color.clear.frame(width: thumb, height: size.height)
                    .bevel(face: Color(playerHex: 0xC8A848), light: Color(playerHex: 0xF0E0A0), dark: Color(playerHex: 0x6A5418), width: 2)
                    .offset(x: (size.width - thumb) * f)
            }
            .bevel(face: .clear, light: Amp.dark, dark: Amp.light, sunken: true, width: 2)
        }
        .frame(height: 14)
    }
}

private struct AmpButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(Amp.ink)
                .frame(width: 40, height: 30)
                .bevel(face: Amp.key, light: Amp.keyLight, dark: Amp.keyDark, width: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label, tableName: "Player"))
    }
}

private struct AmpToggle: View {
    let text: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 4) {
                Rectangle().fill(on ? Color(playerHex: 0x30F030) : Color(playerHex: 0x2A4A2A)).frame(width: 6, height: 6)
                Text(text).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Amp.ink)
            }
            .padding(.horizontal, 6).padding(.vertical, 8)
            .bevel(face: Amp.key, light: Amp.keyLight, dark: Amp.keyDark, width: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// Ten faders riding the levels (a visual, not a real equaliser).
private struct AmpEq: View {
    let playing: Bool
    private static let labels = ["60", "170", "310", "600", "1K", "3K", "6K", "12K", "14K", "16K"]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !playing)) { timeline in
            let levels = VisualLevels.bands(count: Self.labels.count, at: timeline.date.timeIntervalSinceReferenceDate, playing: playing)
            HStack(spacing: 0) {
                ForEach(Array(Self.labels.enumerated()), id: \.offset) { i, label in
                    VStack(spacing: 2) {
                        GeometryReader { geo in
                            ZStack(alignment: .top) {
                                Amp.dark.frame(width: 4).frame(maxHeight: .infinity)
                                Color.clear.frame(width: 14, height: 10)
                                    .bevel(face: Color(playerHex: 0x6A9A3A), light: Color(playerHex: 0xB0E080), dark: Color(playerHex: 0x2A4A10), width: 2)
                                    .offset(y: (geo.size.height - 10) * (1 - levels[i]))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        Text(label).font(.system(size: 8, design: .monospaced)).foregroundStyle(Color(playerHex: 0xB0B0C8))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 78)
        }
        .accessibilityHidden(true)
    }
}

private struct AmpPlaylist: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(player.queue.enumerated()), id: \.element.id) { i, item in
                        let current = i == player.index
                        Text("\(i + 1). " + [item.artist, item.title].filter { !$0.isEmpty }.joined(separator: " - "))
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(current ? Color.white : Amp.green)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                            .background(current ? Color(playerHex: 0x0000A0) : Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { Haptics.tap(); player.skip(to: i) }
                            .id(i)
                    }
                }
            }
            .onChange(of: player.index) { _, i in if i >= 0 { withAnimation { proxy.scrollTo(max(i - 2, 0), anchor: .top) } } }
            .onAppear { if player.index >= 0 { proxy.scrollTo(max(player.index - 2, 0), anchor: .top) } }
        }
        .padding(4)
        .background(Amp.lcd)
    }
}

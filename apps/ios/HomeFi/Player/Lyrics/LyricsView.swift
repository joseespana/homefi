import SwiftUI

/// After scrolling by hand the list stays put this long before following the song again.
private let followPauseSeconds = 4.0

/// The lyrics in place of the player's layout: a Normal / Karaoke toggle and the options on top, the
/// lines in the middle, the credit, the seek bar and play / skip below.
struct LyricsLayoutView: View {
    @Environment(PlayerController.self) private var player
    @Environment(PlayerSettingsStore.self) private var prefs
    @Environment(LyricsStore.self) private var lyricsStore
    @Environment(\.playerCompact) private var compact
    let layout: PlayerLayout
    let onClose: () -> Void

    var body: some View {
        let palette = LyricsPalette.of(layout)
        let mediaId = player.mediaId
        let state = mediaId.flatMap { lyricsStore.state(for: $0) ?? .loading }
        VStack(spacing: 0) {
            LyricsToolbar(palette: palette, onClose: onClose)
            if let now = player.current {
                Text([now.title, now.artist].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.label)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            LyricsPanel(palette: palette) {
                content(state: state, mediaId: mediaId, palette: palette)
            }
            .padding(.vertical, 4)
            if let provider = state?.lyrics?.provider {
                Text("Lyrics by \(Self.providerName(provider))", tableName: "Player")
                    .font(.caption2)
                    .foregroundStyle(palette.label)
            }
            StyledSeekBar(colors: ProgressColors(palette))
            LyricsTransport(palette: palette)
                .padding(.bottom, compact ? 4 : 12)
        }
        .task(id: mediaId) { if let mediaId { lyricsStore.request(mediaId) } }
    }

    @ViewBuilder
    private func content(state: LyricsState?, mediaId: String?, palette: LyricsPalette) -> some View {
        switch state {
        case nil:
            LyricsMessage(text: String(localized: "Nothing is playing", table: "Player"), palette: palette)
        case .loading:
            VStack(spacing: 12) {
                ProgressView().tint(palette.fill)
                Text("Looking for the lyrics…", tableName: "Player").font(.body).foregroundStyle(palette.dim)
            }
        case .notFound:
            LyricsMessage(text: String(localized: "No lyrics for this song", table: "Player"), palette: palette)
        case .failed(let message):
            LyricsMessage(text: message, palette: palette) {
                LoadingButton {
                    if let mediaId { lyricsStore.retry(mediaId) }
                } label: {
                    Text("Retry", tableName: "Player")
                }
                .buttonStyle(.bordered)
                .tint(palette.fill)
            }
        case .ready(let lyrics):
            let karaoke = prefs.lyricsMode == .karaoke
            if karaoke && lyrics.synced {
                KaraokeLyrics(lyrics: lyrics, palette: palette)
            } else {
                let note: String? = karaoke
                    ? String(localized: "Karaoke needs synced lyrics, so here is the whole text", table: "Player")
                    : (lyrics.synced ? nil : String(localized: "These lyrics aren’t synced to the music", table: "Player"))
                LyricsLinesView(
                    lyrics: lyrics, positionMs: player.positionMs, offsetMs: prefs.lyricsOffsetMs,
                    palette: palette, size: prefs.lyricsSize, note: note,
                    onLine: lyrics.synced ? { t in player.seek(to: Double(max(t + Int64(prefs.lyricsOffsetMs), 0))) } : nil
                )
            }
        }
    }

    /// `MUSIXMATCH` becomes `Musixmatch`.
    private static func providerName(_ provider: String) -> String {
        provider.lowercased().capitalized
    }
}

/// The amp's sunken LCD, or a rounded panel, around the lines.
private struct LyricsPanel<Content: View>: View {
    let palette: LyricsPalette
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: palette.lcd ? 0 : 16)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if let panel = palette.panel { shape.fill(panel) } }
            .clipShape(shape)
            .overlay { if palette.lcd { Rectangle().strokeBorder(.white.opacity(0.25), lineWidth: 2) } }
    }
}

private struct LyricsMessage<Action: View>: View {
    let text: String
    let palette: LyricsPalette
    @ViewBuilder var action: Action

    init(text: String, palette: LyricsPalette, @ViewBuilder action: () -> Action) {
        self.text = text; self.palette = palette; self.action = action()
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "quote.bubble").font(.system(size: 40)).foregroundStyle(palette.dim)
            Text(text).font(.headline).foregroundStyle(palette.ink).multilineTextAlignment(.center)
            action
        }
        .padding(24)
    }
}

extension LyricsMessage where Action == EmptyView {
    init(text: String, palette: LyricsPalette) {
        self.init(text: text, palette: palette) { EmptyView() }
    }
}

// MARK: - toolbar

/// Normal / Karaoke, the options menu and close.
private struct LyricsToolbar: View {
    @Environment(PlayerSettingsStore.self) private var prefs
    let palette: LyricsPalette
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(LyricsMode.allCases) { mode in
                let selected = prefs.lyricsMode == mode
                let ink = selected ? palette.onFill : palette.ink
                Button {
                    Haptics.selection()
                    prefs.lyricsMode = mode
                } label: {
                    Label(mode.label, systemImage: mode == .normal ? "text.quote" : "mic.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 12).frame(minHeight: 34)
                        .background(selected ? palette.fill : palette.ink.opacity(0.08), in: Capsule())
                        .overlay { if !selected { Capsule().strokeBorder(palette.dim.opacity(0.4), lineWidth: 1) } }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
            Spacer()
            LyricsOptionsMenu(palette: palette)
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(palette.ink).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Close lyrics", tableName: "Player"))
        }
        .frame(height: 48)
    }
}

/// Size, timing, HomeFito and auto-open, without leaving the lyrics (all in Settings too).
private struct LyricsOptionsMenu: View {
    @Environment(PlayerSettingsStore.self) private var prefs
    let palette: LyricsPalette

    var body: some View {
        @Bindable var prefs = prefs
        Menu {
            Section(String(localized: "Text size", table: "Player")) {
                Picker(String(localized: "Text size", table: "Player"), selection: $prefs.lyricsSize) {
                    ForEach(LyricsSize.allCases) { Text($0.label).tag($0) }
                }
            }
            Section(String(localized: "Timing: \(LyricsTiming.text(prefs.lyricsOffsetMs)) s", table: "Player")) {
                Button(String(localized: "Show earlier", table: "Player")) { prefs.shiftLyrics(by: -LyricsTiming.stepMs) }
                    .disabled(prefs.lyricsOffsetMs <= LyricsTiming.range.lowerBound)
                Button(String(localized: "Show later", table: "Player")) { prefs.shiftLyrics(by: LyricsTiming.stepMs) }
                    .disabled(prefs.lyricsOffsetMs >= LyricsTiming.range.upperBound)
                if prefs.lyricsOffsetMs != 0 {
                    Button(String(localized: "Reset timing", table: "Player")) { prefs.lyricsOffsetMs = 0 }
                }
            }
            Section {
                Toggle(String(localized: "HomeFito sings in karaoke", table: "Player"), isOn: $prefs.lyricsMascot)
                Toggle(String(localized: "Open the lyrics automatically", table: "Player"), isOn: $prefs.lyricsAutoOpen)
            }
        } label: {
            Image(systemName: "slider.horizontal.3").foregroundStyle(palette.ink).frame(width: 44, height: 44)
        }
        .accessibilityLabel(Text("Lyrics options", tableName: "Player"))
    }
}

/// Previous, play / pause, next, in the lyrics' colours so they read on every skin.
private struct LyricsTransport: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.playerCompact) private var compact
    let palette: LyricsPalette

    var body: some View {
        let playSize: CGFloat = compact ? 52 : 60
        HStack(spacing: 16) {
            Button { Haptics.tap(); player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 24)).foregroundStyle(palette.ink).frame(width: 48, height: 48)
            }
            .accessibilityLabel(Text("Previous", tableName: "Player"))
            Button { Haptics.tap(); player.toggle() } label: {
                ZStack {
                    Circle().fill(palette.fill)
                    if player.isLoading { ProgressView().tint(palette.onFill) }
                    else { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: compact ? 24 : 28)).foregroundStyle(palette.onFill) }
                }
                .frame(width: playSize, height: playSize)
            }
            .accessibilityLabel(player.isPlaying ? Text("Pause", tableName: "Player") : Text("Play", tableName: "Player"))
            Button { Haptics.tap(); player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 24)).foregroundStyle(palette.ink).frame(width: 48, height: 48)
            }
            .accessibilityLabel(Text("Next", tableName: "Player"))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - normal

/// The whole text, the line being sung bright and the rest dimmed, kept about a third from the top.
/// Scrolling by hand stops the following for a few seconds (with a chip to come back at once); a tap
/// on a line jumps there (`onLine` gets that line's time; nil = lines are not tappable).
struct LyricsLinesView: View {
    let lyrics: Lyrics
    let positionMs: Double
    var offsetMs = 0
    var palette: LyricsPalette
    var size: LyricsSize = .medium
    var note: String?
    var onLine: ((Int64) -> Void)?

    @State private var follow = true
    @State private var dragging = false
    @State private var touchStamp = 0
    @Environment(\.playerCompact) private var compact
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = lyrics.lineAt(Int64(positionMs) - Int64(offsetMs))
        let fontSize = size.normal * (compact ? 0.9 : 1)
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear.frame(height: lyrics.synced ? geo.size.height / 3 : 16)
                        if let note {
                            Text(note).font(.footnote.weight(.medium)).foregroundStyle(palette.dim)
                                .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 8)
                        }
                        ForEach(lyrics.lines.indices, id: \.self) { i in
                            line(i, current: current, fontSize: fontSize).id(i)
                        }
                        Color.clear.frame(height: lyrics.synced ? geo.size.height * 2 / 3 : 16)
                    }
                }
                .scrollIndicators(.hidden)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { _ in dragging = true; follow = false }
                        .onEnded { _ in dragging = false; touchStamp += 1 }
                )
                .task(id: touchStamp) {
                    guard !follow, !dragging else { return }
                    try? await Task.sleep(for: .seconds(followPauseSeconds))
                    if !dragging { follow = true }
                }
                .onChange(of: current) { _, new in
                    guard follow, lyrics.synced, new >= 0 else { return }
                    scroll(proxy, to: new, animated: !reduceMotion)
                }
                .onChange(of: follow) { _, on in
                    if on, lyrics.synced { scroll(proxy, to: max(current, 0), animated: !reduceMotion) }
                }
                .onAppear { if lyrics.synced { scroll(proxy, to: max(current, 0), animated: false) } }
                .overlay(alignment: .bottom) {
                    if lyrics.synced && !follow {
                        Button { follow = true } label: {
                            Label(String(localized: "Back to the current line", table: "Player"), systemImage: "location.fill")
                        }
                        .buttonStyle(.borderedProminent).tint(palette.fill)
                        .foregroundStyle(palette.onFill)
                        .padding(.bottom, 12)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .animation(.easeOut(duration: 0.2), value: follow)
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to index: Int, animated: Bool) {
        if animated {
            withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(index, anchor: UnitPoint(x: 0.5, y: 0.33)) }
        } else {
            proxy.scrollTo(index, anchor: UnitPoint(x: 0.5, y: 0.33))
        }
    }

    @ViewBuilder
    private func line(_ i: Int, current: Int, fontSize: CGFloat) -> some View {
        let l = lyrics.lines[i]
        let synced = lyrics.synced
        let now = synced && i == current
        let text = !l.isBlank ? l.text : (synced ? "♪ ♪ ♪" : "")
        let view = Text(text)
            .font(.system(size: fontSize, weight: .semibold))
            .lineSpacing(fontSize * 0.2)
            .foregroundStyle(!synced || now ? palette.ink : palette.dim)
            .opacity(!synced || now ? 1 : (i < current ? 0.5 : 0.75))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: now)
            .contentShape(Rectangle())
        if let onLine, synced {
            view
                .onTapGesture { follow = true; Haptics.tap(); onLine(lyrics.timeOf(i)) }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text("Jump to this line", tableName: "Player"))
        } else {
            view
        }
    }
}

// MARK: - karaoke

/// One big line filling with the accent as it is sung, with HomeFito holding the mic below.
private struct KaraokeLyrics: View {
    @Environment(PlayerController.self) private var player
    @Environment(PlayerSettingsStore.self) private var prefs
    @Environment(SettingsStore.self) private var settings
    @Environment(\.playerCompact) private var compact
    let lyrics: Lyrics
    let palette: LyricsPalette
    @State private var singing = false

    var body: some View {
        @Bindable var settings = settings
        GeometryReader { geo in
            VStack(spacing: 0) {
                KaraokeLinesView(
                    lyrics: lyrics, positionMs: player.positionMs, isPlaying: player.isPlaying,
                    offsetMs: prefs.lyricsOffsetMs, palette: palette, size: prefs.lyricsSize,
                    scale: compact ? 0.85 : 1, onSinging: { singing = $0 }
                )
                if prefs.lyricsMascot, let item = player.current {
                    MascotView(
                        playing: singing,
                        mood: settings.mascotMood ?? moodFor(genre: item.genre, description: "\(item.title) \(item.album)"),
                        bpm: 120, energy: singing ? 0.7 : 0.3,
                        dance: settings.mascotDance, specials: settings.mascotSpecials, turns: settings.mascotTurns,
                        limbs: settings.mascotLimbs, accent: palette.fill,
                        offset: .constant(.zero), scale: .constant(1)
                    )
                    .frame(height: min(max(geo.size.height * 0.36, 90), 190))
                    .allowsHitTesting(false)
                }
            }
        }
    }
}

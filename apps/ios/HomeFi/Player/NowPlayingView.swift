import SwiftUI

struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    let open: () -> Void

    var body: some View {
        if let item = player.current {
            HStack(spacing: 12) {
                Cover(item: item, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(item.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if player.isLoading {
                    ProgressView()
                } else {
                    Button(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill") { player.toggle() }
                        .labelStyle(.iconOnly).font(.title3)
                }
                Button("Next", systemImage: "forward.fill") { player.next() }
                    .labelStyle(.iconOnly).font(.title3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        }
    }
}

/// The cover of what plays: embedded art for files, Tidal's for streams. `size` nil = as big as the room.
struct Cover: View {
    let item: PlayItem
    let size: CGFloat?
    var radius: CGFloat?

    var body: some View {
        SquareCover(item: item, radius: radius ?? (size == nil ? 18 : 6), size: size)
    }
}

/// The full-screen player (a sheet): eight layouts over the same controls, with the lyrics in place of
/// the layout when asked, the queue, the audio output and the layout picker one tap away.
struct NowPlayingView: View {
    @Environment(PlayerController.self) private var player
    @Environment(PlayerSettingsStore.self) private var prefs
    @Environment(LyricsStore.self) private var lyricsStore
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var links = PlayerLinks()
    @State private var queueOpen = false
    @State private var outputsOpen = false
    @State private var lyricsOpen = false
    /// The song whose lyrics were closed by hand: auto-open leaves it alone.
    @State private var lyricsClosedFor: String?
    @State private var forward = true
    @State private var output = AudioOutputWatcher()

    var body: some View {
        let layout = prefs.layout
        let look = PlayerLook.of(layout)
        let mediaId = player.mediaId
        let hasLyrics = mediaId.flatMap { lyricsStore.state(for: $0) }?.lyrics != nil
        ZStack {
            if let background = look.background {
                background.ignoresSafeArea()
            } else {
                PlayerBackdrop(item: player.current, strong: layout == .immersive)
            }
            VStack(spacing: 0) {
                TopBar(
                    layout: layout, lyricsOpen: lyricsOpen, output: output,
                    onClose: { dismiss() },
                    onLyrics: { if lyricsOpen { closeLyrics() } else { lyricsOpen = true } },
                    onOutputs: { outputsOpen = true },
                    onQueue: { queueOpen = true }
                )
                if player.current == nil {
                    Spacer()
                    Text("Nothing playing", tableName: "Player").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    GeometryReader { geo in
                        content(layout: layout)
                            .environment(\.playerCompact, geo.size.height < playerCompactHeight)
                            .environment(\.trackForward, forward)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .padding(.horizontal, PlayerSpace.l)
                    .padding(.vertical, PlayerSpace.xs)
                }
            }
        }
        .modifier(PlayerScheme(scheme: look.scheme))
        .tint(layout.accent ?? .homefiAccent)
        .environment(links)
        .environment(\.openPlayerLink) { [links, model] target in links.open(target, model: model) { dismiss() } }
        // the sheet covers the root's toasts: "no connection" shows over the player
        .notesHost()
        .onDisappear { links.cancel() }
        .sheet(isPresented: $queueOpen) { QueueSheet() }
        .sheet(isPresented: $outputsOpen) { OutputPicker() }
        .task(id: (mediaId ?? "") + (lyricsOpen || prefs.lyricsAutoOpen ? "+" : "-")) {
            if let mediaId, lyricsOpen || prefs.lyricsAutoOpen { lyricsStore.request(mediaId) }
        }
        .onChange(of: hasLyrics) { _, has in autoOpenIfWanted(has: has, mediaId: mediaId) }
        .onChange(of: mediaId) { _, id in
            links.cancel()
            autoOpenIfWanted(has: id.flatMap { lyricsStore.state(for: $0) }?.lyrics != nil, mediaId: id)
        }
        .onChange(of: player.index) { old, new in
            // next, or wrapping from the last song to the first, goes forward; anything else back
            let last = player.queue.count - 1
            forward = (old == last && new == 0 && last > 0) ? true : ((old == 0 && new == last && last > 0) ? false : new >= old)
        }
        .animation(.easeInOut(duration: 0.3), value: lyricsOpen)
        .animation(.easeInOut(duration: 0.3), value: layout)
    }

    @ViewBuilder
    private func content(layout: PlayerLayout) -> some View {
        if lyricsOpen {
            LyricsLayoutView(layout: layout, onClose: closeLyrics).transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            Group {
                switch layout {
                case .classic: ClassicLayout()
                case .immersive: ImmersiveLayout()
                case .vinyl: VinylLayout()
                case .studio: StudioLayout()
                case .retroAmp: RetroAmpLayout()
                case .luna: LunaLayout()
                case .aluminum: AluminumLayout()
                case .web2000: Web2000Layout()
                }
            }
            .id(layout)
            .transition(.opacity)
        }
    }

    private func closeLyrics() {
        lyricsOpen = false
        lyricsClosedFor = player.mediaId
    }

    private func autoOpenIfWanted(has: Bool, mediaId: String?) {
        if prefs.lyricsAutoOpen, has, lyricsClosedFor != mediaId { lyricsOpen = true }
    }
}

/// The retro skins force their own light or dark so system colours read on their backgrounds.
private struct PlayerScheme: ViewModifier {
    let scheme: ColorScheme?

    func body(content: Content) -> some View {
        if let scheme { content.environment(\.colorScheme, scheme) } else { content }
    }
}

/// Close, lyrics, the menu (go to artist / album, layout picker), audio output and queue.
private struct TopBar: View {
    @Environment(PlayerSettingsStore.self) private var prefs
    @Environment(PlayerController.self) private var player
    @Environment(PlayerLinks.self) private var links
    @Environment(\.openPlayerLink) private var openLink
    let layout: PlayerLayout
    let lyricsOpen: Bool
    let output: AudioOutputWatcher
    let onClose: () -> Void
    let onLyrics: () -> Void
    let onOutputs: () -> Void
    let onQueue: () -> Void

    var body: some View {
        @Bindable var prefs = prefs
        HStack(spacing: 0) {
            barButton("chevron.down", label: "Close player", action: onClose)
            Spacer()
            barButton("quote.bubble", label: lyricsOpen ? "Close lyrics" : "Show lyrics", tint: lyricsOpen ? LyricsPalette.of(layout).fill : nil, action: onLyrics)
            Menu {
                Section {
                    linkButton(.artist, label: "Go to artist", symbol: "person.crop.circle")
                    linkButton(.album, label: "Go to album", symbol: "square.stack")
                }
                Picker(selection: $prefs.layout) {
                    ForEach(PlayerLayout.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                } label: {
                    Label { Text("Player layout", tableName: "Player") } icon: { Image(systemName: "square.grid.2x2") }
                }
                .pickerStyle(.menu)
            } label: {
                Group {
                    if links.resolving != nil { ProgressView() } else { Image(systemName: "ellipsis.circle") }
                }
                .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text("More", tableName: "Player"))
            barButton(output.kind.symbol, label: "Audio output", action: onOutputs)
            barButton("list.bullet", label: "Queue", enabled: !player.queue.isEmpty, action: onQueue)
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(.primary)
        .padding(.horizontal, PlayerSpace.xs)
        .frame(height: 48)
    }

    private func linkButton(_ target: PlayerLinkTarget, label: LocalizedStringKey, symbol: String) -> some View {
        Button {
            openLink?(target)
        } label: {
            Label { Text(label, tableName: "Player") } icon: { Image(systemName: symbol) }
        }
        .disabled(links.resolving != nil || !links.available(target, for: player.current))
    }

    private func barButton(_ symbol: String, label: LocalizedStringKey, tint: Color? = nil, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol).foregroundStyle(tint ?? Color.primary).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(Text(label, tableName: "Player"))
    }
}

/// The dancing mascot as the player's stage, with the user's mascot settings.
struct MascotStage: View {
    @Environment(PlayerController.self) private var player
    @Environment(SettingsStore.self) private var settings
    let item: PlayItem

    var body: some View {
        @Bindable var settings = settings
        // No audio analysis on iPhone yet: a steady 120 BPM and medium energy.
        MascotView(
            playing: player.isPlaying,
            mood: settings.mascotMood ?? moodFor(genre: item.genre, description: "\(item.title) \(item.album)"),
            bpm: 120,
            energy: 0.5,
            dance: settings.mascotDance,
            specials: settings.mascotSpecials,
            turns: settings.mascotTurns,
            limbs: settings.mascotLimbs,
            accent: .homefiAccent,
            offset: $settings.mascotOffset,
            scale: $settings.mascotScale
        )
        // the house is white: a soft shadow (like the desktop's) keeps it visible on light backgrounds
        .shadow(color: .black.opacity(0.3), radius: 14, y: 10)
        .padding(.horizontal, 12)
    }
}

import SwiftUI

/// Under this height the lines shrink (a phone held upright, with the ring above).
private let roomyHeight: CGFloat = 220
private let shortScale: CGFloat = 0.78
/// How much white the sung part of the line mixes in at its end.
private let fillEndMix = 0.45
private let dimOpacity = 0.42

/// Karaoke in the ride, where the mountain goes: the line being sung fills in the part's `zone` colour, the next one
/// waits under it. The ride plays in the normal player, so the song, its lyrics (the app's cache, nothing fetched twice)
/// and the Bluetooth shift are the player's own; this only draws them. Android `RideLyrics.kt`.
struct RideLyrics: View {
    let zone: Color
    @Environment(PlayerController.self) private var player
    @Environment(PlayerSettingsStore.self) private var prefs
    @Environment(LyricsStore.self) private var lyricsStore
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let mediaId = player.mediaId
        let state = mediaId.flatMap { lyricsStore.state(for: $0) ?? .loading }
        let ink: Color = scheme == .dark ? .white : .black
        let palette = LyricsPalette(
            ink: ink, dim: ink.opacity(dimOpacity), fill: zone,
            fillEnd: zone.lightened(by: fillEndMix),
        )
        GeometryReader { geo in
            Group {
                if let lyrics = state?.lyrics, lyrics.synced {
                    KaraokeLinesView(
                        lyrics: lyrics, positionMs: player.positionMs, isPlaying: player.isPlaying,
                        offsetMs: prefs.lyricsOffsetMs, palette: palette,
                        scale: geo.size.height >= roomyHeight ? 1 : shortScale,
                    )
                } else {
                    Text(ex(note(for: state)))
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .task(id: mediaId) { if let mediaId { lyricsStore.request(mediaId) } }
    }

    private func note(for state: LyricsState?) -> String {
        switch state {
        case nil, .loading: "lyrics_loading"
        case .ready: "lyrics_not_synced"
        case .notFound, .failed: "lyrics_none"
        }
    }
}

/// The mic over the map: lyrics in place of the mountain, and back. Lit in the zone colour while the lyrics show.
struct KaraokeToggle: View {
    let on: Bool
    let zone: Color
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "mountain.2.fill" : "mic.fill")
                .font(.title3)
                .foregroundStyle(on ? zone : Color.primary)
                .frame(width: size, height: size)
                .background(on ? zone.opacity(0.22) : Color(.systemBackground).opacity(0.6), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ex(on ? "ex_karaoke_hide" : "ex_karaoke_show"))
    }
}

private extension Color {
    /// This colour moved `amount` (0...1) of the way to white.
    func lightened(by amount: Double) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return self }
        let t = CGFloat(amount)
        return Color(red: r + (1 - r) * t, green: g + (1 - g) * t, blue: b + (1 - b) * t, opacity: a)
    }
}

import SwiftUI

/// A release's labels as badges (the explicit one is the "E" next to the title).
struct VersionLabels: View {
    let version: AlbumVersionHit
    /// A label the page already shows (its quality).
    var skip: String?

    var body: some View {
        let labels = version.labels.enumerated().compactMap { i, label -> String? in
            let code = version.labelCodes.indices.contains(i) ? version.labelCodes[i] : nil
            return code == "explicit" || label == skip ? nil : label
        }
        if !labels.isEmpty {
            HStack(spacing: 4) { ForEach(labels, id: \.self) { QualityBadge($0) } }
        }
    }
}

/// What the badges don't say: size, year, and that Atmos needs an Atmos device.
func versionMeta(_ v: AlbumVersionHit) -> String {
    var parts: [String] = []
    let tracks = Int(v.tracks)
    if tracks > 0 {
        var text = String(localized: "\(tracks) tracks", table: "Browse")
        if let extra = v.extraTracks { text += " " + String(localized: "(\(Int(extra)) extra)", table: "Browse") }
        parts.append(text)
    }
    if let year = v.year { parts.append(String(year)) }
    if v.atmos { parts.append(String(localized: "needs an Atmos device", table: "Browse")) }
    return parts.joined(separator: " · ")
}

/// Every release of an album: cover, badges and size, and Open / Play / Download each.
/// `current` is the album on screen (its page), marked "Viewing".
struct AlbumVersionsSheet: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    let title: String
    let versions: [AlbumVersionHit]
    let current: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(versions, id: \.id) { v in
                    row(v)
                }
                Section {} footer: {
                    Text("Which one shows first: Settings → Tidal account", tableName: "Browse")
                }
            }
            .listStyle(.plain)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done", tableName: "Browse") } }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(title).font(.headline).lineLimit(1)
                        Text("\(versions.count) versions", tableName: "Browse").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ v: AlbumVersionHit) -> some View {
        let here = v.id == current
        return HStack(spacing: 12) {
            Button {
                Haptics.tap()
                dismiss()
                Task { await tidal.browser.versionAction(v, .open, on: player) }
            } label: {
                HStack(spacing: 12) {
                    TidalCover(url: v.coverUrl, size: 56, kind: .album)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(v.title).fontWeight(.semibold).lineLimit(1)
                            if v.explicit { QualityBadge("E") }
                            if here {
                                Text("VIEWING", tableName: "Browse").font(.caption2).foregroundStyle(.tint)
                            } else if v.primary {
                                Text("DEFAULT", tableName: "Browse").font(.caption2).foregroundStyle(.tint)
                            }
                        }
                        VersionLabels(version: v)
                        Text(versionMeta(v)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(here)
            .accessibilityLabel(Text(v.description))

            Button {
                Haptics.tap()
                dismiss()
                Task { await tidal.browser.versionAction(v, .play, on: player) }
            } label: {
                Image(systemName: "play.fill").frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Play", tableName: "Browse"))
            DownloadSlot(label: v.title, link: "album/\(v.id)")
        }
        .listRowBackground(here ? Color.accentColor.opacity(0.12) : nil)
    }
}

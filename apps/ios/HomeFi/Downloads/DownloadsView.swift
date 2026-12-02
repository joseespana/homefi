import SwiftUI

/// The download queue, what it did, and the songs in the download folder.
struct DownloadsView: View {
    @Environment(DownloadsStore.self) private var downloads
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @State private var clearing = false

    /// Everything in the download folder, whoever put it there.
    private var inFolder: [LibraryTrack] {
        let prefix = Folders.downloads.path + "/"
        return library.tracks.filter { $0.path.hasPrefix(prefix) }
    }

    private var isEmpty: Bool { !downloads.isBusy && downloads.log.isEmpty && inFolder.isEmpty }

    var body: some View {
        NavigationStack {
            Group {
                if isEmpty { empty } else { list }
            }
            .navigationTitle("Downloads")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        DownloadSettingsView()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel(Text("Download settings", tableName: "Downloads"))
                }
            }
            .confirmationDialog(Text("Clear the download history?", tableName: "Downloads"), isPresented: $clearing, titleVisibility: .visible) {
                Button(role: .destructive) { downloads.clearLog() } label: { Text("Clear", tableName: "Downloads") }
            } message: {
                Text("Only the list is cleared; the files stay.", tableName: "Downloads")
            }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label { Text("Downloads") } icon: { Image(systemName: "arrow.down.circle") }
        } description: {
            Text("Nothing downloaded yet. Pick something from Search.", tableName: "Downloads")
        }
    }

    private var list: some View {
        List {
            if downloads.isBusy || !downloads.log.isEmpty {
                Section { summary }
            }
            if !downloads.active.isEmpty {
                Section {
                    ForEach(downloads.active.values.sorted { $0.id < $1.id }) { ActiveRow(task: $0) }
                }
            }
            if !downloads.log.isEmpty {
                Section {
                    ForEach(downloads.log) { entry in
                        LogRow(entry: entry) { play(entry) }
                    }
                }
            }
            if !inFolder.isEmpty {
                let items = inFolder.map(PlayItem.init)
                Section {
                    ForEach(Array(inFolder.enumerated()), id: \.element.path) { i, track in
                        TrackRow(track: track).contentShape(Rectangle())
                            .onTapGesture { player.play(items, at: i) }
                    }
                } header: {
                    Text("Your download folder", tableName: "Downloads")
                } footer: {
                    Text("Songs: \(inFolder.count) · Files › HomeFi › Downloads", tableName: "Downloads")
                }
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(downloads.isBusy ? "Downloading" : "Finished", tableName: "Downloads").font(.headline)
                Spacer()
                if downloads.isBusy {
                    Button(role: .cancel) { downloads.cancelAll() } label: { Text("Cancel", tableName: "Downloads") }
                        .buttonStyle(.borderless)
                        .disabled(downloads.stopping)
                } else {
                    Button { clearing = true } label: { Text("Clear", tableName: "Downloads") }
                        .buttonStyle(.borderless)
                }
            }
            Text(counter).font(.subheadline).foregroundStyle(.secondary)
            if downloads.isBusy {
                if downloads.queued == 0 {
                    ProgressView()
                } else {
                    ProgressView(value: Double(downloads.finished), total: Double(downloads.queued))
                }
                Text(downloads.stopping
                     ? "Stopping… the file in progress finishes first."
                     : "Downloads keep going only for a short while when HomeFi is in the background. Keep the app open until they finish.",
                     tableName: "Downloads")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var counter: String {
        var text = String(localized: "\(downloads.finished) of \(downloads.queued) items", table: "Downloads")
        if !downloads.pending.isEmpty {
            text += " · " + String(localized: "\(downloads.pending.count) waiting", table: "Downloads")
        }
        return text
    }

    private func play(_ entry: LogEntry) {
        guard let path = entry.path, let track = library.localCopy(path: path, isrc: nil) else { return }
        player.play([PlayItem(track)])
    }
}

private struct ActiveRow: View {
    let task: ActiveTask

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(task.title).lineLimit(1)
            Text(sizes).font(.caption).foregroundStyle(.secondary)
            if let total = task.total, total > 0 {
                ProgressView(value: Double(min(task.downloaded, total)), total: Double(total))
            } else {
                ProgressView()
            }
        }
    }

    private var sizes: String {
        let got = ByteCountFormatter.string(fromByteCount: Int64(task.downloaded), countStyle: .file)
        guard let total = task.total else { return "\(task.quality) · \(got)" }
        return "\(task.quality) · \(got) / \(ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file))"
    }
}

private struct LogRow: View {
    let entry: LogEntry
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).lineLimit(1)
                    Text(entry.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                if entry.path != nil {
                    Image(systemName: "play.fill").foregroundStyle(.tint)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(entry.path == nil)
    }

    private var icon: String {
        switch entry.kind {
        case .done: "checkmark.circle.fill"
        case .exists: "checkmark.circle"
        case .skipped: "minus.circle"
        case .error: "exclamationmark.circle"
        }
    }

    private var tint: Color {
        switch entry.kind {
        case .done: .accentColor
        case .exists: .secondary
        case .skipped: .secondary
        case .error: .red
        }
    }
}

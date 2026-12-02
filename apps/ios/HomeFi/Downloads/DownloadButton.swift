import SwiftUI

/// Downloads something from Tidal: a track, album, playlist or artist given by its link(s). Put it in a
/// row or a toolbar. Shows a spinner while the job waits or runs and a tick when it is done.
/// Needs `DownloadsStore` in the environment.
struct DownloadButton: View {
    @Environment(DownloadsStore.self) private var downloads
    let name: String
    let links: [String]
    /// The job this button started; its state is read from the queue.
    @State private var jobId: Int64?

    init(name: String, links: [String]) {
        self.name = name
        self.links = links
    }

    init(name: String, link: String) {
        self.init(name: name, links: [link])
    }

    private var waiting: Bool { jobId.map(downloads.queue.contains) ?? false }
    private var done: Bool { jobId.map(downloads.completedIds.contains) ?? false }

    var body: some View {
        Button {
            Haptics.tap()
            jobId = downloads.enqueue(name: name, links: links)
        } label: {
            if waiting {
                ProgressView()
            } else if done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
            } else {
                Image(systemName: "arrow.down.circle")
            }
        }
        .buttonStyle(.borderless)
        .disabled(waiting || links.isEmpty)
        .accessibilityLabel(Text(waiting ? "Queued" : "Download", tableName: "Downloads"))
    }
}

import SwiftUI

/// Big cover, title, subtitle and Play / Shuffle / Queue / Download for a list of tracks
/// (the top of an artist, album or playlist page).
struct TidalHero<Extra: View>: View {
    let cover: String?
    var coverSize: CGFloat = 180
    var round = false
    let title: String
    let subtitle: String
    var explicit = false
    var hasTracks: Bool
    /// Every track of the list is being fetched for a button below: the others wait.
    var busy = false
    var onSubtitle: (() -> Void)?
    /// `shuffle`: plays the list from its start, or shuffled.
    let onPlay: @MainActor (_ shuffle: Bool) async -> Void
    /// Adds the list to the queue: next, or at the end.
    let onQueue: @MainActor (_ next: Bool) async -> Void
    /// What the download slot downloads (`label`, `link`); nil for no button.
    var download: (label: String, link: String)?
    @ViewBuilder var extra: () -> Extra
    @State private var queuing = LoadingTask()

    var body: some View {
        VStack(spacing: 12) {
            TidalCover(url: cover, size: coverSize, kind: round ? .artist : .album, radius: round ? coverSize / 2 : 16)
            HStack(spacing: 8) {
                Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                if explicit { QualityBadge("E").accessibilityLabel(Text("Explicit", tableName: "Browse")) }
            }
            if let onSubtitle {
                Button(action: onSubtitle) { Text(subtitle).foregroundStyle(.tint) }.buttonStyle(.plain)
            } else {
                Text(subtitle).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            extra()
            HStack(spacing: 8) {
                LoadingButton { await onPlay(false) } label: {
                    Label { Text("Play", tableName: "Browse") } icon: { Image(systemName: "play.fill") }
                }
                .buttonStyle(.borderedProminent)
                LoadingButton { await onPlay(true) } label: {
                    Image(systemName: "shuffle").accessibilityLabel(Text("Shuffle", tableName: "Browse"))
                }
                .buttonStyle(.bordered)
                Menu {
                    Button { queuing.run { await onQueue(true) } } label: {
                        Label { Text("Play next", tableName: "Browse") } icon: { Image(systemName: "text.line.first.and.arrowtriangle.forward") }
                    }
                    Button { queuing.run { await onQueue(false) } } label: {
                        Label { Text("Add to queue", tableName: "Browse") } icon: { Image(systemName: "text.append") }
                    }
                } label: {
                    Image(systemName: "text.badge.plus")
                        .opacity(queuing.active ? 0 : 1)
                        .overlay { if queuing.active { ProgressView() } }
                        .accessibilityLabel(Text("Add to queue", tableName: "Browse"))
                }
                .buttonStyle(.bordered)
                .disabled(queuing.active)
                if let download { DownloadSlot(label: download.label, link: download.link) }
            }
            .disabled(!hasTracks || busy)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .listRowSeparator(.hidden)
        .onDisappear { queuing.cancel() }
    }
}

/// The page of a Tidal route: skeleton while it loads, the error with a retry, or the page.
struct TidalPageHost<Content: View>: View {
    @Environment(TidalStore.self) private var tidal
    let route: TidalRoute
    var round = false
    @ViewBuilder var content: (PageContent) -> Content

    var body: some View {
        List {
            switch tidal.browser.pages[route] {
            case .ready(let page)?:
                content(page)
            case .failed(let message)?:
                LoadFailed(message: message) { await tidal.browser.load(route, force: true) }
            case .loading?, nil:
                SkeletonRows(round: round)
            }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .task { await tidal.browser.load(route) }
        .refreshable { await tidal.browser.load(route, force: true) }
    }
}

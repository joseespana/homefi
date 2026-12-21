import SwiftUI

// What every Tidal list is made of: covers, badges, rows, shelves and the footer of a list that
// still has pages to load. Ported from Android's TidalScreens.kt.

extension ItemKind {
    var symbol: String {
        switch self {
        case .track: "music.note"
        case .album: "square.stack"
        case .artist: "person.fill"
        case .playlist, .mix: "music.note.list"
        case .video: "video.fill"
        }
    }

    /// The word the core's `parseLink` and the download links use: `track`, `album`, ...
    var linkName: String {
        switch self {
        case .track: "track"
        case .video: "video"
        case .album: "album"
        case .playlist: "playlist"
        case .artist: "artist"
        case .mix: "mix"
        }
    }
}

/// The slot where a download button goes in a Tidal row, the album and playlist header and the
/// version picker. `label` names the job ("Abbey Road") and `link` is what the core downloads
/// (`track/123`, `album/45`, `playlist/<uuid>`).
///
/// Integration (WS4): replace the body with `DownloadButton(name: label, links: [link])`.
struct DownloadSlot: View {
    let label: String
    let link: String

    var body: some View {
        DownloadButton(name: label, links: [link])
    }
}

/// A Tidal picture: rounded, or round for artists; a symbol while it loads or when there is none.
struct TidalCover: View {
    let url: String?
    let size: CGFloat
    var kind: ItemKind = .album
    var radius: CGFloat?

    var body: some View {
        let corner = radius ?? (kind == .artist ? size / 2 : max(6, size * 0.12))
        ZStack {
            Rectangle().fill(.quaternary)
            Image(systemName: kind.symbol).foregroundStyle(.secondary).font(.system(size: size * 0.35))
            if let url = url.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.clear
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .accessibilityHidden(true)
    }
}

/// `Hi-Res`, `Lossless`, `E`...: a small tag next to a title.
struct QualityBadge: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
    }
}

/// "3 versions" on a card's cover (or in a row): opens the picker.
struct VersionsChip: View {
    let count: Int
    var onCover = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label {
                Text("\(count) versions", tableName: "Browse")
            } icon: {
                Image(systemName: "square.stack.3d.up")
            }
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(onCover ? Color.white : Color.primary)
            .background(onCover ? AnyShapeStyle(Color.black.opacity(0.62)) : AnyShapeStyle(.quaternary), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// One Tidal result. Tracks play (streamed) on tap; albums, artists and playlists open.
/// The trailing slot downloads, or shows the song is on this iPhone.
struct TidalRow: View {
    @Environment(TidalStore.self) private var tidal
    @Environment(PlayerController.self) private var player
    let hit: SearchHit
    /// Plays the list this row belongs to from this row (tracks only).
    var onPlay: () -> Void = {}
    @State private var picker = false

    var body: some View {
        let isTrack = hit.kind == .track
        let playing = isTrack && player.current?.tidalId == hit.id
        let onDevice = tidal.browser.isOnDevice(hit)
        let hasVersions = hit.versions.count > 1
        HStack(spacing: 8) {
            Button {
                Haptics.tap()
                if playing {
                    player.toggle()
                } else if isTrack {
                    onPlay()
                } else {
                    tidal.browser.open(hit)
                }
            } label: {
                HStack(spacing: 12) {
                    TidalCover(url: hit.coverUrl, size: 52, kind: hit.kind)
                        .overlay { if playing { NowPlayingMark() } }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(hit.title)
                                .fontWeight(playing ? .bold : .regular)
                                .foregroundStyle(playing ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                                .lineLimit(1)
                            if hit.explicit { QualityBadge("E") }
                        }
                        HStack(spacing: 6) {
                            if let quality = hit.quality { QualityBadge(quality) }
                            Text(hit.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!isTrack && hit.kind == .video)
            .accessibilityElement(children: .combine)

            if hasVersions { VersionsChip(count: hit.versions.count, onCover: false) { picker = true } }
            if let ms = hit.durationMs {
                Text(Duration.milliseconds(Int64(clamping: ms)).formatted(.time(pattern: .minuteSecond)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if onDevice {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("On this device", tableName: "Browse"))
            } else if hit.kind != .artist {
                DownloadSlot(label: hit.title, link: "\(hit.kind.linkName)/\(hit.id)")
            }
        }
        .contextMenu {
            if isTrack {
                QueueButtons(items: [PlayItem(hit)])
            } else if hasVersions {
                Button { picker = true } label: {
                    Label { Text("Other versions", tableName: "Browse") } icon: { Image(systemName: "square.stack.3d.up") }
                }
            }
        }
        .sheet(isPresented: $picker) {
            AlbumVersionsSheet(title: hit.title, versions: hit.versions, current: nil)
        }
    }
}

/// The ring-less "now playing" mark over a playing row's cover.
struct NowPlayingMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.45))
            Image(systemName: "waveform").foregroundStyle(.white).symbolEffect(.variableColor.iterative)
        }
        .frame(width: 52, height: 52)
    }
}

/// A section of rows (a search result group, top songs): a title and the rows, playing `hits` from the tapped one.
struct TidalSection: View {
    @Environment(PlayerController.self) private var player
    let title: LocalizedStringKey
    let hits: [SearchHit]
    /// Taps on tracks play this (the whole list the page owns); nil: the hits themselves.
    var play: ((Int) -> Void)?

    var body: some View {
        if !hits.isEmpty {
            Section {
                ForEach(Array(hits.enumerated()), id: \.offset) { i, hit in
                    TidalRow(hit: hit) {
                        if let play { play(i) } else { player.play(hits.map(PlayItem.init), at: i) }
                    }
                }
            } header: {
                Text(title, tableName: "Browse")
            }
        }
    }
}

/// Rows of a paged Tidal list. The last rows ask for the next page when they show, and a footer
/// under the list spins, or says why the page failed with a retry.
struct PagedRows: View {
    @Environment(TidalStore.self) private var tidal
    let key: ListKey
    let list: PagedHits
    let play: (Int) -> Void
    /// Rows from the end where the next page is asked for.
    private let ahead = 10

    var body: some View {
        ForEach(Array(list.items.enumerated()), id: \.offset) { i, hit in
            TidalRow(hit: hit) { play(i) }
                .onAppear {
                    if i >= list.items.count - 1 - ahead, list.moreError == nil { tidal.browser.loadMore(key) }
                }
        }
        if !list.complete {
            HStack {
                Spacer()
                if let error = list.moreError {
                    VStack(spacing: 6) {
                        Text("Couldn't load more", tableName: "Browse").foregroundStyle(.red)
                        Text(error).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button { tidal.browser.loadMore(key) } label: { Text("Retry", tableName: "Browse") }
                    }
                } else {
                    ProgressView()
                        .onAppear { tidal.browser.loadMore(key) }
                }
                Spacer()
            }
            .padding(.vertical, 8)
            .listRowSeparator(.hidden)
        }
    }
}

/// Albums / EPs as a horizontal shelf of covers.
struct TidalShelf: View {
    let title: LocalizedStringKey
    let hits: [SearchHit]

    var body: some View {
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title, tableName: "Browse").font(.headline).padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in AlbumCard(hit: hit, width: 140) }
                    }
                    .padding(.horizontal)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        }
    }
}

/// Albums / EPs as a grid of covers, a few per row, so a whole discography reads at a glance
/// (an artist page). `yearOnly`: the caption is the release year (the artist is the page's own).
struct TidalGrid: View {
    let title: LocalizedStringKey
    let hits: [SearchHit]
    var yearOnly = false
    /// Two covers per row on a phone, like Android's artist page.
    private let columns = [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)]

    var body: some View {
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title, tableName: "Browse").font(.headline)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in AlbumCard(hit: hit, yearOnly: yearOnly) }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        }
    }
}

/// "Show all (20)" / "Show less" under a list cut short.
struct ShowAllRow: View {
    let total: Int
    @Binding var expanded: Bool

    var body: some View {
        Button {
            Haptics.tap()
            withAnimation(.snappy) { expanded.toggle() }
        } label: {
            Group {
                if expanded { Text("Show less", tableName: "Browse") } else { Text("Show all (\(total))", tableName: "Browse") }
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderless)
        .listRowSeparator(.hidden)
    }
}

/// An album cover card. Albums Tidal lists several times are one card: a tap opens the default
/// release, the "N versions" chip (or a long press) lists them all. `width` nil: as wide as its
/// grid column.
private struct AlbumCard: View {
    @Environment(TidalStore.self) private var tidal
    let hit: SearchHit
    var width: CGFloat?
    var yearOnly = false
    @State private var picker = false

    var body: some View {
        let hasVersions = hit.versions.count > 1
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .bottomLeading) {
                Button {
                    Haptics.tap()
                    tidal.browser.open(hit)
                } label: {
                    cover
                }
                .buttonStyle(.plain)
                if hasVersions {
                    VersionsChip(count: hit.versions.count) { picker = true }.padding(6)
                }
            }
            HStack(alignment: .top, spacing: 4) {
                Text(hit.title).font(.subheadline).lineLimit(2)
                if hit.explicit { QualityBadge("E").padding(.top, 1) }
            }
            Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
        .contextMenu {
            if hasVersions {
                Button { picker = true } label: { Text("Other versions", tableName: "Browse") }
            }
        }
        .sheet(isPresented: $picker) {
            AlbumVersionsSheet(title: hit.title, versions: hit.versions, current: nil)
        }
    }

    @ViewBuilder private var cover: some View {
        if let width {
            TidalCover(url: hit.coverUrl, size: width, kind: hit.kind, radius: 10)
        } else {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        TidalCover(url: hit.coverUrl, size: geo.size.width, kind: hit.kind, radius: 10)
                    }
                }
        }
    }

    private var caption: String {
        if yearOnly, let year = hit.year { return String(year) }
        return hit.subtitle
    }
}

/// Placeholder rows while a list loads.
struct SkeletonRows: View {
    var round = false
    var count = 8

    var body: some View {
        ForEach(0..<count, id: \.self) { _ in
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: round ? 26 : 8).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 4).frame(width: 160, height: 12)
                    RoundedRectangle(cornerRadius: 4).frame(width: 100, height: 10)
                }
            }
            .foregroundStyle(.quaternary)
            .redacted(reason: .placeholder)
            .listRowSeparator(.hidden)
            .accessibilityHidden(true)
        }
    }
}

/// A list that failed to load, with a retry that spins while it works.
struct LoadFailed: View {
    let message: String
    let retry: @MainActor () async -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(message).foregroundStyle(.red).multilineTextAlignment(.center)
            LoadingButton(action: retry) { Text("Retry", tableName: "Browse") }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .listRowSeparator(.hidden)
    }
}

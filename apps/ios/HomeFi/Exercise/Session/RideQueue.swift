import Foundation

/// What a ride's playlist plays: its entries in order, each as a library file or a Tidal stream; entries
/// that can't play have no item. Android `PlaylistQueue` / `HomePlaylist.queue(localCopy)`.
struct RideQueue {
    let items: [PlayItem]
    /// For each entry of the playlist, its index in `items`, or -1 when it can't play.
    private let itemIndexOfEntry: [Int]

    /// The library copy of a song (its own file, else a file with its ISRC): `LibraryStore.localCopy(path:isrc:)`.
    typealias LocalCopy = (_ path: String?, _ isrc: String?) -> LibraryTrack?

    init(entries: [PlaylistEntry], localCopy: LocalCopy) {
        var items: [PlayItem] = []
        items.reserveCapacity(entries.count)
        var map = [Int](repeating: -1, count: entries.count)
        for (index, entry) in entries.enumerated() {
            guard let item = PlayItem(entry: entry, localCopy: localCopy) else { continue }
            map[index] = items.count
            items.append(item)
        }
        self.items = items
        itemIndexOfEntry = map
    }

    init(playlist: HomePlaylist, localCopy: LocalCopy) {
        self.init(entries: playlist.entries, localCopy: localCopy)
    }

    /// The queue position of entry `entryIndex`, or nil when that entry has nothing to play.
    func startOf(_ entryIndex: Int) -> Int? {
        guard itemIndexOfEntry.indices.contains(entryIndex) else { return nil }
        let item = itemIndexOfEntry[entryIndex]
        return item >= 0 ? item : nil
    }

    /// The playlist entry that queue item `itemIndex` plays (the reverse of `startOf`), or nil.
    func entryOfItem(_ itemIndex: Int) -> Int? {
        itemIndexOfEntry.firstIndex(of: itemIndex)
    }

    /// For each item, the entry (the plan's song) it plays.
    var itemToEntry: [Int] {
        items.indices.map { entryOfItem($0) ?? $0 }
    }
}

extension PlannedSong {
    /// The song as the offline button and the download queue look at it (the record saved rides carry).
    var songSource: RideSongSource {
        RideSongSource(tidalId: entry.tidalId, isrc: entry.isrc, localPath: entry.localPath)
    }
}

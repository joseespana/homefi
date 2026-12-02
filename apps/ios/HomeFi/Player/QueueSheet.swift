import SwiftUI

/// The queue: every song with its cover, the one playing marked, tap to jump to it. Remove and drag
/// to reorder appear when the player supports them (`QueueEditing`).
struct QueueSheet: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .inactive

    private var editor: QueueEditing? { player as QueueEditing? }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(player.queue.enumerated()), id: \.element.id) { i, item in
                        QueueRow(item: item, index: i, playing: i == player.index, loading: i == player.index && player.isLoading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard editMode == .inactive else { return }
                                Haptics.tap()
                                player.skip(to: i)
                            }
                            .accessibilityAddTraits(i == player.index ? [.isSelected] : [])
                            .id(item.id)
                    }
                    .onDelete(perform: editor == nil ? nil : { offsets in
                        for i in offsets.sorted(by: >) { editor?.removeFromQueue(at: i) }
                    })
                    .onMove(perform: editor == nil ? nil : { source, destination in editor?.moveInQueue(from: source, to: destination) })
                }
                .listStyle(.plain)
                .environment(\.editMode, $editMode)
                .overlay {
                    if player.queue.isEmpty {
                        ContentUnavailableView(String(localized: "The queue is empty", table: "Player"), systemImage: "list.bullet")
                    }
                }
                .onAppear { if let current = player.current { proxy.scrollTo(current.id, anchor: .center) } }
            }
            .navigationTitle(Text("Queue", tableName: "Player"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if editor != nil && !player.queue.isEmpty {
                        Button(editMode == .active ? String(localized: "Done", table: "Player") : String(localized: "Edit", table: "Player")) {
                            withAnimation { editMode = editMode == .active ? .inactive : .active }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Done", table: "Player")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct QueueRow: View {
    let item: PlayItem
    let index: Int
    let playing: Bool
    let loading: Bool

    var body: some View {
        HStack(spacing: 12) {
            Cover(item: item, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(playing ? .bold : .regular))
                    .foregroundStyle(playing ? Color.homefiAccent : .primary).lineLimit(1)
                Text([item.artist, item.album].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if loading {
                ProgressView()
            } else if playing {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.homefiAccent)
                    .accessibilityLabel(Text("Now playing", tableName: "Player"))
            } else if let ms = item.durationMs, ms > 0 {
                Text(PlayerClock.text(Double(ms))).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

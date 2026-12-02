import SwiftUI

/// One line for the toast, with an optional button ("Open", "Undo").
struct Note: Identifiable {
    struct Action {
        let label: String
        let run: @MainActor () -> Void
    }

    let id = UUID()
    let text: String
    let action: Action?
}

/// One-line messages shown one after another at the top of the screen (saved, imported, a song
/// skipped, a refused file in plain words). Like Android's `Notes` + the root snackbar.
/// Main actor only: callbacks from Rust threads hop first (`Task { @MainActor in notes.post(...) }`).
@MainActor
@Observable
final class Notes {
    /// The note on screen now.
    private(set) var current: Note?

    @ObservationIgnored private var waiting: [Note] = []
    @ObservationIgnored private var timer: Task<Void, Never>?

    /// How long a note stays; one with a button stays longer so it can be pressed.
    private static let shownFor: Duration = .milliseconds(3_500)
    private static let shownWithActionFor: Duration = .milliseconds(6_000)
    /// Older notes beyond this are dropped: a burst of the same failure must not queue for a minute.
    private static let maxWaiting = 8

    func post(_ text: String, action: Note.Action? = nil) {
        let note = Note(text: text, action: action)
        if current == nil { return show(note) }
        // the same text twice in a row says nothing new
        if current?.text == text || waiting.last?.text == text { return }
        waiting.append(note)
        if waiting.count > Self.maxWaiting { waiting.removeFirst(waiting.count - Self.maxWaiting) }
    }

    /// Closes the note on screen (swiped away or its button pressed) and shows the next one.
    func dismiss() {
        timer?.cancel()
        timer = nil
        current = nil
        if !waiting.isEmpty { show(waiting.removeFirst()) }
    }

    private func show(_ note: Note) {
        current = note
        let shownFor = note.action == nil ? Self.shownFor : Self.shownWithActionFor
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: shownFor)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}

private struct NotesHost: ViewModifier {
    @Environment(Notes.self) private var notes

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let note = notes.current {
                NoteToast(note: note) { notes.dismiss() }
                    .id(note.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: notes.current?.id)
    }
}

private struct NoteToast: View {
    let note: Note
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(note.text).font(.subheadline).lineLimit(3)
            if let action = note.action {
                Spacer(minLength: 0)
                Button(action.label) {
                    action.run()
                    dismiss()
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .gesture(DragGesture(minimumDistance: 8).onEnded { if $0.translation.height < 0 { dismiss() } })
        .onTapGesture { if note.action == nil { dismiss() } }
        .accessibilityAddTraits(.isStaticText)
    }
}

extension View {
    /// Shows `Notes` over this view. RootView has one; a full-screen cover (the ride) adds its own,
    /// since covers hide the root. Every host shows the same note; `Notes` owns its timing.
    func notesHost() -> some View {
        modifier(NotesHost())
    }
}

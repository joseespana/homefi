import SwiftUI

/// One piece of slow work started by a button: `run` starts it unless it is still running (so a
/// button can't be pressed twice) and `active` drives the spinner. Like Android's `LoadingTask`.
/// A view owns it with `@State`; `cancel()` on disappear stops waiting for it.
/// Note: cancelling a Swift task does not stop a Rust call already running (see the FFI notes);
/// the work's own result handling must ignore stale results.
@MainActor
@Observable
final class LoadingTask {
    private(set) var active = false
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Bumped per run, so a cancelled run that ends late doesn't stop the spinner of a newer one.
    @ObservationIgnored private var generation = 0

    func run(_ work: @escaping @MainActor () async -> Void) {
        guard !active else { return }
        active = true
        generation += 1
        let mine = generation
        task = Task { [weak self] in
            await work()
            guard let self, self.generation == mine else { return }
            self.active = false
            self.task = nil
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        active = false
    }
}

/// A button that shows a spinner in place of its label while its async work runs, and can't be
/// pressed again until it ends (José's rule: anything that calls an API or takes time spins).
/// The label stays laid out (hidden) under the spinner so the button keeps its size.
struct LoadingButton<Label: View>: View {
    private let role: ButtonRole?
    private let action: @MainActor () async -> Void
    private let label: Label
    @State private var work = LoadingTask()

    init(role: ButtonRole? = nil, action: @escaping @MainActor () async -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(role: role) {
            Haptics.tap()
            work.run(action)
        } label: {
            label
                .opacity(work.active ? 0 : 1)
                .overlay { if work.active { ProgressView() } }
        }
        .disabled(work.active)
        .accessibilityValue(work.active ? Text("Working…", tableName: "UI") : Text(verbatim: ""))
        .onDisappear { work.cancel() }
    }
}

extension LoadingButton where Label == Text {
    /// `LoadingButton("Test key", tableName: "AI") { await setup.test() }`
    init(_ title: LocalizedStringKey, tableName: String? = nil, role: ButtonRole? = nil,
         action: @escaping @MainActor () async -> Void) {
        self.init(role: role, action: action) { Text(title, tableName: tableName) }
    }
}

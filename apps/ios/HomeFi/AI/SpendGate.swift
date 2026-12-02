import Foundation

/// "Ask before spending": every AI action asks the core's guard first (`aiSpendCheck`). A confirmation or
/// the "limit reached" notice is published in `ask` for `SpendGateDialog` to show; the action waits for the
/// answer. The core also enforces the monthly limit on every AI call, so this is the friendly part, not the
/// only one.
@MainActor
@Observable
final class SpendGate: SpendGating {
    /// What the dialog shows; `SpendGate.answer` completes it with the user's choice.
    @MainActor
    final class Ask: Identifiable {
        enum Kind { case confirm, blocked }
        let id = UUID()
        let kind: Kind
        let title: String
        let text: String
        private var result: Bool?
        private var waiting: CheckedContinuation<Bool, Never>?

        init(kind: Kind, title: String, text: String) {
            self.kind = kind
            self.title = title
            self.text = text
        }

        /// Only the first answer counts.
        func complete(_ yes: Bool) {
            guard result == nil else { return }
            result = yes
            waiting?.resume(returning: yes)
            waiting = nil
        }

        fileprivate func answer() async -> Bool {
            await withCheckedContinuation { continuation in
                if let result { continuation.resume(returning: result) } else { waiting = continuation }
            }
        }
    }

    /// The question on screen, if any.
    private(set) var ask: Ask?

    @ObservationIgnored private let ai: AiReadiness
    /// One question at a time: a second action waits for the first answer.
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var queue: [CheckedContinuation<Void, Never>] = []

    init(ai: AiReadiness) {
        self.ai = ai
    }

    /// true when `feature` may start. No AI set up (nothing will be spent) or a failed check (the core still
    /// guards) never stops the user.
    func allow(_ feature: AiFeature) async -> Bool {
        guard ai.hasProvider else { return true }
        let language = Language.tag
        let decision = await Task.detached { aiSpendCheck(feature: feature, language: language) }.value
        switch decision {
        case .allow:
            return true
        case let .confirm(_, _, title, text):
            return await show(Ask(kind: .confirm, title: title, text: text))
        case let .blocked(_, _, title, text):
            _ = await show(Ask(kind: .blocked, title: title, text: text))
            return false
        }
    }

    /// The dialog's answer (OK on a blocked notice is `false`: nothing starts).
    func answer(_ yes: Bool) {
        guard let question = ask else { return }
        ask = nil
        question.complete(yes)
    }

    private func show(_ question: Ask) async -> Bool {
        await acquire()
        defer { release() }
        ask = question
        let yes = await withTaskCancellationHandler {
            await question.answer()
        } onCancel: {
            // the action was cancelled while asking: the dialog goes, the answer is no
            Task { @MainActor in question.complete(false) }
        }
        if ask === question { ask = nil }
        return yes
    }

    private func acquire() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { queue.append($0) }
    }

    private func release() {
        if queue.isEmpty { busy = false } else { queue.removeFirst().resume() }
    }
}

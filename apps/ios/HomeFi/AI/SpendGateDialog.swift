import SwiftUI

/// The "ask before spending" dialog: whatever `SpendGate` is asking, over every screen.
/// The integrator attaches it once at the root: `.spendGateDialog(model.spendGate)`.
private struct SpendGateDialog: ViewModifier {
    let gate: SpendGate

    func body(content: Content) -> some View {
        content.alert(
            gate.ask?.title ?? "",
            isPresented: Binding(get: { gate.ask != nil }, set: { shown in if !shown { gate.answer(false) } }),
            presenting: gate.ask
        ) { question in
            switch question.kind {
            case .confirm:
                Button(String(localized: "spend_continue", table: "AI")) { gate.answer(true) }
                Button(String(localized: "cancel", table: "AI"), role: .cancel) { gate.answer(false) }
            case .blocked:
                Button(String(localized: "spend_ok", table: "AI"), role: .cancel) { gate.answer(false) }
            }
        } message: { question in
            Text(question.text)
        }
    }
}

extension View {
    /// Shows the spend gate's question (a confirmation or the monthly-limit notice) over this view.
    func spendGateDialog(_ gate: SpendGate) -> some View {
        modifier(SpendGateDialog(gate: gate))
    }
}

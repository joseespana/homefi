import SwiftUI

/// Settings → AI → Spending: this month, per feature, the guard ("ask before spending" and the monthly
/// limit) and the history. The core's ledger is read and changed off the main thread.
struct AiSpendingSettingsView: View {
    @Environment(AiSettingsStore.self) private var settings
    @Environment(AiSetup.self) private var setup

    @State private var summary: AiSpendSummary?
    @State private var balance = BalanceState.idle
    @State private var shown = Self.historyPage
    @State private var confirmClear = false
    @State private var clearing = LoadingTask()

    /// "Ask only above": the amounts offered (USD), the same on every platform.
    private static let askAbovePresetsUsd: [Double] = [0.01, 0.05, 0.10, 0.25, 0.50, 1.0]
    /// Monthly limits offered (USD).
    private static let limitPresetsUsd: [Double] = [1.0, 2.0, 5.0, 10.0, 20.0, 50.0]
    /// What the limit starts at when it is turned on (core `DEFAULT_MONTHLY_LIMIT_USD`).
    private static let defaultLimitUsd = 5.0
    /// History rows shown at first, and added by "Show more".
    private static let historyPage = 20
    /// The provider whose balance can be asked for.
    private static let openRouterId = "openrouter"

    private enum BalanceState: Equatable {
        case idle, known(String), notSaid, failed(String)
    }

    private var guardNow: AiSpendGuard {
        summary?.guard ?? AiSpendGuard(ask: .never, askAboveUsd: Self.askAbovePresetsUsd[2], monthlyLimitUsd: nil)
    }

    var body: some View {
        Form {
            monthSection
            guardSection
            historySection
        }
        .navigationTitle(Text("spend_title", tableName: "AI"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .confirmationDialog(
            String(localized: "spend_clear_title", table: "AI"), isPresented: $confirmClear, titleVisibility: .visible
        ) {
            Button(String(localized: "spend_clear", table: "AI"), role: .destructive) {
                clearing.run {
                    await Task.detached { try? aiSpendingClear() }.value
                    shown = Self.historyPage
                    await refresh()
                }
            }
        } message: {
            Text("spend_clear_text", tableName: "AI")
        }
    }

    // MARK: sections

    private var monthSection: some View {
        Section {
            LabeledContent {
                Text(summary?.monthText ?? "—").font(.title3.weight(.semibold))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("spend_month", tableName: "AI")
                    if let summary {
                        Text(monthHint(summary)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if settings.provider == Self.openRouterId { balanceRow }
            let features = summary?.features ?? []
            if summary != nil && features.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("spend_nothing", tableName: "AI")
                    Text("spend_nothing_hint", tableName: "AI").font(.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(features, id: \.feature) { f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.label)
                    Text(f.text).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("spend_title", tableName: "AI")
        } footer: {
            Text("spend_intro", tableName: "AI")
        }
    }

    private var balanceRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("spend_balance", tableName: "AI")
                Text(balanceHint).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            LoadingButton { await checkBalance() } label: { Text("spend_balance_check", tableName: "AI") }
                .buttonStyle(.bordered)
        }
    }

    private var balanceHint: String {
        switch balance {
        case .idle: String(localized: "spend_balance_hint", table: "AI")
        case let .known(text): String(localized: "spend_balance_left \(text)", table: "AI")
        case .notSaid: String(localized: "spend_balance_unknown", table: "AI")
        case let .failed(message): message
        }
    }

    private var guardSection: some View {
        let g = guardNow
        return Section {
            Picker(selection: Binding(get: { g.ask }, set: { var next = g; next.ask = $0; setGuard(next) })) {
                Text("spend_ask_never", tableName: "AI").tag(AiAskMode.never)
                Text("spend_ask_always", tableName: "AI").tag(AiAskMode.always)
                Text("spend_ask_above", tableName: "AI").tag(AiAskMode.above)
            } label: {
                Text("spend_ask", tableName: "AI")
            }
            .pickerStyle(.segmented)
            Text(askHint(g.ask)).font(.footnote).foregroundStyle(.secondary)

            if g.ask == .above {
                amountPicker(
                    title: String(localized: "spend_ask_above_amount \(aiUsdText(usd: g.askAboveUsd))", table: "AI"),
                    presets: Self.askAbovePresetsUsd, current: g.askAboveUsd
                ) { var next = g; next.askAboveUsd = $0; setGuard(next) }
            }

            Toggle(isOn: Binding(
                get: { g.monthlyLimitUsd != nil },
                set: { on in var next = g; next.monthlyLimitUsd = on ? Self.defaultLimitUsd : nil; setGuard(next) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("spend_limit", tableName: "AI")
                    Text("spend_limit_hint", tableName: "AI").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let limit = g.monthlyLimitUsd {
                amountPicker(
                    title: String(localized: "spend_limit_amount \(aiUsdText(usd: limit))", table: "AI"),
                    presets: Self.limitPresetsUsd, current: limit
                ) { var next = g; next.monthlyLimitUsd = $0; setGuard(next) }
            }
        } header: {
            Text("spend_guard_title", tableName: "AI")
        } footer: {
            Text("spend_guard_intro", tableName: "AI")
        }
    }

    private func amountPicker(title: String, presets: [Double], current: Double,
                              onSelect: @escaping (Double) -> Void) -> some View {
        Picker(title, selection: Binding(get: { current }, set: onSelect)) {
            // a value from another platform that is not a preset still shows, selected
            ForEach(presets.contains(current) ? presets : (presets + [current]).sorted(), id: \.self) {
                Text(aiUsdText(usd: $0)).tag($0)
            }
        }
    }

    private var historySection: some View {
        Section {
            let history = summary?.history ?? []
            if history.isEmpty {
                Text("spend_history_empty", tableName: "AI").foregroundStyle(.secondary)
            } else {
                ForEach(history.prefix(shown), id: \.id) { HistoryRow(item: $0) }
                if history.count > shown {
                    Button {
                        shown += Self.historyPage
                    } label: {
                        Text(String(localized: "spend_more \(history.count - shown)", table: "AI"))
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("spend_clear", tableName: "AI")
                        Text("spend_clear_hint", tableName: "AI").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if clearing.active {
                        ProgressView()
                    } else {
                        Button(role: .destructive) { confirmClear = true } label: {
                            Text("spend_clear", tableName: "AI")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        } header: {
            Text("spend_history", tableName: "AI")
        }
    }

    // MARK: work

    private func monthHint(_ s: AiSpendSummary) -> String {
        let actions = String(localized: "spend_month_actions \(Int(s.monthActions))", table: "AI")
        guard s.monthUnknown > 0 else { return actions }
        return actions + " · " + String(localized: "spend_month_unknown \(Int(s.monthUnknown))", table: "AI")
    }

    private func askHint(_ mode: AiAskMode) -> String {
        switch mode {
        case .never: String(localized: "spend_ask_never_hint", table: "AI")
        case .always: String(localized: "spend_ask_always_hint", table: "AI")
        case .above: String(localized: "spend_ask_above_hint", table: "AI")
        }
    }

    private func refresh() async {
        let language = Language.tag
        let fresh = await Task.detached { aiSpendingSummary(language: language) }.value
        summary = fresh
    }

    private func setGuard(_ next: AiSpendGuard) {
        summary?.guard = next   // shown at once; the core's answer replaces it
        Task {
            await Task.detached { try? aiSpendingSetGuard(guard: next) }.value
            await refresh()
        }
    }

    /// Asks the provider what's left (read-only, spends nothing).
    private func checkBalance() async {
        guard let ready = setup.ready() else { balance = .notSaid; return }
        do {
            if let left = try await aiBalance(config: ready.config, apiKey: ready.key) {
                balance = .known(aiUsdText(usd: left))
            } else {
                balance = .notSaid
            }
        } catch {
            balance = .failed(Humane.message(for: error))
        }
    }
}

private struct HistoryRow: View {
    let item: AiSpendItem
    var body: some View {
        let unknown = item.costKind == .unknown
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                Text(line).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Text(item.costText)
                .font(.subheadline.weight(unknown ? .regular : .semibold))
                .foregroundStyle(unknown ? Color.secondary : Color.primary)
        }
    }

    /// "Nov 16, 9:41 PM · model · 3 calls · 12.3k tokens".
    private var line: String {
        let when = Date(timeIntervalSince1970: Double(item.atMs) / 1000).formatted(date: .abbreviated, time: .shortened)
        return when + " · " + item.detail
    }
}

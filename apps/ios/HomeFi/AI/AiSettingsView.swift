import SwiftUI

/// Settings → AI: provider, key (Keychain), model and server, with the privacy note.
/// Needs `AiSetup` and `AiSettingsStore` in the environment (and `.navigationDestination` is its own link
/// to the spending page). A typed key is used for the call and then dropped; the saved one is read from the
/// Keychain right before each call and never shown.
struct AiSettingsView: View {
    @Environment(AiSetup.self) private var setup
    @Environment(AiSettingsStore.self) private var settings

    var body: some View {
        Form {
            Section {
                providerRow(name: String(localized: "ai_none", table: "AI"), status: nil, badge: nil,
                            hint: "", selected: setup.chosen == nil) { settings.select(provider: "") }
                ForEach(setup.providers, id: \.id) { info in
                    providerRow(name: info.name, status: status(of: info), badge: info.badge, hint: info.hint,
                                selected: setup.chosen?.id == info.id) { settings.select(provider: info.id) }
                }
            } header: {
                Text("ai_provider", tableName: "AI")
            } footer: {
                Text("ai_used_for", tableName: "AI")
            }

            if let info = setup.chosen {
                ProviderSetup(info: info).id(info.id)
            }

            Section {
                Label {
                    Text(String(localized: "ai_privacy \(setup.chosen?.name ?? String(localized: "ai_privacy_provider", table: "AI"))", table: "AI"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "lock").foregroundStyle(.secondary)
                }
            }

            Section {
                NavigationLink {
                    AiSpendingSettingsView()
                } label: {
                    Label(String(localized: "ai_spending_link", table: "AI"), systemImage: "banknote")
                }
            }
        }
        .navigationTitle(Text("settings_ai", tableName: "AI"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func status(of info: AiProviderInfo) -> String {
        if !info.needsKey { return String(localized: "ai_key_not_needed", table: "AI") }
        return setup.keys.has(info.id)
            ? String(localized: "ai_key_saved", table: "AI")
            : String(localized: "ai_key_missing", table: "AI")
    }

    private func providerRow(name: String, status: String?, badge: AiProviderBadge?, hint: String,
                             selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(name).foregroundStyle(.primary)
                        if let badge { BadgeView(text: badge.label) }
                    }
                    if !hint.isEmpty { Text(hint).font(.footnote).foregroundStyle(.secondary) }
                    if let status { Text(status).font(.caption).foregroundStyle(Color.accentColor) }
                }
                Spacer(minLength: 8)
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct BadgeView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .foregroundStyle(Color.accentColor)
    }
}

private extension AiProviderBadge {
    var label: String {
        switch self {
        case .recommended: String(localized: "ai_badge_recommended", table: "AI")
        case .cheapest: String(localized: "ai_badge_cheapest", table: "AI")
        case .oneKeyForAll: String(localized: "ai_badge_one_key", table: "AI")
        case .privateLocal: String(localized: "ai_badge_private_local", table: "AI")
        }
    }
}

/// What a key check or a save did.
private enum KeyStatus: Equatable {
    case idle, works, saved, saveFailed
    case failed(String)
}

/// The sections for the chosen provider: connection (address and key) and model.
private struct ProviderSetup: View {
    let info: AiProviderInfo
    @Environment(AiSetup.self) private var setup
    @Environment(AiSettingsStore.self) private var settings
    @Environment(\.openURL) private var openURL

    /// Only lives while this page is open; never saved, never put in a notification or log.
    @State private var typed = ""
    @State private var replacing = false
    @State private var removing = false
    @State private var url = ""
    @State private var status = KeyStatus.idle
    @State private var models: [ModelInfo]?
    @State private var defaultModel: String?
    @State private var modelsError: String?

    private var hasKey: Bool { setup.keys.has(info.id) }
    private var canCall: Bool { !info.needsKey || hasKey || !typed.trimmingCharacters(in: .whitespaces).isEmpty }
    private var model: String { settings.models[info.id] ?? "" }
    private var isCustomRequired: Bool { if case .openAiCompatible = info.provider { true } else { false } }

    var body: some View {
        connection
        modelSection
    }

    // MARK: connection

    private var connection: some View {
        Section {
            if let key = URL(string: info.keyUrl), !info.keyUrl.isEmpty {
                Button { openURL(key) } label: {
                    HStack {
                        Text("ai_get_key", tableName: "AI")
                        Spacer()
                        Image(systemName: "arrow.up.right.square").foregroundStyle(.secondary)
                    }
                }
            }

            if info.customBaseUrl {
                VStack(alignment: .leading, spacing: 4) {
                    TextField(text: $url, prompt: Text(info.defaultBaseUrl)) {
                        Text("ai_base_url", tableName: "AI")
                    }
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: url) { _, new in
                        settings.setBaseUrl(new, for: info.id)
                        models = nil
                        status = .idle
                    }
                    Text(isCustomRequired
                         ? String(localized: "ai_base_url_required", table: "AI")
                         : String(localized: "ai_base_url_hint \(info.defaultBaseUrl)", table: "AI"))
                        .font(.footnote)
                        .foregroundStyle(isCustomRequired && url.isEmpty ? Color.red : Color.secondary)
                }
            }

            if info.needsKey { keyRows }

            LoadingButton { await test() } label: { Text("ai_test", tableName: "AI") }
                .disabled(!canCall)

            if let (text, isError) = statusLine {
                Text(text).font(.footnote).foregroundStyle(isError ? Color.red : Color.secondary)
            }
        } header: {
            Text("settings_ai_connection", tableName: "AI")
        }
        .onAppear { url = settings.baseUrls[info.id] ?? "" }
        .confirmationDialog(
            String(localized: "ai_remove_confirm \(info.name)", table: "AI"),
            isPresented: $removing, titleVisibility: .visible
        ) {
            Button(String(localized: "ai_remove", table: "AI"), role: .destructive) {
                setup.keys.remove(info.id)
                typed = ""
                replacing = false
                status = .idle
                models = nil
            }
        }
    }

    @ViewBuilder
    private var keyRows: some View {
        if hasKey && !replacing {
            // a saved key is never shown back, only that it exists
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ai_key_saved", tableName: "AI")
                        Text("ai_key_hidden", tableName: "AI").font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
            }
            Button { replacing = true } label: { Text("ai_replace", tableName: "AI") }
            Button(role: .destructive) { removing = true } label: { Text("ai_remove", tableName: "AI") }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                SecureField(text: $typed) { Text("ai_key", tableName: "AI") }
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text(hasKey ? "ai_key_replace" : "ai_key_missing", tableName: "AI")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                Haptics.notify(.success)
                let ok = setup.keys.put(info.id, key: typed)
                typed = ""
                replacing = false
                models = nil
                status = ok ? .saved : .saveFailed
            } label: { Text("ai_save", tableName: "AI") }
                .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            if replacing {
                Button { typed = ""; replacing = false } label: { Text("ai_cancel_replace", tableName: "AI") }
            }
        }
    }

    private var statusLine: (String, Bool)? {
        switch status {
        case .idle: nil
        case .works: (String(localized: "ai_test_ok", table: "AI"), false)
        case .saved: (String(localized: "ai_saved", table: "AI"), false)
        case .saveFailed: (String(localized: "ai_save_failed", table: "AI"), true)
        case let .failed(message): (message, true)
        }
    }

    private func test() async {
        let config = setup.config(info)
        let key = setup.key(for: info, typed: typed)
        do {
            try await aiTestKey(config: config, apiKey: key)
            status = .works
        } catch {
            status = .failed(Humane.message(for: error))
        }
    }

    // MARK: model

    private var modelSection: some View {
        Section {
            let autoName = defaultModel ?? info.defaultModel
            let autoLabel = autoName.map { String(localized: "ai_model_auto_named \($0)", table: "AI") }
                ?? String(localized: "ai_model_auto", table: "AI")
            LabeledContent {
                Text(model.isEmpty ? autoLabel : model).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            } label: {
                Text("ai_model", tableName: "AI")
            }
            if let models {
                modelRow(autoLabel, selected: model.isEmpty) { settings.setModel("", for: info.id) }
                // the recommended ones first, small ones last
                ForEach(models.sorted(by: Self.modelOrder), id: \.id) { m in
                    modelRow(chipText(m), selected: model == m.id) { settings.setModel(m.id, for: info.id) }
                }
                if models.first(where: { $0.id == model })?.small == true {
                    Text("ai_model_small_warning", tableName: "AI").font(.footnote).foregroundStyle(.red)
                }
            } else {
                LoadingButton { await loadModels() } label: { Text("ai_models_load", tableName: "AI") }
                    .disabled(!canCall)
            }
            if let modelsError { Text(modelsError).font(.footnote).foregroundStyle(.red) }
        } header: {
            Text("settings_ai_model", tableName: "AI")
        }
    }

    private static func modelOrder(_ a: ModelInfo, _ b: ModelInfo) -> Bool {
        func rank(_ m: ModelInfo) -> [Int] { [m.recommended ? 0 : 1, m.economical ? 0 : 1, m.small ? 1 : 0] }
        return rank(a).lexicographicallyPrecedes(rank(b))
    }

    private func modelRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "Claude Sonnet · recommended", "Llama 8B · small".
    private func chipText(_ m: ModelInfo) -> String {
        var parts = [m.name.isEmpty ? m.id : m.name]
        if m.recommended { parts.append(String(localized: "ai_model_recommended", table: "AI")) }
        if m.economical { parts.append(String(localized: "ai_model_economical", table: "AI")) }
        if m.small { parts.append(String(localized: "ai_model_small", table: "AI")) }
        return parts.joined(separator: " · ")
    }

    private func loadModels() async {
        modelsError = nil
        var config = setup.config(info)
        config.model = ""
        let key = setup.key(for: info, typed: typed)
        do {
            let list = try await aiListModels(config: config, apiKey: key)
            defaultModel = try? await aiDefaultModel(config: config, apiKey: key)
            models = list
        } catch {
            modelsError = Humane.message(for: error)
        }
    }
}

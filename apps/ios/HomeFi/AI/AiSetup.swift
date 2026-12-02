import Foundation

/// The AI the assistant would use: provider info from the core, the user's choices from
/// `AiSettingsStore` and the key from `KeyVault`, passed apart from every record.
@MainActor
@Observable
final class AiSetup: AiReadiness {
    @ObservationIgnored let settings: AiSettingsStore
    @ObservationIgnored let keys: KeyVault
    /// Every provider the core knows, with names, hints and key pages in the phone's language.
    @ObservationIgnored let providers: [AiProviderInfo]

    init(settings: AiSettingsStore, keys: KeyVault) {
        self.settings = settings
        self.keys = keys
        providers = aiProvidersIn(language: Language.tag)
    }

    func provider(_ id: String) -> AiProviderInfo? { providers.first { $0.id == id } }

    /// The chosen provider, if any.
    var chosen: AiProviderInfo? { provider(settings.provider) }

    /// Provider, model and address for `info` as the user set them (no key).
    func config(_ info: AiProviderInfo) -> AiConfig {
        let base = settings.baseUrls[info.id].flatMap { $0.isEmpty ? nil : $0 }
        let provider: AiProvider
        if case .openAiCompatible = info.provider {
            provider = .openAiCompatible(baseUrl: base ?? info.defaultBaseUrl)
        } else {
            provider = info.provider
        }
        return AiConfig(provider: provider, model: settings.models[info.id] ?? "", baseUrl: base)
    }

    /// The key to call with: what was typed, else the saved one; nil when the provider needs none.
    func key(for info: AiProviderInfo, typed: String = "") -> String? {
        guard info.needsKey else { return nil }
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? keys.get(info.id) : trimmed
    }

    /// What the assistant needs to talk to an AI, or nil for the guided wizard: a provider picked, its
    /// key saved when it needs one, an address for a custom server.
    func ready() -> AiReady? {
        guard let info = chosen else { return nil }
        var key: String?
        if info.needsKey {
            guard let saved = keys.get(info.id) else { return nil }
            key = saved
        }
        if case .openAiCompatible = info.provider, (settings.baseUrls[info.id] ?? "").isEmpty { return nil }
        return AiReady(info: info, config: config(info), key: key)
    }

    var hasProvider: Bool { ready() != nil }
}

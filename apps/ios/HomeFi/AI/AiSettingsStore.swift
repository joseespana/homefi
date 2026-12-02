import Foundation

/// What the user chose for the AI, saved under the Android keys: `ai_provider` (a provider id, empty =
/// none), `ai_models` and `ai_base_urls` (JSON objects, provider id -> text). No key lives here.
@MainActor
@Observable
final class AiSettingsStore {
    @ObservationIgnored private let defaults: UserDefaults

    /// Provider id; empty means "none (guided questions)".
    private(set) var provider: String
    /// Chosen model per provider id; a missing or empty entry means Automatic.
    private(set) var models: [String: String]
    /// Custom address per provider id.
    private(set) var baseUrls: [String: String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        provider = defaults.string(forKey: Self.providerKey) ?? ""
        models = Self.map(defaults.string(forKey: Self.modelsKey))
        baseUrls = Self.map(defaults.string(forKey: Self.baseUrlsKey))
    }

    func select(provider id: String) {
        provider = id
        defaults.set(id, forKey: Self.providerKey)
    }

    func setModel(_ model: String, for providerId: String) {
        if model.isEmpty { models.removeValue(forKey: providerId) } else { models[providerId] = model }
        defaults.set(Self.json(models), forKey: Self.modelsKey)
    }

    func setBaseUrl(_ url: String, for providerId: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { baseUrls.removeValue(forKey: providerId) } else { baseUrls[providerId] = trimmed }
        defaults.set(Self.json(baseUrls), forKey: Self.baseUrlsKey)
    }

    private static let providerKey = "ai_provider"
    private static let modelsKey = "ai_models"
    private static let baseUrlsKey = "ai_base_urls"

    private static func map(_ text: String?) -> [String: String] {
        guard let data = text?.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return decoded
    }

    private static func json(_ map: [String: String]) -> String {
        guard let data = try? JSONEncoder().encode(map) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

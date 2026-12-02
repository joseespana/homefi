import Foundation
import Security

/// The user's AI keys, one per provider id, in the iOS Keychain (`kSecClassGenericPassword`, service
/// `com.perseusoft.homefi.ai`, account = provider id). They are readable after the first unlock and
/// never leave this device (no iCloud sync, no backup to another device). A key is read right before a
/// call and never logged, printed or shown back: the UI only learns which providers have one (`saved`).
@MainActor
@Observable
final class KeyVault {
    private nonisolated static let service = "com.perseusoft.homefi.ai"

    /// Provider ids that have a key.
    private(set) var saved: Set<String>

    init() {
        saved = Self.accounts()
    }

    func has(_ providerId: String) -> Bool { saved.contains(providerId) }

    /// The key, or nil when there is none or it can't be read.
    func get(_ providerId: String) -> String? {
        var query = Self.base(providerId)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves `key` (trimmed) for `providerId`; false when the Keychain refused (nothing changes then).
    @discardableResult
    func put(_ providerId: String, key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        let query = Self.base(providerId)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { return false }
        saved.insert(providerId)
        return true
    }

    func remove(_ providerId: String) {
        SecItemDelete(Self.base(providerId) as CFDictionary)
        saved.remove(providerId)
    }

    private nonisolated static func base(_ providerId: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: providerId,
        ]
    }

    private nonisolated static func accounts() -> Set<String> {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecReturnAttributes: true,
            kSecMatchLimit: kSecMatchLimitAll,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        return Set(items.compactMap { $0[kSecAttrAccount as String] as? String })
    }
}

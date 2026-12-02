import Foundation

/// The last things searched for (newest first), kept on the device. Like Android's `RecentSearches`.
@MainActor
@Observable
final class RecentSearches {
    nonisolated static let max = 8
    nonisolated private static let key = "recent_searches_items"
    nonisolated private static let separator = "\n"

    private(set) var items: [String]
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.key) ?? ""
        items = Array(saved.components(separatedBy: Self.separator).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.prefix(Self.max))
    }

    func add(_ query: String) {
        let next = Self.remember(items, query)
        guard next != items else { return }
        items = next
        defaults.set(next.joined(separator: Self.separator), forKey: Self.key)
    }

    func clear() {
        items = []
        defaults.removeObject(forKey: Self.key)
    }

    /// `query` first, an older copy of it gone (case-insensitive), at most `max` kept.
    nonisolated static func remember(_ list: [String], _ query: String) -> [String] {
        let q = query.replacingOccurrences(of: separator, with: " ").trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return list }
        return Array(([q] + list.filter { $0.caseInsensitiveCompare(q) != .orderedSame }).prefix(max))
    }
}

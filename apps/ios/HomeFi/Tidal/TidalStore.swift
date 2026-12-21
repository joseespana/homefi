import Foundation
import UIKit

/// The Tidal session: the personal-use notice, device login, and the browsing state (`browser`, `prefs`).
@MainActor
@Observable
final class TidalStore {
    /// The version of the notice text people accept. Same number and key as Android
    /// (`TIDAL_TERMS_VERSION`); raise it when the text changes so everyone reads it again.
    nonisolated static let termsVersion = 1
    nonisolated static let termsKey = "tidal_terms_accepted"
    nonisolated static let termsAtKey = "tidal_terms_accepted_at"

    private(set) var account: Account?
    private(set) var login: DeviceLogin?
    /// The login code is being asked for (the Connect button spins).
    private(set) var connecting = false
    var error: String?
    /// The current notice was accepted (the key holds the accepted version, 0 = never).
    private(set) var termsAccepted: Bool
    /// When it was accepted, for Settings.
    private(set) var termsAcceptedAt: Date?

    let prefs: TidalPrefs
    let browser: TidalBrowser

    @ObservationIgnored private let engine: HomefiEngine?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    /// Set when the app comes back from Safari, to check the login right away.
    @ObservationIgnored private var wake: CheckedContinuation<Void, Never>?

    init(engine: HomefiEngine?) {
        self.engine = engine
        let d = UserDefaults.standard
        termsAccepted = d.integer(forKey: Self.termsKey) >= Self.termsVersion
        let at = d.double(forKey: Self.termsAtKey)
        termsAcceptedAt = at > 0 ? Date(timeIntervalSince1970: at / 1000) : nil
        prefs = TidalPrefs(engine: engine)
        browser = TidalBrowser(engine: engine, prefs: prefs)
        account = engine?.account()
        prefs.onAlbumVersionsChanged = { [browser] in browser.albumVersionsChanged() }
        prefs.onArtistOrderChanged = { [browser] in browser.artistOrderChanged() }
    }

    /// "I understand and accept": remembered with its version and time, like Android's `acceptTerms()`.
    func acceptTerms() {
        let d = UserDefaults.standard
        d.set(Self.termsVersion, forKey: Self.termsKey)
        d.set(Date().timeIntervalSince1970 * 1000, forKey: Self.termsAtKey)
        termsAccepted = true
        termsAcceptedAt = Date()
    }

    /// Opens tidal.com in Safari with the code and waits for the user to approve it. Never before
    /// the notice was accepted (the owner's rule), even if a view forgot to ask.
    func startLogin() async {
        guard let engine, termsAccepted, !connecting, login == nil else { return }
        connecting = true
        error = nil
        defer { connecting = false }
        do {
            let d = try await engine.startLogin()
            login = d
            pollTask = Task { [weak self] in await self?.poll(d) }
            if let url = URL(string: d.url.hasPrefix("http") ? d.url : "https://\(d.url)") {
                await UIApplication.shared.open(url)
            }
        } catch {
            login = nil
            self.error = Humane.message(for: error)
        }
    }

    private func poll(_ d: DeviceLogin) async {
        guard let engine else { return }
        let deadline = Date().addingTimeInterval(TimeInterval(d.expiresInSecs))
        // `login` is cleared by Cancel, which ends the loop
        while login != nil, Date() < deadline {
            await pause(seconds: Double(d.intervalSecs))
            // a network hiccup (or a request iOS froze while Safari was in front) is not fatal
            guard login != nil, let state = try? await engine.pollLogin(deviceCode: d.deviceCode) else { continue }
            switch state {
            case .success:
                login = nil
                account = engine.account()
                return
            case .expired:
                login = nil
            case .pending:
                continue
            }
        }
        login = nil
    }

    func cancelLogin() {
        login = nil
        pollTask = nil
        checkNow()
    }

    /// The app is in front again: look at the login now instead of waiting.
    func checkNow() {
        wake?.resume()
        wake = nil
    }

    private func pause(seconds: Double) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            wake = c
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                checkNow()
            }
        }
    }

    func logout() async {
        try? await engine?.logout()
        account = nil
        browser.reset()
    }

    func search(_ q: String) async throws -> SearchResults? {
        guard let engine, account != nil, !q.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return try await Task.detached(priority: .userInitiated) { try await engine.search(query: q) }.value
    }
}

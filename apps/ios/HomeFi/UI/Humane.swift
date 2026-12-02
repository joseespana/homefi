import Foundation

/// Errors as people read them: plain words in the phone's language, never a class name, URL or code.
/// The core's errors come already worded (in the language given to `setLanguage`); the phone's own
/// network errors are worded here. Same rules as Android's `Humane`.
enum Humane {
    static func message(for error: Error) -> String {
        if let core = error as? HomefiError {
            let text = core.message.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? generic : text
        }
        if let url = error as? URLError { return message(for: url.code) }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return message(for: URLError.Code(rawValue: ns.code)) }
        // our own errors are already worded; anything else gets a plain line
        if let local = error as? LocalizedError, let text = local.errorDescription, !looksTechnical(text) { return text }
        return generic
    }

    private static func message(for code: URLError.Code) -> String {
        switch code {
        case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed,
             .internationalRoamingOff:
            String(localized: "No internet connection. Check your Wi-Fi or data and try again.", table: "UI")
        case .timedOut:
            String(localized: "It's taking too long to answer. Try again in a moment.", table: "UI")
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot, .clientCertificateRejected:
            String(localized: "Couldn't connect safely. Check that the date and time of your device are right, or try another Wi-Fi.", table: "UI")
        case .networkConnectionLost:
            String(localized: "The connection dropped. Try again.", table: "UI")
        default:
            generic
        }
    }

    static var generic: String { String(localized: "Something went wrong. Try again.", table: "UI") }

    private static func looksTechnical(_ text: String) -> Bool {
        text.isEmpty || text.contains("://") || text.contains("Error Domain") || text.contains("error ")
    }
}

extension HomefiError {
    /// The worded message the core sent with this error.
    var message: String {
        switch self {
        case .NotLoggedIn(let message), .InvalidLink(let message), .Failed(let message), .Unplayable(let message):
            message
        }
    }
}

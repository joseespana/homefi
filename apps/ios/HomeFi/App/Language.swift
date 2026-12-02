import Foundation

/// The phone's language as the core wants it (`es`, `es-MX`, `en-US`...): core messages, AI answers,
/// album-version labels. Same as Android's `languageTag()`.
enum Language {
    static var tag: String { Locale.current.identifier(.bcp47) }
}

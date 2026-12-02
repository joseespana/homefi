import Foundation

/// Genres of the setup chips: the core and Tidal search by the token (English), the chip shows the label.
enum RideGenre: CaseIterable {
    case rock, metal, pop, dance, hipHop, latin, funk, eighties, indie, punk

    var token: String {
        switch self {
        case .rock: "rock"
        case .metal: "metal"
        case .pop: "pop"
        case .dance: "dance"
        case .hipHop: "hip-hop"
        case .latin: "latin"
        case .funk: "funk"
        case .eighties: "80s"
        case .indie: "indie"
        case .punk: "punk"
        }
    }

    var label: String {
        switch self {
        case .rock: ex("ex_genre_rock")
        case .metal: ex("ex_genre_metal")
        case .pop: ex("ex_genre_pop")
        case .dance: ex("ex_genre_dance")
        case .hipHop: ex("ex_genre_hip_hop")
        case .latin: ex("ex_genre_latin")
        case .funk: ex("ex_genre_funk")
        case .eighties: ex("ex_genre_80s")
        case .indie: ex("ex_genre_indie")
        case .punk: ex("ex_genre_punk")
        }
    }

    static func of(token: String) -> RideGenre? { allCases.first { $0.token == token } }
}

extension Popularity {
    var displayName: String {
        switch self {
        case .hits: ex("ex_pop_hits")
        case .mix: ex("ex_pop_mix")
        case .discover: ex("ex_pop_discover")
        }
    }
}

/// First year of the decades written in full ("2000s"): "00s" or "20s" would be unclear.
private let fullDecadeFrom = 2000
private let yearsPerCentury = 100

/// "80s", "2000s".
func decadeLabel(_ decade: UInt16) -> String {
    let year = Int(decade)
    return year < fullDecadeFrom ? "\(year % yearsPerCentury)s" : "\(year)s"
}

/// [genres] with [token] switched on or off (the phone's and the TV's genre chips).
func toggleGenre(_ genres: Set<String>, _ token: String) -> Set<String> {
    var next = genres
    if next.contains(token) { next.remove(token) } else { next.insert(token) }
    return next
}

/// [eras] with [decade] switched on or off, kept in order; empty means any era.
func toggleDecade(_ eras: [UInt16], _ decade: UInt16) -> [UInt16] {
    eras.contains(decade) ? eras.filter { $0 != decade } : (eras + [decade]).sorted()
}

extension SavedRideSummary {
    /// "30 min · Classic · Rock + Metal".
    var line: String {
        var parts = [ex("ex_minutes_value", Int(minutes)), style.displayName]
        if !genres.isEmpty {
            parts.append(genres.map { token in RideGenre.of(token: token)?.label ?? token.capitalized }.joined(separator: " + "))
        }
        return parts.joined(separator: " · ")
    }
}

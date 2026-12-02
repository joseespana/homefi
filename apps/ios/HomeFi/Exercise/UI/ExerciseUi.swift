import SwiftUI

// The look of Exercise lives in this file and a few small views, so a restyle touches little.
// Port of Android `ui/exercise/ExerciseUi.kt` + `ExerciseButtons.kt`. Text comes from the String Catalog
// `Exercise.xcstrings` (the keys are Android's resource names; EN and ES live in the same catalog).

// MARK: - Strings

/// The text of [key] in the Exercise catalog, with `String(format:)` arguments (`%1$lld`, `%1$@`, ...).
func ex(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, tableName: "Exercise", bundle: .main, value: key, comment: "")
    return args.isEmpty ? format : String(format: format, arguments: args)
}

/// A plural string of the catalog (`rides_times`, `ex_callout_seconds_left`) for [count].
func exPlural(_ key: String, _ count: Int) -> String {
    let format = NSLocalizedString(key, tableName: "Exercise", bundle: .main, value: key, comment: "")
    return String.localizedStringWithFormat(format, count)
}

// MARK: - Time

private let secondsPerMinute = 60

/// `m:ss` (or `h:mm:ss` from an hour).
func rideClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    let h = s / (secondsPerMinute * secondsPerMinute)
    let m = s / secondsPerMinute % secondsPerMinute
    let sec = s % secondsPerMinute
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}

// MARK: - Brand and zone colours

extension Color {
    /// `0xRRGGBB`.
    init(rideHex hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity,
        )
    }
}

/// The brand colours of the Train screens (the logo gradient, `Brand` on Android).
enum RideBrand {
    static let blue = Color(rideHex: 0x1D4ED8)
    static let teal = Color(rideHex: 0x0891B2)
    static let green = Color(rideHex: 0x10B981)
    static var gradient: LinearGradient {
        LinearGradient(colors: [blue, teal, green], startPoint: .leading, endPoint: .trailing)
    }
}

private let zoneDark: [SegmentKind: UInt32] = [
    .warmUp: 0x5EB1FF, .seatedFlat: 0x3DDC97, .seatedClimb: 0xFFC233, .standingClimb: 0xFF8A3D,
    .jumps: 0xB983FF, .sprint: 0xFF4D70, .recovery: 0x2FD6C4, .coolDown: 0x9AA8FF,
]
private let zoneLight: [SegmentKind: UInt32] = [
    .warmUp: 0x1D4ED8, .seatedFlat: 0x15803D, .seatedClimb: 0xB45309, .standingClimb: 0xC2410C,
    .jumps: 0x7E22CE, .sprint: 0xBE123C, .recovery: 0x0F766E, .coolDown: 0x4338CC,
]

extension SegmentKind {
    /// The zone colour on the current surface: the mountain's own colours on dark, readable darker ones on light.
    func zoneColor(_ scheme: ColorScheme) -> Color {
        Color(rideHex: (scheme == .dark ? zoneDark : zoneLight)[self] ?? 0xB9C6E6)
    }

    var nameKey: String {
        switch self {
        case .warmUp: "ex_kind_warm_up"
        case .seatedFlat: "ex_kind_flat"
        case .seatedClimb: "ex_kind_climb"
        case .standingClimb: "ex_kind_standing_climb"
        case .jumps: "ex_kind_jumps"
        case .sprint: "ex_kind_sprint"
        case .recovery: "ex_kind_recovery"
        case .coolDown: "ex_kind_cool_down"
        }
    }

    var displayName: String { ex(nameKey) }
}

extension RidePosition {
    var displayName: String {
        switch self {
        case .seated: ex("ex_pos_seated")
        case .standing: ex("ex_pos_standing")
        case .alternating: ex("ex_pos_alternating")
        }
    }

    var isSeated: Bool { if case .seated = self { true } else { false } }
}

extension PresetId {
    var displayName: String {
        switch self {
        case .firstRide: ex("ex_style_first")
        case .easy: ex("ex_style_easy")
        case .classic: ex("ex_style_classic")
        case .intervals: ex("ex_style_intervals")
        }
    }

    var descriptionText: String {
        switch self {
        case .firstRide: ex("ex_style_first_d")
        case .easy: ex("ex_style_easy_d")
        case .classic: ex("ex_style_classic_d")
        case .intervals: ex("ex_style_intervals_d")
        }
    }
}

extension ConsoleUnit {
    var displayName: String {
        switch self {
        case .rpm: ex("ex_console_rpm")
        case .kph: ex("ex_console_kph")
        case .mph: ex("ex_console_mph")
        case .none: ex("ex_console_none")
        }
    }

    /// Whether the console shows a speed, so a speed factor means something.
    var isSpeed: Bool { self == .kph || self == .mph }
}

extension TargetUnit {
    var displayName: String {
        switch self {
        case .kph: ex("ex_console_kph")
        case .mph: ex("ex_console_mph")
        case .rpm: ex("ex_rpm")
        }
    }
}

extension BeatRatio {
    var displayName: String {
        switch self {
        case .whole: ex("ex_ratio_whole")
        case .half: ex("ex_ratio_half")
        case .double: ex("ex_ratio_double")
        }
    }
}

extension ShownTarget {
    /// The big number of a target: the cadence in RPM, the speed with one decimal otherwise.
    var valueText: String { unit == .rpm ? String(rpm) : String(format: "%.1f", value) }

    /// "75 RPM" or "17.5 km/h".
    var withUnit: String { "\(valueText) \(unit.displayName)" }

    /// "70-80 RPM" or "17.4-19.2 km/h" (one number when the range is a single value).
    var rangeWithUnit: String {
        let lo = unit == .rpm ? String(Int(min.rounded())) : String(format: "%.1f", min)
        let hi = unit == .rpm ? String(Int(max.rounded())) : String(format: "%.1f", max)
        return lo == hi ? "\(lo) \(unit.displayName)" : "\(lo)-\(hi) \(unit.displayName)"
    }
}

// MARK: - Effort

let effortSteps = 10
private let effortVeryEasy = 2, effortComfortable = 4, effortSteady = 6, effortHard = 8

/// Effort as words ("Comfortable"); shown with the number: a resistance cue, not a measurement.
func effortWord(_ effort: Int) -> String {
    switch effort {
    case ...effortVeryEasy: ex("ex_effort_very_easy")
    case ...effortComfortable: ex("ex_effort_comfortable")
    case ...effortSteady: ex("ex_effort_steady")
    case ...effortHard: ex("ex_effort_hard")
    default: ex("ex_effort_all_out")
    }
}

/// The ten bars of effort: lit up to [effort].
struct EffortBars: View {
    let effort: Int
    let color: Color
    var barWidth: CGFloat = 14
    var barHeight: CGFloat = 22

    var body: some View {
        HStack(spacing: barWidth / 3) {
            ForEach(0..<effortSteps, id: \.self) { i in
                RoundedRectangle(cornerRadius: barWidth / 4)
                    .fill(i < effort ? color : Color.secondary.opacity(0.25))
                    .frame(width: barWidth, height: barHeight)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Style preview

private let maxEffort: Float = 10

/// A rough mountain for a style card, before any ride exists: each part is a plateau as high as its effort.
/// A built ride always draws the core's own profile.
func stylePreviewProfile(_ segments: [RideSegment]) -> [ProfilePoint] {
    var at: UInt32 = 0
    var points: [ProfilePoint] = []
    points.reserveCapacity(segments.count * 2)
    for seg in segments {
        let height = Float(seg.effort) / maxEffort
        points.append(ProfilePoint(tS: at, elevation: height))
        at += seg.seconds
        points.append(ProfilePoint(tS: at, elevation: height))
    }
    return points
}

// MARK: - Buttons and small pieces

/// The big primary action: a rounded, elevated button filled with the brand gradient.
struct GradientButtonStyle: ButtonStyle {
    var colors: [Color]? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let fill = colors.map { LinearGradient(colors: $0, startPoint: .leading, endPoint: .trailing) } ?? RideBrand.gradient
        configuration.label
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(fill, in: Capsule())
            .shadow(color: RideBrand.teal.opacity(0.35), radius: 8, y: 4)
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// A small tinted pill ("128 BPM · 1:1"): [color] on a 16 % wash of itself.
struct TintedPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.16), in: Capsule())
    }
}

/// A card with a coloured title, as the setup's sections.
struct RideSection<Content: View>: View {
    let title: String
    var trailing: String?
    @ViewBuilder var content: Content

    /// A trailing text this short is a value beside the title; longer, a hint under it.
    private static var shortTrailing: Int { 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let trailing, trailing.count > Self.shortTrailing {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                Text(trailing).font(.callout).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                    Spacer()
                    if let trailing { Text(trailing).font(.headline) }
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// A one-line problem, where it cannot be missed (the AI failed, "new songs" failed).
struct RideProblem: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            Text(text).font(.callout)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// A song's cover: a file's embedded art when the song is here (no internet needed), else its web cover.
struct RideCover: View {
    let url: String?
    let localPath: String?
    var size: CGFloat = 40
    @State private var embedded: UIImage?

    var body: some View {
        Group {
            if let embedded {
                Image(uiImage: embedded).resizable().scaledToFill()
            } else if let url, let link = URL(string: url) {
                AsyncImage(url: link) { image in image.resizable().scaledToFill() } placeholder: { placeholder }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
        .task(id: localPath) {
            guard let path = localPath else { embedded = nil; return }
            // reading the file's art blocks: off the main thread
            let data = await Task.detached(priority: .utility) { readCover(path: path) }.value
            embedded = data.flatMap(UIImage.init(data:))
        }
    }

    private var placeholder: some View {
        Color.secondary.opacity(0.2).overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
    }
}

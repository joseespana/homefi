import SwiftUI

extension Color {
    /// `0xRRGGBB`.
    init(playerHex hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// One spacing scale for every layout, so gaps line up (Android `Space`).
enum PlayerSpace {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
}

/// Below this height (what is left for a layout under the top bar) everything tightens up.
let playerCompactHeight: CGFloat = 560

private struct PlayerCompactKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True when the layout has a short screen to fill (`playerCompactHeight`).
    var playerCompact: Bool {
        get { self[PlayerCompactKey.self] }
        set { self[PlayerCompactKey.self] = newValue }
    }
}

/// The paint of a layout: the retro skins fill the whole player with their own background and force a
/// light or dark scheme, so system colours (and the top bar's icons) stay readable on them.
struct PlayerLook {
    let background: LinearGradient?
    let scheme: ColorScheme?

    static func of(_ layout: PlayerLayout) -> PlayerLook {
        func gradient(_ hexes: [UInt32]) -> LinearGradient {
            LinearGradient(colors: hexes.map { Color(playerHex: $0) }, startPoint: .top, endPoint: .bottom)
        }
        switch layout {
        case .retroAmp: return PlayerLook(background: gradient([0x34344A, 0x1E1E2C]), scheme: .dark)
        case .luna: return PlayerLook(background: gradient([0x7FA6EE, 0x2E5BD0, 0x1B3A93]), scheme: .dark)
        case .aluminum: return PlayerLook(background: gradient([0xE6E6E6, 0xBDBDBD]), scheme: .light)
        case .web2000: return PlayerLook(background: gradient([0x3C3C3F, 0x3C3C3F]), scheme: .dark)
        default: return PlayerLook(background: nil, scheme: nil)
        }
    }
}

/// An accent for the whole app when the layout skins it everywhere (see `PlayerSettingsStore.layoutEverywhere`).
extension PlayerLayout {
    var accent: Color? {
        switch self {
        case .retroAmp: Color(playerHex: 0xC8A848)
        case .luna: Color(playerHex: 0x3CB043)
        case .aluminum: Color(playerHex: 0x3875D7)
        case .web2000: Color(playerHex: 0xFF7A00)
        default: nil
        }
    }
}

// MARK: - 3-D edge

private struct Bevel: ViewModifier {
    let face: Color, light: Color, dark: Color
    let sunken: Bool
    let width: CGFloat

    func body(content: Content) -> some View {
        content
            .background(face)
            .overlay {
                Canvas { ctx, size in
                    let (top, bottom) = sunken ? (dark, light) : (light, dark)
                    ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: width)), with: .color(top))
                    ctx.fill(Path(CGRect(x: 0, y: 0, width: width, height: size.height)), with: .color(top))
                    ctx.fill(Path(CGRect(x: 0, y: size.height - width, width: size.width, height: width)), with: .color(bottom))
                    ctx.fill(Path(CGRect(x: size.width - width, y: 0, width: width, height: size.height)), with: .color(bottom))
                }
                .allowsHitTesting(false)
            }
    }
}

extension View {
    /// A raised (or sunken) 3-D edge, like a 1999 window.
    func bevel(face: Color, light: Color, dark: Color, sunken: Bool = false, width: CGFloat = 3) -> some View {
        modifier(Bevel(face: face, light: light, dark: dark, sunken: sunken, width: width))
    }
}

// MARK: - Lyrics colours

/// The lyrics' colours for a layout (Android `LyricsPalette`).
struct LyricsPalette {
    var ink: Color
    var dim: Color
    var fill: Color
    var fillEnd: Color
    var panel: Color?
    /// The amp's LCD: a sunken, bevelled screen.
    var lcd = false
    /// Small print outside the panel (title, credit, times).
    var label: Color

    init(ink: Color, dim: Color, fill: Color, fillEnd: Color, panel: Color? = nil, lcd: Bool = false, label: Color? = nil) {
        self.ink = ink; self.dim = dim; self.fill = fill; self.fillEnd = fillEnd
        self.panel = panel; self.lcd = lcd; self.label = label ?? dim
    }

    /// Text on `fill` (the selected mode, the play button).
    var onFill: Color { fill.isLight ? Color(playerHex: 0x111111) : .white }

    /// The retro players paint their own background whatever the app's skin is, so they get fixed colours;
    /// the others follow the theme (primary text, the app's accent).
    static func of(_ layout: PlayerLayout) -> LyricsPalette {
        switch layout {
        case .retroAmp:
            LyricsPalette(ink: Color(playerHex: 0x00E000), dim: Color(playerHex: 0x0B5E0B), fill: Color(playerHex: 0x00E000),
                          fillEnd: Color(playerHex: 0xB4FFB4), panel: Color(playerHex: 0x020602), lcd: true,
                          label: Color(playerHex: 0xA8A8C0))
        case .luna:
            LyricsPalette(ink: .white, dim: .white.opacity(0.55), fill: Color(playerHex: 0xFFD24A), fillEnd: Color(playerHex: 0xFFA726))
        case .aluminum:
            LyricsPalette(ink: Color(playerHex: 0x222222), dim: Color(playerHex: 0x222222, opacity: 0.45),
                          fill: Color(playerHex: 0x3875D7), fillEnd: Color(playerHex: 0x6FA3F0))
        case .web2000:
            LyricsPalette(ink: Color(playerHex: 0xEDEDED), dim: Color(playerHex: 0xEDEDED, opacity: 0.5),
                          fill: Color(playerHex: 0xFF7A00), fillEnd: Color(playerHex: 0x8DC63F))
        default:
            LyricsPalette(ink: .primary, dim: Color.primary.opacity(0.45), fill: .homefiAccent,
                          fillEnd: Color(playerHex: 0x1D4ED8), panel: layout == .immersive ? Color(.systemBackground).opacity(0.6) : nil,
                          label: .secondary)
        }
    }
}

extension Color {
    /// Rough luminance test used to pick readable text on a colour.
    var isLight: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.45
    }
}

// MARK: - formatting

enum PlayerClock {
    /// `3:07` (or `1:03:07` for long ones).
    static func text(_ ms: Double) -> String {
        let total = max(0, Int(ms / 1000))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// Visual-only levels (spectrum, VU, wave): the iPhone does not analyse the audio yet, so while a
/// song plays the bars move in a gentle, musical-looking way. Swap `bands` for a real tap later.
enum VisualLevels {
    static func bands(count: Int, at time: TimeInterval, playing: Bool) -> [Double] {
        guard playing else { return [Double](repeating: 0.04, count: count) }
        return (0..<count).map { i in
            let f = Double(i)
            let tilt = 1 - 0.55 * f / Double(max(count - 1, 1)) // lows hit harder than highs
            let beat = 0.5 + 0.5 * sin(time * 7.5 + f * 0.4)
            let drift = 0.5 + 0.5 * sin(time * (1.3 + f * 0.11) + f * 1.7)
            return min(1, max(0.04, (0.25 + 0.75 * drift * beat) * tilt))
        }
    }
}

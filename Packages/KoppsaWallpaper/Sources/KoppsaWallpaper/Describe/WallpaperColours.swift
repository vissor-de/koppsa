import Foundation

/// Describe it: colour requests. The colour names a description may use, as OKLCH hues with a moderate chroma (the
/// slot's lightness then fits it into Display P3), and the words that may shade a colour right before it ("warm
/// orange", "pale blue").
public enum WallpaperColours {
    public struct Named: Sendable, Hashable {
        public let hue: Double
        public let chroma: Double
    }

    /// The moderate chroma most colours ask for.
    public static let moderate = 0.12

    public static let names: [String: Named] = [
        "red": .init(hue: 27, chroma: moderate), "crimson": .init(hue: 18, chroma: moderate),
        "coral": .init(hue: 35, chroma: moderate), "orange": .init(hue: 55, chroma: moderate),
        "peach": .init(hue: 60, chroma: 0.08), "amber": .init(hue: 70, chroma: moderate),
        "gold": .init(hue: 85, chroma: 0.11), "golden": .init(hue: 85, chroma: 0.11),
        "yellow": .init(hue: 100, chroma: moderate), "lime": .init(hue: 125, chroma: moderate),
        "green": .init(hue: 145, chroma: moderate), "mint": .init(hue: 165, chroma: 0.08),
        "turquoise": .init(hue: 190, chroma: 0.10), "teal": .init(hue: 195, chroma: 0.09),
        "cyan": .init(hue: 210, chroma: 0.10), "blue": .init(hue: 255, chroma: moderate),
        "navy": .init(hue: 262, chroma: 0.10), "indigo": .init(hue: 278, chroma: moderate),
        "violet": .init(hue: 295, chroma: moderate), "purple": .init(hue: 305, chroma: moderate),
        "lavender": .init(hue: 300, chroma: 0.07), "lilac": .init(hue: 310, chroma: 0.07),
        "magenta": .init(hue: 330, chroma: moderate), "pink": .init(hue: 355, chroma: 0.10),
        "rose": .init(hue: 10, chroma: 0.10), "brown": .init(hue: 55, chroma: 0.06),
        "beige": .init(hue: 75, chroma: 0.035), "cream": .init(hue: 90, chroma: 0.03),
        "grey": .init(hue: 0, chroma: 0), "gray": .init(hue: 0, chroma: 0),
    ]

    /// A word before a colour shades it: warm and cool move its hue 15 degrees toward orange or blue, pale and soft
    /// lower its chroma, deep, rich, bright and vivid raise it.
    public enum Shade: Sendable { case warm, cool, pale, deep, bright }

    public static let shades: [String: Shade] = [
        "warm": .warm, "cool": .cool, "cold": .cool, "pale": .pale, "soft": .pale, "light": .pale, "pastel": .pale,
        "deep": .deep, "rich": .deep, "dark": .deep, "bright": .bright, "vivid": .bright,
    ]

    /// The hue warm turns toward, and the one cool turns toward.
    public static let warmHue = 50.0
    public static let coolHue = 250.0

    /// `hue` moved up to `degrees` toward `target`, the short way round.
    public static func turned(_ hue: Double, toward target: Double, by degrees: Double) -> Double {
        var d = (target - hue).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        let step = min(abs(d), abs(degrees)) * (d < 0 ? -1 : 1) * (degrees < 0 ? -1 : 1)
        return WallpaperRange.angle(hue + step)
    }

    /// The colour `word` names, shaded by `shade`; nil when the word is not a colour.
    public static func colour(_ word: String, shade: (word: String, shade: Shade)? = nil) -> WallpaperIntent.NamedColour? {
        guard let n = names[word] else { return nil }
        var hue = n.hue, chroma = n.chroma
        switch shade?.shade {
        case .warm?: hue = turned(hue, toward: warmHue, by: 15)
        case .cool?: hue = turned(hue, toward: coolHue, by: 15)
        case .pale?: chroma *= 0.6
        case .deep?: chroma *= 1.15
        case .bright?: chroma *= 1.3
        case nil: break
        }
        return .init(name: shade.map { "\($0.word) \(word)" } ?? word, hue: hue, chroma: chroma)
    }
}

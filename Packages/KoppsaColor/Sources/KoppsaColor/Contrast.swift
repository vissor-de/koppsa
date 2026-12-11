/// WCAG 2 contrast (doc 02, 9.1), always measured on colours gamut-mapped to sRGB.
public enum WCAG: Sendable, Hashable {
    public enum Level: String, Sendable, Hashable, Codable, CaseIterable {
        case aaNormal, aaLarge, aaaNormal, aaaLarge
    }

    /// Relative luminance Y from linear sRGB, after mapping to sRGB.
    public static func luminance(_ c: OKLCH) -> Double {
        let rgb = c.mapped(to: .sRGB).lab.linearRGB(in: .sRGB)
        return 0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b
    }

    /// (Ylight + 0.05) / (Ydark + 0.05). The order of the arguments does not matter.
    public static func ratio(_ a: OKLCH, _ b: OKLCH) -> Double {
        let ya = luminance(a), yb = luminance(b)
        return (max(ya, yb) + 0.05) / (min(ya, yb) + 0.05)
    }

    public static func target(_ level: Level) -> Double {
        switch level {
        case .aaNormal: 4.5
        case .aaLarge: 3.0
        case .aaaNormal: 7.0
        case .aaaLarge: 4.5
        }
    }
}

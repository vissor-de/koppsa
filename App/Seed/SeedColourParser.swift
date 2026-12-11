import Foundation
import KoppsaColor

/// Group 7A (C47, C48): what the Seed field reads (doc 06 4.5: hex, rgb(), hsl(), oklch(), a pasted colour).
///
/// - Hex: #rgb, #rgba, #rrggbb, #rrggbbaa, with or without #. Alpha is ignored.
/// - rgb() and rgba(): channels 0 to 255 or percentages.
/// - hsl() and hsla(): the hue in degrees (deg, rad, grad or turn), saturation and lightness as percentages.
/// - oklch(): L as a percentage or 0 to 1 (a bare number above 1 is read as a percentage), C, and h.
/// - oklab(): L as above, then a and b.
/// - color(display-p3 r g b) and color(srgb r g b): channels 0 to 1 or percentages.
/// - The "L 43.1 · C 0.190 · H 266" line the field shows beside it.
/// - CSS named colours.
///
/// All of these are case-insensitive, allow extra spaces, and take commas or spaces between values; a "/ alpha" is
/// ignored. A colour outside sRGB (or a channel outside its range) is brought into sRGB, and `clamped` says so.
enum SeedColourParser {
    struct Result: Hashable, Sendable {
        let colour: OKLCH
        let clamped: Bool
    }

    static func parse(_ raw: String) -> Result? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        if let hex = hex(text) { return finish(hex, clamped: false) }
        if let named = named[text], let rgb = RGB(hex: named) { return finish(OKLCH(rgb), clamped: false) }
        if let lch = shownLCH(text) { return finish(lch, clamped: false) }
        guard let open = text.firstIndex(of: "("), text.hasSuffix(")") else { return nil }
        let name = text[..<open].trimmingCharacters(in: .whitespaces)
        let inner = text[text.index(after: open)..<text.index(before: text.endIndex)]
        var args = values(String(inner))
        switch name {
        case "rgb", "rgba":
            guard args.count == 3 || args.count == 4 else { return nil }
            var out = false
            var c = [Double]()
            for a in args.prefix(3) {
                guard let v = a.percent.map({ $0 / 100 }) ?? a.number.map({ $0 / 255 }) else { return nil }
                if v < 0 || v > 1 { out = true }
                c.append(min(max(v, 0), 1))
            }
            return finish(OKLCH(RGB(r: c[0], g: c[1], b: c[2])), clamped: out)
        case "hsl", "hsla":
            guard args.count == 3 || args.count == 4, let h = angle(args[0]),
                  let s = args[1].percent ?? args[1].number, let l = args[2].percent ?? args[2].number else { return nil }
            let out = s < 0 || s > 100 || l < 0 || l > 100
            let rgb = hslToRGB(h: h, s: min(max(s, 0), 100) / 100, l: min(max(l, 0), 100) / 100)
            return finish(OKLCH(rgb), clamped: out)
        case "oklch":
            guard args.count == 3 || args.count == 4, let L = lightness(args[0]),
                  let C = args[1].percent.map({ $0 / 100 * 0.4 }) ?? args[1].number, C >= 0,
                  let h = angle(args[2]) else { return nil }
            return finish(OKLCH(L: L, C: C, h: Hue.normalised(h)), clamped: false)
        case "oklab":
            guard args.count == 3 || args.count == 4, let L = lightness(args[0]),
                  let a = args[1].percent.map({ $0 / 100 * 0.4 }) ?? args[1].number,
                  let b = args[2].percent.map({ $0 / 100 * 0.4 }) ?? args[2].number else { return nil }
            return finish(OKLCH(OKLab(L: L, a: a, b: b)), clamped: false)
        case "color":
            guard args.count == 4 || args.count == 5, let space = args.first?.word else { return nil }
            let gamut: Gamut
            switch space {
            case "display-p3": gamut = .displayP3
            case "srgb": gamut = .sRGB
            default: return nil
            }
            args.removeFirst()
            var out = false
            var c = [Double]()
            for a in args.prefix(3) {
                guard let v = a.percent.map({ $0 / 100 }) ?? a.number else { return nil }
                if v < 0 || v > 1 { out = true }
                c.append(min(max(v, 0), 1))
            }
            return finish(OKLCH(RGB(r: c[0], g: c[1], b: c[2], gamut: gamut)), clamped: out)
        default:
            return nil
        }
    }

    /// Inside sRGB as given; outside, gamut-mapped into sRGB and marked.
    private static func finish(_ c: OKLCH, clamped: Bool) -> Result? {
        guard c.L.isFinite, c.C.isFinite, c.h.isFinite else { return nil }
        if c.isInGamut(.sRGB) { return Result(colour: c, clamped: clamped) }
        return Result(colour: c.mapped(to: .sRGB), clamped: true)
    }

    // MARK: Pieces

    private static func hex(_ text: String) -> OKLCH? {
        var digits = Substring(text)
        if digits.hasPrefix("#") { digits = digits.dropFirst() }
        guard [3, 4, 6, 8].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        let rgb = digits.count <= 4 ? String(digits.prefix(3)) : String(digits.prefix(6))
        return RGB(hex: rgb).map { OKLCH($0) }
    }

    /// "L 43.1 · C 0.190 · H 266", the line the field shows (L as a percentage).
    private static func shownLCH(_ text: String) -> OKLCH? {
        let pattern = #"^l\s*([0-9.]+)\s*[·,]?\s*c\s*([0-9.]+)\s*[·,]?\s*h\s*([0-9.]+)$"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), m.numberOfRanges == 4
        else { return nil }
        func group(_ i: Int) -> Double? { Range(m.range(at: i), in: text).flatMap { Double(text[$0]) } }
        guard let L = group(1), let C = group(2), let h = group(3), (0...100).contains(L) else { return nil }
        return OKLCH(L: L / 100, C: C, h: Hue.normalised(h))
    }

    /// One value: a number, a percentage, an angle with its unit, or a word (the colour space).
    struct Value: Hashable {
        let text: String
        var number: Double? { Double(text) }
        var percent: Double? { text.hasSuffix("%") ? Double(text.dropLast()) : nil }
        var word: String? { text.first?.isLetter == true ? text : nil }
    }

    /// Values split on commas and spaces; a "/" and what follows (alpha) are left out.
    private static func values(_ inner: String) -> [Value] {
        let body = inner.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        let hasAlphaSlash = inner.contains("/")
        let parts = body.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\t" }).map { Value(text: String($0)) }
        // With a slash the alpha is gone already; give a placeholder so the counts read the same.
        return hasAlphaSlash ? parts + [Value(text: "1")] : parts
    }

    /// L: a percentage, or a number 0 to 1, or a bare number above 1 read as a percentage (up to 100).
    private static func lightness(_ v: Value) -> Double? {
        if let p = v.percent { return (0...100).contains(p) ? p / 100 : nil }
        guard let n = v.number else { return nil }
        if (0...1).contains(n) { return n }
        return n <= 100 && n > 1 ? n / 100 : nil
    }

    private static func angle(_ v: Value) -> Double? {
        let t = v.text
        for (unit, scale) in [("deg", 1.0), ("grad", 0.9), ("rad", 180 / Double.pi), ("turn", 360.0)] where t.hasSuffix(unit) {
            return Double(t.dropLast(unit.count)).map { $0 * scale }
        }
        return v.number
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> RGB {
        let hue = Hue.normalised(h) / 360
        func f(_ n: Double) -> Double {
            let k = (n + hue * 12).truncatingRemainder(dividingBy: 12)
            let a = s * min(l, 1 - l)
            return l - a * max(-1, min(k - 3, 9 - k, 1))
        }
        return RGB(r: f(0), g: f(8), b: f(4))
    }

    /// The CSS named colours (CSS Color 4), lowercase.
    static let named: [String: String] = [
        "aliceblue": "f0f8ff", "antiquewhite": "faebd7", "aqua": "00ffff", "aquamarine": "7fffd4", "azure": "f0ffff",
        "beige": "f5f5dc", "bisque": "ffe4c4", "black": "000000", "blanchedalmond": "ffebcd", "blue": "0000ff",
        "blueviolet": "8a2be2", "brown": "a52a2a", "burlywood": "deb887", "cadetblue": "5f9ea0", "chartreuse": "7fff00",
        "chocolate": "d2691e", "coral": "ff7f50", "cornflowerblue": "6495ed", "cornsilk": "fff8dc", "crimson": "dc143c",
        "cyan": "00ffff", "darkblue": "00008b", "darkcyan": "008b8b", "darkgoldenrod": "b8860b", "darkgray": "a9a9a9",
        "darkgreen": "006400", "darkgrey": "a9a9a9", "darkkhaki": "bdb76b", "darkmagenta": "8b008b",
        "darkolivegreen": "556b2f", "darkorange": "ff8c00", "darkorchid": "9932cc", "darkred": "8b0000",
        "darksalmon": "e9967a", "darkseagreen": "8fbc8f", "darkslateblue": "483d8b", "darkslategray": "2f4f4f",
        "darkslategrey": "2f4f4f", "darkturquoise": "00ced1", "darkviolet": "9400d3", "deeppink": "ff1493",
        "deepskyblue": "00bfff", "dimgray": "696969", "dimgrey": "696969", "dodgerblue": "1e90ff",
        "firebrick": "b22222", "floralwhite": "fffaf0", "forestgreen": "228b22", "fuchsia": "ff00ff",
        "gainsboro": "dcdcdc", "ghostwhite": "f8f8ff", "gold": "ffd700", "goldenrod": "daa520", "gray": "808080",
        "green": "008000", "greenyellow": "adff2f", "grey": "808080", "honeydew": "f0fff0", "hotpink": "ff69b4",
        "indianred": "cd5c5c", "indigo": "4b0082", "ivory": "fffff0", "khaki": "f0e68c", "lavender": "e6e6fa",
        "lavenderblush": "fff0f5", "lawngreen": "7cfc00", "lemonchiffon": "fffacd", "lightblue": "add8e6",
        "lightcoral": "f08080", "lightcyan": "e0ffff", "lightgoldenrodyellow": "fafad2", "lightgray": "d3d3d3",
        "lightgreen": "90ee90", "lightgrey": "d3d3d3", "lightpink": "ffb6c1", "lightsalmon": "ffa07a",
        "lightseagreen": "20b2aa", "lightskyblue": "87cefa", "lightslategray": "778899", "lightslategrey": "778899",
        "lightsteelblue": "b0c4de", "lightyellow": "ffffe0", "lime": "00ff00", "limegreen": "32cd32", "linen": "faf0e6",
        "magenta": "ff00ff", "maroon": "800000", "mediumaquamarine": "66cdaa", "mediumblue": "0000cd",
        "mediumorchid": "ba55d3", "mediumpurple": "9370db", "mediumseagreen": "3cb371", "mediumslateblue": "7b68ee",
        "mediumspringgreen": "00fa9a", "mediumturquoise": "48d1cc", "mediumvioletred": "c71585",
        "midnightblue": "191970", "mintcream": "f5fffa", "mistyrose": "ffe4e1", "moccasin": "ffe4b5",
        "navajowhite": "ffdead", "navy": "000080", "oldlace": "fdf5e6", "olive": "808000", "olivedrab": "6b8e23",
        "orange": "ffa500", "orangered": "ff4500", "orchid": "da70d6", "palegoldenrod": "eee8aa", "palegreen": "98fb98",
        "paleturquoise": "afeeee", "palevioletred": "db7093", "papayawhip": "ffefd5", "peachpuff": "ffdab9",
        "peru": "cd853f", "pink": "ffc0cb", "plum": "dda0dd", "powderblue": "b0e0e6", "purple": "800080",
        "rebeccapurple": "663399", "red": "ff0000", "rosybrown": "bc8f8f", "royalblue": "4169e1",
        "saddlebrown": "8b4513", "salmon": "fa8072", "sandybrown": "f4a460", "seagreen": "2e8b57", "seashell": "fff5ee",
        "sienna": "a0522d", "silver": "c0c0c0", "skyblue": "87ceeb", "slateblue": "6a5acd", "slategray": "708090",
        "slategrey": "708090", "snow": "fffafa", "springgreen": "00ff7f", "steelblue": "4682b4", "tan": "d2b48c",
        "teal": "008080", "thistle": "d8bfd8", "tomato": "ff6347", "turquoise": "40e0d0", "violet": "ee82ee",
        "wheat": "f5deb3", "white": "ffffff", "whitesmoke": "f5f5f5", "yellow": "ffff00", "yellowgreen": "9acd32",
    ]
}

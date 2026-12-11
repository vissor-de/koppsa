/// Gamma-encoded RGB. Nominal range 0...1; values outside it are kept, so out-of-gamut colours survive.
public struct RGB: Sendable, Hashable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var gamut: Gamut

    public init(r: Double, g: Double, b: Double, gamut: Gamut = .sRGB) {
        self.r = r
        self.g = g
        self.b = b
        self.gamut = gamut
    }

    /// Parses "#RRGGBB", "RRGGBB", "#RGB" or "RGB", case-insensitive, as sRGB. Returns nil for anything else.
    public init?(hex: String) {
        var digits = Substring(hex)
        if digits.hasPrefix("#") { digits = digits.dropFirst() }
        guard digits.count == 3 || digits.count == 6,
              digits.allSatisfy(\.isHexDigit),
              digits.allSatisfy(\.isASCII)
        else { return nil }
        let expanded = digits.count == 3 ? String(digits.flatMap { [$0, $0] }) : String(digits)
        guard let value = UInt32(expanded, radix: 16) else { return nil }
        self.init(
            r: Double((value >> 16) & 0xFF) / 255,
            g: Double((value >> 8) & 0xFF) / 255,
            b: Double(value & 0xFF) / 255,
            gamut: .sRGB
        )
    }

    /// "#RRGGBB" in uppercase. Each channel is clamped to 0...1, scaled by 255 and rounded half away from zero.
    public var hex: String {
        func byte(_ c: Double) -> Int {
            Int((min(max(c.finiteOrZero, 0), 1) * 255).rounded(.toNearestOrAwayFromZero))
        }
        let digits = "0123456789ABCDEF"
        return "#" + [r, g, b].map { c in
            let v = byte(c)
            let hi = digits[digits.index(digits.startIndex, offsetBy: v >> 4)]
            let lo = digits[digits.index(digits.startIndex, offsetBy: v & 0xF)]
            return "\(hi)\(lo)"
        }.joined()
    }

    /// The linear-light form in the same gamut.
    public var linear: LinearRGB {
        LinearRGB(r: Transfer.toLinear(r.finiteOrZero), g: Transfer.toLinear(g.finiteOrZero),
                  b: Transfer.toLinear(b.finiteOrZero), gamut: gamut)
    }
}

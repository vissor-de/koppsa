/// Linear-light RGB in a given gamut.
public struct LinearRGB: Sendable, Hashable, Codable {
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

    /// The gamma-encoded form in the same gamut.
    public var encoded: RGB {
        RGB(r: Transfer.toEncoded(r.finiteOrZero), g: Transfer.toEncoded(g.finiteOrZero),
            b: Transfer.toEncoded(b.finiteOrZero), gamut: gamut)
    }

    /// The same colour expressed in another gamut. Values may fall outside 0...1.
    public func converted(to target: Gamut) -> LinearRGB {
        guard target != gamut else { return self }
        let matrix: Matrix3
        switch (gamut, target) {
        case (.displayP3, .sRGB): matrix = .p3ToSRGB
        case (.sRGB, .displayP3): matrix = .sRGBToP3
        default: return self
        }
        let v = matrix.apply((r, g, b))
        return LinearRGB(r: v.0, g: v.1, b: v.2, gamut: target)
    }
}

/// How a colour relates to the two target gamuts (doc 02, 5.4).
public enum GamutStatus: String, Sendable, Hashable, Codable {
    /// Fits sRGB (and therefore Display P3).
    case sRGB
    /// Fits Display P3 but not sRGB.
    case p3Only
    /// Fits neither.
    case outOfGamut
}

extension OKLCH {
    /// Tolerance per encoded channel for `isInGamut` (doc 02, 5.2).
    static let gamutEpsilon = 0.000075

    /// The gamma-encoded value in `gamut`, via OKLab and linear RGB. Channels may fall outside 0...1.
    public func encoded(in gamut: Gamut) -> RGB {
        lab.linearRGB(in: gamut).encoded
    }

    /// True when every encoded channel lies within -0.000075...1.000075.
    public func isInGamut(_ gamut: Gamut) -> Bool {
        let e = encoded(in: gamut)
        let lo = -OKLCH.gamutEpsilon, hi = 1 + OKLCH.gamutEpsilon
        return e.r >= lo && e.r <= hi && e.g >= lo && e.g <= hi && e.b >= lo && e.b <= hi
    }

    /// True when every encoded channel lies within 0...1, with no tolerance.
    /// Used by the maximum chroma search, so values near black are not inflated.
    func isStrictlyInGamut(_ gamut: Gamut) -> Bool {
        let e = encoded(in: gamut)
        return e.r >= 0 && e.r <= 1 && e.g >= 0 && e.g <= 1 && e.b >= 0 && e.b <= 1
    }

    /// Clamps the encoded channels to 0...1 and converts back.
    public func clipped(to gamut: Gamut) -> OKLCH {
        let e = encoded(in: gamut)
        func clamp(_ c: Double) -> Double { min(max(c.finiteOrZero, 0), 1) }
        return OKLCH(RGB(r: clamp(e.r), g: clamp(e.g), b: clamp(e.b), gamut: gamut))
    }

    public var gamutStatus: GamutStatus {
        if isInGamut(.sRGB) { return .sRGB }
        if isInGamut(.displayP3) { return .p3Only }
        return .outOfGamut
    }
}

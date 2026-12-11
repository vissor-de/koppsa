extension OKLab {
    /// ΔE_OK: Euclidean distance in OKLab (doc 02, 3.6).
    public func distance(to other: OKLab) -> Double {
        let dL = L - other.L, da = a - other.a, db = b - other.b
        return (dL * dL + da * da + db * db).squareRoot()
    }
}

/// Colour-difference thresholds used across the app (doc 02, 3.6).
public enum Threshold: Sendable, Hashable {
    /// Just noticeable difference; used by gamut mapping.
    public static let jnd = 0.02
    /// Two tones closer than this count as the same tone.
    public static let duplicate = 0.03
    /// Minimum distance between tones in any generated palette.
    public static let distinct = 0.06
}

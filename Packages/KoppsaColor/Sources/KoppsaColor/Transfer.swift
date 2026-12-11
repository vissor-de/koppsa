import Foundation

/// The sRGB transfer curve (doc 02, 3.1). Display P3 uses the same curve.
/// Negative input is handled as sign(c) * f(|c|), so out-of-gamut values keep their sign.
public enum Transfer: Sendable, Hashable {
    /// Encoded-side switch point (doc 02, 3.1).
    public static let encodedThreshold = 0.04045

    /// Linear-side switch point, computed so both directions switch at exactly the same point.
    public static let linearThreshold = encodedThreshold / 12.92

    /// Gamma-encoded to linear.
    public static func toLinear(_ c: Double) -> Double {
        let a = abs(c)
        let f = a <= encodedThreshold ? a / 12.92 : pow((a + 0.055) / 1.055, 2.4)
        return c < 0 ? -f : f
    }

    /// Linear to gamma-encoded.
    public static func toEncoded(_ c: Double) -> Double {
        let a = abs(c)
        let f = a <= linearThreshold ? a * 12.92 : 1.055 * pow(a, 1.0 / 2.4) - 0.055
        return c < 0 ? -f : f
    }
}

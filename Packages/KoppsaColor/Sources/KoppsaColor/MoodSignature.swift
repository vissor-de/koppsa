import Foundation

/// The mood of a palette as a few numbers (doc 02, 6). Derived, never edited directly.
public struct MoodSignature: Sendable, Hashable, Codable {
    public var Lmin: Double
    public var Lmax: Double
    public var Lmean: Double
    public var Cmean: Double
    /// -1 (cool, 235°) to 1 (warm, 55°); 0 when all tones are neutral.
    public var temperature: Double
    public var hueCentre: Double
    public var hueSpread: Double
    /// Lmax - Lmin.
    public var contrast: Double

    /// A palette keeps the mood when `distance(to:)` is at most this.
    public static let keepsMoodLimit = 0.12

    /// The warm pole.
    static let warmHue = 55.0

    /// `weights` are normalised to sum to 1. Tones without hue are left out of the hue statistics.
    public init(tones: [OKLCH], weights: [Double]) {
        // Safe: callers pass parallel arrays built from one palette.
        precondition(tones.count == weights.count, "tones and weights must have the same length")
        guard !tones.isEmpty else {
            Lmin = 0; Lmax = 0; Lmean = 0; Cmean = 0; temperature = 0; hueCentre = 0; hueSpread = 0; contrast = 0
            return
        }
        // Plain loops without intermediate arrays (this runs for every shuffle candidate). Every sum is taken in
        // tone order with the same operations as before, so the results are bit-identical.
        var total = 0.0
        for w in weights { total += w }
        let n = Double(weights.count)
        func w(_ i: Int) -> Double { total > 0 ? weights[i] / total : 1 / n }

        var lmin = tones[0].L, lmax = tones[0].L
        var lmean = 0.0, cmean = 0.0
        for i in tones.indices {
            let t = tones[i]
            if t.L < lmin { lmin = t.L }
            if t.L > lmax { lmax = t.L }
            lmean += t.L * w(i)
            cmean += t.C * w(i)
        }
        Lmin = lmin
        Lmax = lmax
        Lmean = lmean
        Cmean = cmean
        contrast = lmax - lmin

        // Hue statistics over tones with hue, weighted by C · w (Hue.circularMean and circularSpread, inlined).
        var wcSum = 0.0, warm = 0.0, x = 0.0, y = 0.0
        var anyHue = false
        for i in tones.indices where tones[i].hasHue {
            let t = tones[i]
            let hw = t.C * w(i)
            anyHue = true
            wcSum += hw
            warm += hw * cos(Hue.difference(from: t.h, to: MoodSignature.warmHue) * .pi / 180)
            let r = t.h * .pi / 180
            x += cos(r) * hw
            y += sin(r) * hw
        }
        temperature = wcSum < 1e-9 ? 0 : warm / wcSum
        let length = (x * x + y * y).squareRoot()
        hueCentre = length >= 1e-9 ? Hue.normalised(atan2(y, x) * 180 / .pi) : 0
        hueSpread = anyHue && wcSum > 0 ? 1 - length / wcSum : 0
    }

    /// signatureDistance (doc 02, 6):
    /// 2.0·|ΔLmean| + 1.0·|Δcontrast| + 3.0·|ΔCmean| + 0.5·|Δtemperature| + 0.5·|ΔhueSpread|
    public func distance(to other: MoodSignature) -> Double {
        2.0 * abs(Lmean - other.Lmean)
            + 1.0 * abs(contrast - other.contrast)
            + 3.0 * abs(Cmean - other.Cmean)
            + 0.5 * abs(temperature - other.temperature)
            + 0.5 * abs(hueSpread - other.hueSpread)
    }
}

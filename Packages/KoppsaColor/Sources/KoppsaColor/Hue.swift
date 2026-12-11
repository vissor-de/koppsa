import Foundation

/// Circular hue arithmetic in degrees (doc 02, 3.7).
public enum Hue: Sendable, Hashable {
    /// Wraps any angle into 0..<360.
    public static func normalised(_ h: Double) -> Double {
        var r = h.truncatingRemainder(dividingBy: 360)
        if r < 0 { r += 360 }
        if r >= 360 { r -= 360 }
        return r == 0 ? 0 : r  // no negative zero
    }

    /// Shortest signed difference from h1 to h2, in -180..<180: ((h2 - h1 + 540) mod 360) - 180.
    public static func difference(from h1: Double, to h2: Double) -> Double {
        normalised(h2 - h1 + 540) - 180
    }

    /// Weighted circular mean: average of the unit vectors (cos h, sin h) · w, then atan2.
    /// Nil when the weighted vector is shorter than 1e-9.
    public static func circularMean(_ hues: [Double], weights: [Double]) -> Double? {
        let v = vectorSum(hues, weights)
        guard (v.x * v.x + v.y * v.y).squareRoot() >= 1e-9 else { return nil }
        return normalised(atan2(v.y, v.x) * 180 / .pi)
    }

    /// 1 - |mean vector| / Σw: 0 for one hue, 1 for hues spread evenly around the wheel. 0 for an empty list.
    public static func circularSpread(_ hues: [Double], weights: [Double]) -> Double {
        let total = zip(hues, weights).reduce(0) { $0 + $1.1 }
        guard !hues.isEmpty, total > 0 else { return 0 }
        let v = vectorSum(hues, weights)
        return 1 - (v.x * v.x + v.y * v.y).squareRoot() / total
    }

    private static func vectorSum(_ hues: [Double], _ weights: [Double]) -> (x: Double, y: Double) {
        // Safe: callers pass parallel arrays built from one palette.
        precondition(hues.count == weights.count, "hues and weights must have the same length")
        var x = 0.0, y = 0.0
        for (h, w) in zip(hues, weights) {
            let r = h * .pi / 180
            x += cos(r) * w
            y += sin(r) * w
        }
        return (x, y)
    }
}

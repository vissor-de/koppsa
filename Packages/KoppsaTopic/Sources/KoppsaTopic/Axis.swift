import Foundation

/// The six axes every word, industry and palette is described on (doc 03, section 2).
public enum Axis: String, Sendable, Hashable, Codable, CaseIterable, CodingKeyRepresentable {
    case key, contrast, chroma, temperature, spread, neutral

    public var scale: ClosedRange<Double> {
        switch self {
        case .key, .contrast, .spread, .neutral: 0...1
        case .chroma: 0...0.25
        case .temperature: -1...1
        }
    }

    /// Used for negation (doc 03, 6.3).
    public var neutralPoint: Double {
        switch self {
        case .key: 0.60
        case .contrast: 0.50
        case .chroma: 0.08
        case .temperature: 0
        case .spread: 0.45
        case .neutral: 0.30
        }
    }
}

/// Where an axis should sit: no penalty within ideal ± tolerance; strength 0...1 says how much it matters.
public struct AxisTarget: Sendable, Hashable, Codable {
    public var ideal: Double
    public var tolerance: Double
    public var strength: Double

    public init(ideal: Double, tolerance: Double, strength: Double) {
        self.ideal = ideal
        self.tolerance = tolerance
        self.strength = strength
    }
}

/// A hue arc in degrees on the OKLCH wheel, clockwise from `from` to `to`; it wraps past 360 when `to < from`.
public struct HueArc: Sendable, Hashable, Codable {
    public var from: Double
    public var to: Double
    public var weight: Double

    public init(from: Double, to: Double, weight: Double) {
        self.from = from
        self.to = to
        self.weight = weight
    }

    public func contains(_ h: Double) -> Bool {
        var hue = h.truncatingRemainder(dividingBy: 360)
        if hue < 0 { hue += 360 }
        return from <= to ? (from...to).contains(hue) : (hue >= from || hue <= to)
    }
}

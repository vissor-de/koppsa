import Foundation
import KoppsaColor

public enum HarmonyStructure: String, Sendable, Hashable, Codable, CaseIterable {
    case analogous, complementary, split, triad, square, rectangle

    /// Hue offsets from the base hue (doc 02, 8.2), before stretch.
    public var offsets: [Double] {
        switch self {
        case .analogous: [0, -30, 30]
        case .complementary: [0, 180]
        case .split: [0, 150, 210]
        case .triad: [0, 120, 240]
        case .square: [0, 90, 180, 270]
        case .rectangle: [0, 60, 180, 240]
        }
    }

    var title: String {
        switch self {
        case .analogous: "Analogous"
        case .complementary: "Complementary"
        case .split: "Split complementary"
        case .triad: "Triad"
        case .square: "Square"
        case .rectangle: "Rectangle"
        }
    }
}

public struct HarmonySettings: Sendable, Hashable, Codable {
    public static let stretchRange = 0.5...1.5
    public static let baseChromaRange = 0.02...0.30

    public var baseHue: Double
    public var structure: HarmonyStructure
    public var stretch: Double
    public var baseChroma: Double
    /// The lightness span a mood word sets (doc 03, 12 and 9 step 4): the hue slots' levels are spread across it
    /// instead of 0.25 ... 0.92, so the base hue sits at its middle. Nil keeps the spaced levels.
    public var lightness: ClosedRange<Double>?

    public init(baseHue: Double, structure: HarmonyStructure, stretch: Double = 1, baseChroma: Double = 0.12,
                lightness: ClosedRange<Double>? = nil) {
        self.baseHue = baseHue
        self.structure = structure
        self.stretch = stretch
        self.baseChroma = baseChroma
        self.lightness = lightness
    }
}

/// The harmony door (doc 02, 8.2): hue slots from a structure, filled to five tones.
public enum HarmonyGenerator {
    static let slotL = [0.585, 0.4175, 0.7525, 0.25, 0.92]
    static let toneCount = 5

    public static func palette(_ settings: HarmonySettings) -> Palette {
        let h0 = Hue.normalised(settings.baseHue)
        let stretch = min(max(settings.stretch, HarmonySettings.stretchRange.lowerBound), HarmonySettings.stretchRange.upperBound)
        let C = min(max(settings.baseChroma, HarmonySettings.baseChromaRange.lowerBound), HarmonySettings.baseChromaRange.upperBound)

        let levels = slotL.map { level -> Double in
            guard let span = settings.lightness else { return level }
            let lo = min(max(span.lowerBound, 0.02), 0.98), hi = min(max(span.upperBound, lo), 0.98)
            return lo + (level - 0.25) / (0.92 - 0.25) * (hi - lo)
        }
        var colours = zip(settings.structure.offsets, levels).map { offset, L in
            Generators.capped(L: L, C: C, h: h0 + offset * stretch)
        }
        // Fill with a light ground, then a dark anchor, then a neutral, until there are five.
        // baseChroma is at least 0.02, so the reference is never hueless here.
        let fill = [Generators.lightGround(h: h0), Generators.darkAnchor(h: h0), Generators.neutral(h: h0)]
        for f in fill where colours.count < toneCount { colours.append(f) }
        let distinct = Generators.makeDistinct(colours, fixed: []).colours
        let spanValues = settings.lightness.map { [$0.lowerBound, $0.upperBound] } ?? []
        let seed = Generators.seed([settings.baseHue, settings.stretch, settings.baseChroma] + spanValues,
                                   // Safe: structure is one of allCases.
                                   [1, HarmonyStructure.allCases.firstIndex(of: settings.structure)!])
        // Safe: the first harmony colour is always placed, so there are 1 to 12 tones.
        return try! Palette(
            id: Generators.paletteID(seed: seed),
            name: settings.structure.title,
            tones: Generators.tones(distinct, origin: .harmony, seed: seed),
            source: .harmony(structure: settings.structure.rawValue, baseHue: h0)
        )
    }
}

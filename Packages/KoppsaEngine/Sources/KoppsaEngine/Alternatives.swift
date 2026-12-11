import Foundation
import KoppsaColor

/// One alternative for a tone.
public struct AlternativeCandidate: Sendable, Hashable, Codable {
    public let color: OKLCH
    /// Minimum ΔE_OK to the other palette tones; the UI can use it to show crowding.
    public let neighbourScore: Double
    /// True when a neutral tone was given C 0.04 so hue changes are visible.
    public let tinted: Bool
}

/// The four rows of alternatives for one tone (doc 02, 7.1; screen 14), each 11 wide with the tone itself at
/// `Alternatives.currentIndex`, left to right.
public struct AlternativeStrip: Sendable, Hashable, Codable {
    public let hue: [AlternativeCandidate]
    public let chroma: [AlternativeCandidate]
    public let lightness: [AlternativeCandidate]
    /// Warmer on the left, cooler on the right.
    public let temperature: [AlternativeCandidate]
}

public enum Alternatives: Sendable, Hashable {
    static let neutralChroma = 0.02
    static let tintChroma = 0.04
    public static let warmPole = 55.0
    /// Five steps each side of the tone.
    public static let stepsPerSide = 5
    public static let currentIndex = 5
    static let hueStep = 15.0
    static let chromaDown = 0.15
    static let chromaUp = 0.2
    static let lightnessStep = 0.05
    static let temperatureStep = 8.0

    /// The strip for the tone with `toneID`, or nil when the palette has no such tone. Every candidate is
    /// gamut-mapped to sRGB; candidates that map to the same colour are all kept, so each row stays 11 wide.
    public static func strip(for toneID: UUID, in palette: Palette) -> AlternativeStrip? {
        guard let tone = palette.tones.first(where: { $0.id == toneID }) else { return nil }
        let base = tone.color
        let isNeutral = base.C < neutralChroma
        let tintedC = isNeutral ? tintChroma : base.C
        let otherLabs = palette.tones.filter { $0.id != toneID }.map { $0.color.mapped(to: .sRGB).lab }
        let steps = Array(-stepsPerSide...stepsPerSide)

        func candidate(_ raw: OKLCH, tinted: Bool) -> AlternativeCandidate {
            let c = raw.mapped(to: .sRGB)
            let lab = c.lab
            let neighbour = otherLabs.map { lab.distance(to: $0) }.min() ?? .infinity
            return AlternativeCandidate(color: c, neighbourScore: neighbour, tinted: tinted)
        }
        /// Step 0 is the tone itself.
        func row(tinted: Bool, _ make: (Double) -> OKLCH) -> [AlternativeCandidate] {
            steps.map { k in k == 0 ? candidate(base, tinted: false) : candidate(make(Double(k)), tinted: tinted) }
        }

        // Hue: h ± 15° per step.
        let hue = row(tinted: isNeutral) { OKLCH(L: base.L, C: tintedC, h: Hue.normalised(base.h + hueStep * $0)) }
        // Chroma: × (1 − 0.15k) below, × (1 + 0.2k) above.
        let chroma = row(tinted: false) { k in
            OKLCH(L: base.L, C: base.C * (k < 0 ? 1 - chromaDown * -k : 1 + chromaUp * k), h: base.h)
        }
        // Lightness: L ± 0.05 per step, clamped to 0.02...0.98.
        let lightness = row(tinted: false) { OKLCH(L: min(max(base.L + lightnessStep * $0, 0.02), 0.98), C: base.C, h: base.h) }
        // Warmer, cooler: 8° per step toward the warm hue (55°, along the shorter way round) on the left and away
        // from it on the right, past the poles if the steps go that far.
        let toWarm = Hue.difference(from: base.h, to: warmPole) < 0 ? -1.0 : 1.0
        let temperature = row(tinted: isNeutral) { k in
            OKLCH(L: base.L, C: tintedC, h: Hue.normalised(base.h - toWarm * temperatureStep * k))
        }
        return AlternativeStrip(hue: hue, chroma: chroma, lightness: lightness, temperature: temperature)
    }
}

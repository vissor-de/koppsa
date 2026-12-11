import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct HarmonyTests {
    static let offsets: [HarmonyStructure: [Double]] = [
        .analogous: [0, -30, 30],
        .complementary: [0, 180],
        .split: [0, 150, 210],
        .triad: [0, 120, 240],
        .square: [0, 90, 180, 270],
        .rectangle: [0, 60, 180, 240],
    ]

    @Test(arguments: HarmonyStructure.allCases, [1.0, 0.5])
    func slotsSitAtStretchedOffsets(structure: HarmonyStructure, stretch: Double) throws {
        let p = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: structure, stretch: stretch))
        print("Harmony 266 \(structure) stretch \(stretch): \(p.tones.map(\.hex).joined(separator: " "))")
        if p.tones.count != 5 { print("Harmony 266 \(structure) stretch \(stretch): \(p.tones.count) tones, makeDistinct dropped \(5 - p.tones.count)") }
        #expect(p.tones.count == 5)
        #expect(p.source == .harmony(structure: structure.rawValue, baseHue: 266))
        #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
        let want = Self.offsets[structure]!.map { Hue.normalised(266 + $0 * stretch) }
        let slots = Array(p.tones.prefix(want.count))
        for (tone, h) in zip(slots, want) {
            #expect(abs(Hue.difference(from: h, to: tone.color.h)) <= 0.5, "\(structure) \(stretch): h \(tone.color.h), want \(h)")
            #expect(tone.origin == .harmony)
        }
        for t in p.tones {
            #expect(t.color.isInGamut(.sRGB))
            #expect(t.name == nil && t.role == nil && !t.locked)
        }
    }

    @Test(arguments: HarmonyStructure.allCases)
    func highBaseChromaIsCappedByMaxChroma(structure: HarmonyStructure) {
        let p = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: structure, baseChroma: 0.30))
        let n = Self.offsets[structure]!.count
        for t in p.tones.prefix(n) {
            let cap = 0.95 * MaxChroma.exact(L: t.color.L, h: t.color.h, gamut: .sRGB)
            #expect(t.color.C <= cap + 1e-9, "\(structure): C \(t.color.C), cap \(cap)")
            #expect(t.color.C < 0.30)
        }
    }

    @Test func isDeterministic() {
        for structure in HarmonyStructure.allCases {
            let s = HarmonySettings(baseHue: 266, structure: structure, stretch: 1.2, baseChroma: 0.2)
            let a = HarmonyGenerator.palette(s), b = HarmonyGenerator.palette(s)
            #expect(a.tones.map(\.color) == b.tones.map(\.color))
            #expect(a.tones.map(\.weight) == b.tones.map(\.weight))
        }
    }

    @Test func complementaryFillsWithLightDarkNeutral() {
        let p = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .complementary))
        let fill = p.tones.dropFirst(2).map(\.color)
        #expect(fill.count == 3)
        #expect(fill.map(\.L) == [0.96, 0.22, 0.55])
    }

    /// A mood word's lightness span (H7): the hue slots spread across it, the base hue at its middle, the fill kept.
    @Test func lightnessSpanMovesTheHueSlots() {
        let plain = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .triad, baseChroma: 0.05))
        let span = 0.555...1.0
        let moody = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .triad, baseChroma: 0.05,
                                                             lightness: 0.15...0.45))
        let hueL = moody.tones.prefix(3).map(\.color.L)
        for (L, want) in zip(hueL, [0.30, 0.225, 0.375]) { #expect(abs(L - want) <= 0.002, "L \(L), want \(want)") }
        #expect(moody.id != plain.id)
        #expect(moody == HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .triad, baseChroma: 0.05,
                                                                   lightness: 0.15...0.45)))
        // An upper bound past 0.98 is clamped.
        let high = HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .analogous, lightness: span))
        #expect(high.tones.allSatisfy { $0.color.L <= 0.98 + 1e-9 })
        // Nil keeps the spaced levels and the old identity.
        #expect(HarmonyGenerator.palette(HarmonySettings(baseHue: 266, structure: .triad, baseChroma: 0.05, lightness: nil)) == plain)
    }
}

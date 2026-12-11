import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Seed and harmony generators derive their IDs from their inputs, so the same call gives the same IDs.
@Suite struct GeneratorIDTests {
    @Test func seedProposalsRepeatIDs() {
        let seed = OKLCH(hex: "#B4532A")!
        let a = SeedGenerator.proposals(seed: seed), b = SeedGenerator.proposals(seed: seed)
        #expect(a == b)
        for p in a {
            #expect(Set(p.palette.tones.map(\.id)).count == p.palette.tones.count)
        }
        let all = a.flatMap { $0.palette.tones.map(\.id) } + a.map(\.palette.id)
        #expect(Set(all).count == all.count)                          // unique across the four proposals
        let other = SeedGenerator.proposals(seed: OKLCH(hex: "#2A53B4")!)
        #expect(Set(other.flatMap { $0.palette.tones.map(\.id) }).isDisjoint(with: all))
    }

    @Test func harmonyRepeatsIDs() {
        for structure in HarmonyStructure.allCases {
            let s = HarmonySettings(baseHue: 40, structure: structure, stretch: 1.1, baseChroma: 0.14)
            let a = HarmonyGenerator.palette(s), b = HarmonyGenerator.palette(s)
            #expect(a == b)
            #expect(Set(a.tones.map(\.id)).count == a.tones.count)
            var other = s
            other.baseHue = 41
            #expect(Set(HarmonyGenerator.palette(other).tones.map(\.id)).isDisjoint(with: a.tones.map(\.id)))
        }
    }
}

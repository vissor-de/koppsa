import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct SeedTests {
    static let fuji = OKLCH(hex: "#1f40b6")!

    static func describe(_ p: SeedProposal) -> String {
        "\(p.kind): \(p.palette.tones.map(\.hex).joined(separator: " "))"
    }

    /// Within 0.5°, or anywhere when gamut mapping moved the tone (its C is below the requested one).
    static func hueClose(_ a: Double, _ b: Double) -> Bool {
        abs(Hue.difference(from: a, to: b)) <= 0.5
    }

    @Test func fourProposalsForFujiBlue() throws {
        let proposals = SeedGenerator.proposals(seed: Self.fuji)
        for p in proposals { print("Seed #1f40b6 \(Self.describe(p))") }
        #expect(proposals.map(\.kind) == SeedProposalKind.allCases)
        for p in proposals {
            let tones = p.palette.tones
            #expect((3...5).contains(tones.count), "\(p.kind) has \(tones.count) tones")
            let first = try #require(tones.first)
            #expect(first.color == Self.fuji)
            #expect(first.locked)
            #expect(first.origin == .seed)
            #expect(p.palette.source == .seed(Self.fuji))
            #expect(abs(tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
            for t in tones {
                #expect(t.color.isInGamut(.sRGB))
                #expect(t.name == nil && t.role == nil)
            }
            for (i, a) in tones.enumerated() {
                for b in tones[(i + 1)...] {
                    let d = a.color.lab.distance(to: b.color.lab)
                    #expect(d >= Threshold.distinct, "\(p.kind): \(a.hex) and \(b.hex) are \(d) apart")
                }
            }
        }
    }

    @Test func analogousHuesSitAroundTheSeed() throws {
        let p = try #require(SeedGenerator.proposals(seed: Self.fuji).first { $0.kind == .analogous })
        let others = p.palette.tones.dropFirst()
        try #require(others.count == 4)
        let offsets = [-50.0, -25, 25, 50]
        for (tone, offset) in zip(others, offsets) {
            let want = Hue.normalised(Self.fuji.h + offset)
            let wantC = min(0.85 * Self.fuji.C, 0.95 * MaxChroma.exact(L: tone.color.L, h: want, gamut: .sRGB))
            let mapped = tone.color.C < wantC - 1e-6
            print(String(format: "analogous offset %+.0f: h %.3f (want %.3f), C %.4f", offset, tone.color.h, want, tone.color.C))
            #expect(mapped || Self.hueClose(tone.color.h, want), "offset \(offset): h \(tone.color.h), want \(want)")
        }
    }

    @Test func highContrastAccentReachesThreeAgainstLightGround() throws {
        let p = try #require(SeedGenerator.proposals(seed: Self.fuji).first { $0.kind == .highContrast })
        let light = try #require(p.palette.tones.first { abs($0.color.L - 0.96) <= 0.03 && $0.color.C <= 0.01 })
        let accentHue = Hue.normalised(Self.fuji.h + 150)
        let accent = try #require(p.palette.tones.first {
            $0.color.C >= 0.05 && abs(Hue.difference(from: accentHue, to: $0.color.h)) <= 10
        })
        let ratio = WCAG.ratio(accent.color, light.color)
        print("High contrast accent \(accent.hex) against \(light.hex): \(ratio)")
        #expect(ratio >= 3.0)
    }

    @Test(arguments: ["#FFFFFF", "#000000", "#808080"])
    func edgeSeedsStayFirstAndLocked(hex: String) throws {
        let seed = try #require(OKLCH(hex: hex))
        let proposals = SeedGenerator.proposals(seed: seed)
        #expect(proposals.count == 4)
        for p in proposals {
            print("Seed \(hex) \(Self.describe(p))")
            let first = try #require(p.palette.tones.first)
            #expect(first.color == seed)
            #expect(first.locked)
            #expect((3...5).contains(p.palette.tones.count))
            for t in p.palette.tones { #expect(t.color.isInGamut(.sRGB)) }
        }
    }

    /// Tones that are not the seed and not built from a hue offset: grounds, anchors and neutrals, by their
    /// construction index (before makeDistinct, which drops nothing here).
    static let groundIndices: [SeedProposalKind: [Int]] = [
        .analogous: [], .complementary: [2, 3, 4], .mutedCompanion: [4], .highContrast: [1, 2, 4],
    ]

    @Test(arguments: ["#FFFFFF", "#000000", "#808080"])
    func huelessSeedsGiveUntintedGrounds(hex: String) throws {
        let seed = try #require(OKLCH(hex: hex))
        for p in SeedGenerator.proposals(seed: seed) {
            let tones = p.palette.tones
            try #require(tones.count == 5)
            for i in Self.groundIndices[p.kind]! {
                #expect(tones[i].color.C == 0, "\(hex) \(p.kind) tone \(i): \(tones[i].hex) C \(tones[i].color.C)")
            }
        }
    }

    @Test(arguments: ["#1f40b6", "#FFFFFF", "#000000", "#808080"])
    func highContrastAccentPassesAgainstFinalLightGround(hex: String) throws {
        let seed = try #require(OKLCH(hex: hex))
        let p = try #require(SeedGenerator.proposals(seed: seed).first { $0.kind == .highContrast })
        let tones = p.palette.tones
        try #require(tones.count == 5)
        let ratio = WCAG.ratio(tones[3].color, tones[2].color)
        print("High contrast \(hex): accent \(tones[3].hex) on light ground \(tones[2].hex): \(ratio)")
        #expect(ratio >= 3.0)
    }
}

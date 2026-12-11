import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct WhatsMissingTests {
    static let snow = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let reed = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let fuji = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    static let night = UUID(uuidString: "00000000-0000-0000-0000-000000000005")!

    static func hex(_ c: OKLCH) -> String { c.mapped(to: .sRGB).hex }

    @Test func fujiDawnGetsTheThreeDesignGaps() throws {
        let s = WhatsMissing.suggestions(for: Fixtures.fujiDawn)
        for x in s {
            print(String(format: "Fuji suggestion %@  %@  L %.4f C %.4f h %.2f", "\(x.kind)", Self.hex(x.color), x.color.L, x.color.C, x.color.h))
        }
        try #require(s.count == 3)
        #expect(s[0].kind == .lightnessGap(lighter: Self.snow, darker: Self.fuji))
        #expect(s[0].color.L >= 0.66 && s[0].color.L <= 0.72)
        #expect(s[1].kind == .lightnessGap(lighter: Self.fuji, darker: Self.night))
        #expect(s[1].color.L >= 0.28 && s[1].color.L <= 0.34)
        #expect(s[2].kind == .signal(near: Self.reed))
        #expect(s[2].color.h >= 17 && s[2].color.h <= 27)
        for x in s { #expect(x.color.isInGamut(.sRGB)) }
    }

    @Test func midGreysGetDarkAnchorAndLightGroundFirst() throws {
        let tones = [0.45, 0.50, 0.55, 0.60, 0.65].map { Tone(color: OKLCH(L: $0, C: 0, h: 0), weight: 0.2) }
        let p = try Palette(name: "greys", tones: tones, source: .manual)
        let s = WhatsMissing.suggestions(for: p)
        print("Mid greys: \(s.map { "\($0.kind) \(Self.hex($0.color))" })")
        try #require(s.count >= 2)
        #expect(s[0].kind == .darkAnchor)
        #expect(s[1].kind == .lightGround)
        #expect(abs(s[0].color.L - 0.22) <= 1e-9)
        #expect(abs(s[1].color.L - 0.96) <= 1e-9)
        #expect(s[0].color.C == 0)
        #expect(s[1].color.C == 0)
    }

    static func samplePalettes() throws -> [Palette] {
        var rng = SplitMix64(seed: 21)
        var palettes = [Fixtures.fujiDawn]
        for _ in 0..<100 {
            let n = 2 + Int(rng.next() % 9)
            let tones = (0..<n).map { _ in
                Tone(color: OKLCH(L: rng.nextUnit(), C: rng.nextUnit() * 0.25, h: rng.nextUnit() * 360).mapped(to: .sRGB),
                     weight: 0.05 + rng.nextUnit())
            }
            palettes.append(try Palette(name: "r", tones: tones, source: .manual))
        }
        return palettes
    }

    @Test func suggestionsAreDistinctAndAtMostThree() throws {
        for p in try Self.samplePalettes() {
            let s = WhatsMissing.suggestions(for: p)
            #expect(s.count <= WhatsMissing.maxSuggestions)
            let toneLabs = p.tones.map { $0.color.mapped(to: .sRGB).lab }
            for (i, x) in s.enumerated() {
                #expect(x.color.isInGamut(.sRGB))
                for t in toneLabs { #expect(x.color.lab.distance(to: t) >= Threshold.distinct) }
                for y in s[..<i] { #expect(x.color.lab.distance(to: y.color.lab) >= Threshold.distinct) }
            }
        }
    }

    @Test func addingPlacesAndRenormalises() throws {
        let base = Fixtures.fujiDawn
        let first = try #require(WhatsMissing.suggestions(for: base).first)
        let p = try base.adding(first)
        #expect(p.tones.count == 6)
        #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
        let closest = try #require(base.tones.min { abs($0.color.L - first.color.L) < abs($1.color.L - first.color.L) })
        let at = try #require(p.tones.firstIndex { $0.id == closest.id })
        let added = p.tones[at + 1]
        #expect(added.color == first.color)
        #expect(added.origin == .manual && added.name == nil && added.role == nil && !added.locked)
        print("Added after \(closest.name ?? "?") at index \(at + 1), weight \(added.weight)")
    }

    @Test func addingAtTwelveThrows() throws {
        let tones = (0..<12).map { Tone(color: OKLCH(L: 0.1 + Double($0) * 0.07, C: 0.1, h: Double($0) * 30), weight: 1) }
        let p = try Palette(name: "twelve", tones: tones, source: .manual)
        let s = Suggestion(kind: .darkAnchor, color: OKLCH(L: 0.22, C: 0.02, h: 0))
        #expect(throws: EditError.toneCount) { try p.adding(s) }
    }
}

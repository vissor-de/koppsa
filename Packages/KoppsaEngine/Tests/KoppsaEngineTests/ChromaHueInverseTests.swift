import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step H9b: the base chroma and base hue that give a wanted displayed value under the palette's dials.
@Suite struct ChromaHueInverseTests {
    static func dialled() -> Palette {
        var p = Fixtures.fujiDawn
        p.dials = DialState(temperature: 0.4, chroma: 0.3, contrast: 0.2, fade: 0.3)
        return p
    }

    static func shown(_ p: Palette, _ id: UUID, _ edit: (inout OKLCH) -> Void) -> OKLCH {
        var q = p
        let i = q.tones.firstIndex { $0.id == id }!
        edit(&q.tones[i].color)
        return q.displayed.tones[i].color
    }

    @Test func reachableChromaLandsWithinHalfAThousandth() throws {
        let p = Self.dialled()
        var checked = 0
        for t in p.tones where !t.locked {
            let hi = Self.shown(p, t.id) { $0.C = MaxChroma.exact(L: t.color.L, h: t.color.h, gamut: .sRGB) }.C
            let lo = Self.shown(p, t.id) { $0.C = 0 }.C
            for wanted in [0.04, 0.08, 0.12] where wanted > lo + 0.001 && wanted < hi - 0.001 {
                let base = try #require(DialInverse.baseChroma(for: wanted, tone: t.id, in: p))
                let got = Self.shown(p, t.id) { $0.C = base }.C
                #expect(abs(got - wanted) <= 0.0005, "\(t.hex) wanted \(wanted) got \(got)")
                checked += 1
            }
        }
        #expect(checked >= 6)
    }

    @Test func chromaAtTheLimitsStopsAtTheNearestReachableValue() throws {
        let p = Self.dialled()
        let t = p.tones.first { !$0.locked }!
        let top = try #require(DialInverse.baseChroma(for: 0.6, tone: t.id, in: p))
        #expect(abs(top - MaxChroma.exact(L: t.color.L, h: t.color.h, gamut: .sRGB)) < 1e-12)
        #expect(try #require(DialInverse.baseChroma(for: -1, tone: t.id, in: p)) == 0)
    }

    @Test func reachableHueLandsWithinATenthOfADegree() throws {
        let p = Self.dialled()
        var checked = 0
        for t in p.tones where !t.locked && t.color.C > 0.05 {
            for wanted in [10.0, 95, 180, 266, 350] {
                let base = try #require(DialInverse.baseHue(for: wanted, tone: t.id, in: p))
                #expect((0..<360).contains(base))
                let got = Self.shown(p, t.id) { $0.h = base }.h
                // The nearest displayed hue any base hue reaches (a 0.1° scan); clipping to sRGB can bend it.
                let nearest = (0..<3600).map { k in
                    abs(Hue.difference(from: Self.shown(p, t.id) { $0.h = Double(k) / 10 }.h, to: wanted))
                }.min()!
                let miss = abs(Hue.difference(from: got, to: wanted))
                #expect(miss <= max(0.1, nearest + 0.1), "\(t.hex) wanted \(wanted) got \(got), nearest \(nearest)")
                if nearest <= 0.01 { #expect(miss <= 0.1) }
                checked += 1
            }
        }
        #expect(checked >= 10)
    }

    @Test func neutralDialsLockedTonesAndUnknownIDs() throws {
        let p = Fixtures.fujiDawn
        let t = p.tones.first { $0.color.C > 0.05 }!
        let c = try #require(DialInverse.baseChroma(for: 0.05, tone: t.id, in: p))
        #expect(abs(Self.shown(p, t.id) { $0.C = c }.C - 0.05) <= 0.0005)
        let h = try #require(DialInverse.baseHue(for: 120, tone: t.id, in: p))
        #expect(abs(Hue.difference(from: Self.shown(p, t.id) { $0.h = h }.h, to: 120)) <= 0.1)
        var q = Self.dialled()
        let i = q.tones.firstIndex { !$0.locked }!
        q.tones[i].locked = true
        #expect(DialInverse.baseChroma(for: 0.07, tone: q.tones[i].id, in: q) == 0.07)
        #expect(DialInverse.baseHue(for: 400, tone: q.tones[i].id, in: q) == 40)
        #expect(DialInverse.baseChroma(for: 0.1, tone: UUID(), in: q) == nil)
        #expect(DialInverse.baseHue(for: 10, tone: UUID(), in: q) == nil)
    }

    @Test func deterministic() {
        let p = Self.dialled()
        let id = p.tones[3].id
        let c = DialInverse.baseChroma(for: 0.09, tone: id, in: p)
        let h = DialInverse.baseHue(for: 200, tone: id, in: p)
        #expect((0..<5).allSatisfy { _ in
            DialInverse.baseChroma(for: 0.09, tone: id, in: p) == c && DialInverse.baseHue(for: 200, tone: id, in: p) == h
        })
    }
}

import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step H9a: the base lightness that gives a wanted displayed lightness under the palette's dials.
@Suite struct LightnessInverseTests {
    static func dialled() -> Palette {
        var p = Fixtures.fujiDawn
        p.dials = DialState(temperature: 0.2, chroma: 0.1, contrast: 0.6, fade: 0.5)
        return p
    }

    static func shown(_ p: Palette, _ id: UUID, base: Double) -> Double {
        var q = p
        let i = q.tones.firstIndex { $0.id == id }!
        q.tones[i].color.L = base
        return q.displayed.tones[i].color.L
    }

    @Test func reachableTargetsLandWithinAThousandth() throws {
        let p = Self.dialled()
        for t in p.tones where !t.locked {
            for wanted in [0.35, 0.5, 0.62, 0.7] {
                let lo = Self.shown(p, t.id, base: 0), hi = Self.shown(p, t.id, base: 1)
                guard wanted > lo, wanted < hi else { continue }
                let base = try #require(DialInverse.baseLightness(for: wanted, tone: t.id, in: p))
                #expect((0...1).contains(base))
                #expect(abs(Self.shown(p, t.id, base: base) - wanted) < 0.001, "\(t.hex) \(wanted)")
            }
        }
    }

    @Test func unreachableTargetsStopAtTheNearestReachableValue() throws {
        let p = Self.dialled()
        let t = p.tones.first { !$0.locked }!
        // Fade pulls every lightness toward 0.92, so 0.02 and 1.0 are out of reach.
        let low = try #require(DialInverse.baseLightness(for: 0.0, tone: t.id, in: p))
        let high = try #require(DialInverse.baseLightness(for: 1.0, tone: t.id, in: p))
        #expect(low == 0)
        #expect(high == 1)
        #expect(Self.shown(p, t.id, base: low) > 0.0)
        #expect(Self.shown(p, t.id, base: high) < 1.0)
    }

    @Test func neutralDialsAndLockedTonesGiveTheWantedValue() throws {
        let p = Fixtures.fujiDawn
        let t = p.tones[2]
        let base = try #require(DialInverse.baseLightness(for: 0.55, tone: t.id, in: p))
        #expect(abs(Self.shown(p, t.id, base: base) - 0.55) < 0.001)
        var q = Self.dialled()
        let i = q.tones.firstIndex { !$0.locked }!
        q.tones[i].locked = true
        #expect(DialInverse.baseLightness(for: 0.4, tone: q.tones[i].id, in: q) == 0.4)
        #expect(DialInverse.baseLightness(for: 0.4, tone: UUID(), in: q) == nil)
    }

    @Test func deterministic() {
        let p = Self.dialled()
        let id = p.tones[3].id
        let a = DialInverse.baseLightness(for: 0.5, tone: id, in: p)
        #expect((0..<5).allSatisfy { _ in DialInverse.baseLightness(for: 0.5, tone: id, in: p) == a })
    }
}

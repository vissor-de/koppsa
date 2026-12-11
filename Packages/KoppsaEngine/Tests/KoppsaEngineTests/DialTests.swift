import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct DialTests {
    static func with(_ dials: DialState, locked: [Int] = []) -> Palette {
        var p = Fixtures.fujiDawn
        p.dials = dials
        for i in locked { p.tones[i].locked = true }
        return p
    }

    static func describe(_ s: MoodSignature) -> String {
        String(format: "Lmean %.6f Cmean %.6f temperature %.6f contrast %.6f", s.Lmean, s.Cmean, s.temperature, s.contrast)
    }

    @Test func neutralDialsKeepBaseTones() {
        let p = Fixtures.fujiDawn
        #expect(p.dials == .neutral && p.dials.isNeutral)
        let shown = p.displayed
        #expect(shown.dials == .neutral)
        for (base, d) in zip(p.tones, shown.tones) {
            let mapped = base.color.mapped(to: .sRGB)
            #expect(abs(d.color.L - mapped.L) <= 1e-9)
            #expect(abs(d.color.C - mapped.C) <= 1e-9)
            #expect(abs(Hue.difference(from: mapped.h, to: d.color.h)) <= 1e-9 || !mapped.hasHue)
        }
    }

    @Test func extremesMoveTheSignature() {
        let base = Fixtures.fujiDawn.signature
        func sig(_ d: DialState) -> MoodSignature { Self.with(d).displayed.signature }
        print("base:            \(Self.describe(base))")

        let warm = sig(DialState(temperature: 1, chroma: 0, contrast: 0, fade: 0))
        let cool = sig(DialState(temperature: -1, chroma: 0, contrast: 0, fade: 0))
        print("temperature +1:  \(Self.describe(warm))")
        print("temperature -1:  \(Self.describe(cool))")
        #expect(warm.temperature > base.temperature)
        #expect(cool.temperature < base.temperature)

        let rich = sig(DialState(temperature: 0, chroma: 1, contrast: 0, fade: 0))
        let muted = sig(DialState(temperature: 0, chroma: -1, contrast: 0, fade: 0))
        print("chroma +1:       \(Self.describe(rich))")
        print("chroma -1:       \(Self.describe(muted))")
        #expect(rich.Cmean > base.Cmean)
        #expect(muted.Cmean < base.Cmean)

        let wide = sig(DialState(temperature: 0, chroma: 0, contrast: 1, fade: 0))
        let narrow = sig(DialState(temperature: 0, chroma: 0, contrast: -1, fade: 0))
        print("contrast +1:     \(Self.describe(wide))")
        print("contrast -1:     \(Self.describe(narrow))")
        #expect(wide.contrast > base.contrast)
        #expect(narrow.contrast < base.contrast)

        let faded = sig(DialState(temperature: 0, chroma: 0, contrast: 0, fade: 1))
        print("fade 1:          \(Self.describe(faded))")
        #expect(faded.Lmean > base.Lmean)
        #expect(faded.Cmean < base.Cmean)
    }

    static let extremes: [DialState] = [
        DialState(temperature: 1, chroma: 0, contrast: 0, fade: 0),
        DialState(temperature: -1, chroma: 0, contrast: 0, fade: 0),
        DialState(temperature: 0, chroma: 1, contrast: 0, fade: 0),
        DialState(temperature: 0, chroma: -1, contrast: 0, fade: 0),
        DialState(temperature: 0, chroma: 0, contrast: 1, fade: 0),
        DialState(temperature: 0, chroma: 0, contrast: -1, fade: 0),
        DialState(temperature: 0, chroma: 0, contrast: 0, fade: 1),
        DialState(temperature: 1, chroma: 1, contrast: 1, fade: 1),
        DialState(temperature: -1, chroma: -1, contrast: -1, fade: 1),
    ]

    @Test(arguments: extremes)
    func lockedTonesAndBaseAreUntouched(_ dials: DialState) {
        let p = Self.with(dials, locked: [1, 3])
        let before = p.tones
        let shown = p.displayed
        #expect(p.tones == before)
        #expect(shown.tones[1] == p.tones[1])
        #expect(shown.tones[3] == p.tones[3])
        for t in shown.tones { #expect(t.color.isInGamut(.sRGB)) }
        #expect(shown.tones.map(\.id) == p.tones.map(\.id))
        #expect(shown.tones.map(\.weight) == p.tones.map(\.weight))
    }

    @Test func valuesAreClamped() {
        let a = Self.with(DialState(temperature: 5, chroma: -9, contrast: 3, fade: 2)).displayed
        let b = Self.with(DialState(temperature: 1, chroma: -1, contrast: 1, fade: 1)).displayed
        #expect(a.tones.map(\.color) == b.tones.map(\.color))
    }

    @Test func warmHalfAndFade() {
        let shown = Self.with(DialState(temperature: 0.5, chroma: 0, contrast: 0, fade: 0.3)).displayed
        print("temperature +0.5, fade 0.3: \(shown.tones.map(\.hex))")
        #expect(shown.tones.count == 5)
    }

    @Test func decodingWithoutDialsGivesNeutral() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var p = Fixtures.fujiDawn
        p.dials = DialState(temperature: 0.4, chroma: 0, contrast: 0, fade: 0)
        var object = try #require(try JSONSerialization.jsonObject(with: encoder.encode(p)) as? [String: Any])
        #expect(object["dials"] != nil)
        object.removeValue(forKey: "dials")
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Palette.self, from: data)
        #expect(decoded.dials == .neutral)
        #expect(decoded.tones == p.tones)
    }

    @Test func dialsRoundTrip() throws {
        var p = Fixtures.fujiDawn
        p.dials = DialState(temperature: -0.2, chroma: 0.5, contrast: 0.1, fade: 0.7)
        let decoded = try JSONDecoder().decode(Palette.self, from: JSONEncoder().encode(p))
        #expect(decoded == p)
    }

    @Test func dialRangesAndNeutral() {
        #expect(DialState.Dial.allCases == [.temperature, .chroma, .contrast, .fade])
        #expect(DialState.Dial.temperature.range == -1...1)
        #expect(DialState.Dial.chroma.range == -1...1)
        #expect(DialState.Dial.contrast.range == -1...1)
        #expect(DialState.Dial.fade.range == 0...1)
        for dial in DialState.Dial.allCases { #expect(DialState.neutral[dial] == dial.neutral) }
        var s = DialState.neutral
        s[.temperature] = 0.25
        s[.chroma] = -0.5
        s[.contrast] = 0.75
        s[.fade] = 0.1
        #expect(s == DialState(temperature: 0.25, chroma: -0.5, contrast: 0.75, fade: 0.1))
        #expect(s[.chroma] == -0.5)
        #expect(DialState.Dial.fade.clamp(2) == 1)
        #expect(DialState.Dial.temperature.clamp(-3) == -1)
    }
}

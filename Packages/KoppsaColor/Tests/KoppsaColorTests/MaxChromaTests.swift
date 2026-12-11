import Foundation
import Testing
@testable import KoppsaColor

@Suite struct MaxChromaTests {
    @Test(arguments: Gamut.allCases)
    func exactIsTheStrictGamutEdge(_ gamut: Gamut) {
        var rng = SplitMix64(seed: 11)
        var checked = 0
        while checked < 500 {
            let L = rng.nextUnit(), h = rng.nextHalfOpen() * 360
            if L <= 0.001 || L >= 0.999 { continue }
            checked += 1
            let c = MaxChroma.exact(L: L, h: h, gamut: gamut)
            #expect(OKLCH(L: L, C: c, h: h).isStrictlyInGamut(gamut), "L \(L) h \(h) C \(c)")
            #expect(!OKLCH(L: L, C: c + 0.001, h: h).isStrictlyInGamut(gamut), "L \(L) h \(h) C \(c) + 0.001")
        }
    }

    @Test func p3NeverSmallerThanSRGB() {
        var rng = SplitMix64(seed: 13)
        for _ in 0..<500 {
            let L = rng.nextUnit(), h = rng.nextHalfOpen() * 360
            let s = MaxChroma.exact(L: L, h: h, gamut: .sRGB)
            let p = MaxChroma.exact(L: L, h: h, gamut: .displayP3)
            #expect(p >= s, "L \(L) h \(h): P3 \(p) < sRGB \(s)")
        }
    }

    @Test(arguments: Gamut.allCases)
    func tableMatchesExactAtGridPoints(_ gamut: Gamut) {
        let table = gamut == .sRGB ? MaxChromaTables.sRGB : MaxChromaTables.displayP3
        #expect(table.gamut == gamut)
        var worst = 0.0
        for i in 0...100 {
            for j in 0..<360 {
                let L = Double(i) / 100, h = Double(j)
                worst = max(worst, abs(table.value(L: L, h: h) - MaxChroma.exact(L: L, h: h, gamut: gamut)))
            }
        }
        #expect(worst <= 1e-12, "worst grid difference \(worst)")
    }

    @Test(arguments: Gamut.allCases)
    func interpolationError(_ gamut: Gamut) {
        let table = gamut == .sRGB ? MaxChromaTables.sRGB : MaxChromaTables.displayP3
        var rng = SplitMix64(seed: 17)
        var sum = 0.0, worst = 0.0, worstAt = (0.0, 0.0)
        for _ in 0..<2_000 {
            let L = rng.nextUnit(), h = rng.nextHalfOpen() * 360
            let d = abs(table.value(L: L, h: h) - MaxChroma.exact(L: L, h: h, gamut: gamut))
            sum += d
            if d > worst { worst = d; worstAt = (L, h) }
        }
        let mean = sum / 2_000
        print("\(gamut) table error: mean \(mean), max \(worst) at L \(worstAt.0) h \(worstAt.1)")
        #expect(mean < 0.001)
        // The 1° hue grid cannot follow the sharp corner in maximum chroma at the sRGB blue primary
        // (h ≈ 264.05). This is accepted because the table only draws slider gamut edges in the UI;
        // colour decisions use MaxChroma.exact (doc 02, 5.3).
        #expect(worst < 0.04)
    }

    @Test func hueWrapsAndLightnessClamps() {
        let t = MaxChromaTables.sRGB
        #expect(t.value(L: 0.5, h: 360) == t.value(L: 0.5, h: 0))
        #expect(t.value(L: 0.5, h: -1) == t.value(L: 0.5, h: 359))
        #expect(t.value(L: 1.5, h: 40) == t.value(L: 1, h: 40))
        #expect(t.value(L: -0.5, h: 40) == t.value(L: 0, h: 40))
        let between = t.value(L: 0.5, h: 359.5)
        let expected = (t.value(L: 0.5, h: 359) + t.value(L: 0.5, h: 0)) / 2
        #expect(abs(between - expected) < 1e-15)
    }

    @Test(arguments: Gamut.allCases)
    func dataRoundTrips(_ gamut: Gamut) throws {
        let t = gamut == .sRGB ? MaxChromaTables.sRGB : MaxChromaTables.displayP3
        let data = t.data
        #expect(data.count == 5 + 101 * 360 * 8)
        let back = try #require(MaxChromaTable(data: data))
        #expect(back == t)
        #expect(back.gamut == gamut)
    }

    @Test func rejectsBadData() {
        var data = MaxChromaTables.sRGB.data
        data[0] = UInt8(ascii: "X")
        #expect(MaxChromaTable(data: data) == nil)

        var badGamut = MaxChromaTables.sRGB.data
        badGamut[4] = 7
        #expect(MaxChromaTable(data: badGamut) == nil)

        #expect(MaxChromaTable(data: MaxChromaTables.sRGB.data.dropLast()) == nil)
        #expect(MaxChromaTable(data: Data()) == nil)
    }
}

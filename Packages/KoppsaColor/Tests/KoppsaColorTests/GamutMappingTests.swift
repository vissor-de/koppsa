import Testing
@testable import KoppsaColor

@Suite struct GamutMappingTests {
    static func samples() -> [OKLCH] {
        var rng = SplitMix64(seed: 7)
        return (0..<10_000).map { _ in
            OKLCH(L: rng.nextUnit(), C: rng.nextUnit() * 0.4, h: rng.nextHalfOpen() * 360)
        }
    }

    @Test(arguments: Gamut.allCases)
    func mappingContract(_ gamut: Gamut) {
        var outOfGamutInputs = 0, clipExits = 0
        for c in Self.samples() {
            let trace = c.mappedWithTrace(to: gamut)
            let m = trace.result
            #expect(m == c.mapped(to: gamut))
            #expect(m.isInGamut(gamut), "\(c) mapped to \(m) is not in \(gamut)")

            if c.isInGamut(gamut) {
                #expect(m == c, "in-gamut \(c) changed to \(m)")
                continue
            }
            outOfGamutInputs += 1
            if let source = trace.clippedFrom {
                clipExits += 1
                // Clip early exit: within jnd of the colour it was clipped from (doc 02, 16.3).
                #expect(m.lab.distance(to: source.lab) < Threshold.jnd)
                #expect(source.L == c.L && source.h == c.h)
            } else {
                #expect(abs(m.L - c.L) <= 1e-6, "L moved: \(c) -> \(m)")
                #expect(abs(m.h - c.h) <= 1e-6, "h moved: \(c) -> \(m)")
                #expect(m.C <= c.C)
            }
        }
        print("\(gamut): \(outOfGamutInputs) of 10000 inputs out of gamut, \(clipExits) took the clip exit")
    }

    @Test(arguments: Gamut.allCases)
    func lightnessAtOrAboveOneIsWhite(_ gamut: Gamut) {
        for L in [1.0, 1.2] {
            let m = OKLCH(L: L, C: 0.2, h: 120).mapped(to: gamut)
            #expect(m == OKLCH(L: 1, C: 0, h: 120))
            #expect(m.isInGamut(gamut))
        }
    }

    @Test(arguments: Gamut.allCases)
    func lightnessAtOrBelowZeroIsBlack(_ gamut: Gamut) {
        for L in [0.0, -0.1] {
            let m = OKLCH(L: L, C: 0.2, h: 300).mapped(to: gamut)
            #expect(m == OKLCH(L: 0, C: 0, h: 300))
            #expect(m.isInGamut(gamut))
        }
    }
}

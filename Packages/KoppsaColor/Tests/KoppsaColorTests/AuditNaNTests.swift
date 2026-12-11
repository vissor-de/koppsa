import Foundation
import Testing
@testable import KoppsaColor

/// Audit 1, S3: no NaN or infinite channel crashes a conversion. Each counts as 0, and the colour is then gamut
/// mapped; no conversion hands one on. The case that trapped before runs in a child process.
@Suite struct AuditNaNTests {
    static let bad: [Double] = [.nan, .infinity, -.infinity, .signalingNaN]

    @Test func hexNeverTrapsAndReadsBadChannelsAsZero() {
        for v in Self.bad {
            #expect(RGB(r: v, g: 0.5, b: 1).hex == RGB(r: 0, g: 0.5, b: 1).hex)
            #expect(RGB(r: 0, g: 0, b: v, gamut: .displayP3).hex == "#000000")
            #expect(OKLCH(L: v, C: 0.1, h: 30).hex == OKLCH(L: 0, C: 0.1, h: 30).hex)
            #expect(OKLCH(L: 0.6, C: v, h: v).hex == OKLCH(L: 0.6, C: 0, h: 0).hex)
        }
    }

    @Test func s3DidCrashAndNowExitsCleanly() async {
        await #expect(processExitsWith: .success) {
            _ = RGB(r: .nan, g: .infinity, b: -.infinity).hex
        }
    }

    @Test func everyConversionPathComesOutFinite() {
        func finite(_ l: OKLab) -> Bool { l.L.isFinite && l.a.isFinite && l.b.isFinite }
        func finite(_ c: OKLCH) -> Bool { c.L.isFinite && c.C.isFinite && c.h.isFinite }
        func finite(_ r: LinearRGB) -> Bool { r.r.isFinite && r.g.isFinite && r.b.isFinite }
        func finite(_ r: RGB) -> Bool { r.r.isFinite && r.g.isFinite && r.b.isFinite }
        for v in Self.bad {
            // RGB and linear RGB.
            #expect(finite(RGB(r: v, g: v, b: 0.2).linear))
            #expect(finite(LinearRGB(r: v, g: 0.3, b: v).encoded))
            // To and from OKLab.
            #expect(finite(OKLab(LinearRGB(r: v, g: 0.3, b: 0.4, gamut: .displayP3))))
            #expect(finite(OKLab(L: v, a: 0.1, b: v).linearRGB(in: .sRGB)))
            #expect(finite(OKLab(L: v, a: 0.1, b: v).linearRGB(in: .displayP3)))
            // OKLCH both ways.
            #expect(finite(OKLCH(OKLab(L: 0.5, a: v, b: 0.1))))
            #expect(finite(OKLCH(L: v, C: 0.1, h: v).lab))
            #expect(finite(OKLCH(RGB(r: v, g: 0.1, b: 0.9))))
            // Gamut mapping, clipping and checks: NaN counts as 0, then mapped.
            for gamut in [Gamut.sRGB, .displayP3] {
                let mapped = OKLCH(L: 0.7, C: v, h: 120).mapped(to: gamut)
                #expect(finite(mapped) && mapped.isInGamut(gamut))
                #expect(OKLCH(L: v, C: v, h: v).mapped(to: gamut) == OKLCH(L: 0, C: 0, h: 0))
                #expect(finite(OKLCH(L: v, C: 0.2, h: 40).clipped(to: gamut)))
                #expect(finite(OKLCH(L: 0.5, C: v, h: 40).encoded(in: gamut)))
                _ = OKLCH(L: v, C: v, h: v).isInGamut(gamut)
                _ = OKLCH(L: v, C: 0.1, h: 10).gamutStatus
            }
            // Maximum chroma lookup (an index from L and h).
            let table = MaxChromaTable.build(.sRGB)
            #expect(table.value(L: v, h: v).isFinite)
            #expect(table.value(L: 0.5, h: v).isFinite)
        }
    }
}

import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step H8b: the measured value each Mood dial shows, and the offset that reaches a wanted value.
@Suite struct DialInverseTests {
    static let measuredDials: [DialState.Dial] = [.temperature, .chroma, .contrast]

    @Test func measuredValuesAreTheDisplayedSignature() {
        let p = Fixtures.fujiDawn
        let s = p.displayed.signature
        #expect(DialInverse.measured(.temperature, of: p) == s.temperature)
        #expect(DialInverse.measured(.chroma, of: p) == s.Cmean)
        #expect(DialInverse.measured(.contrast, of: p) == s.contrast)
        var faded = p
        faded.dials.fade = 0.4
        #expect(DialInverse.measured(.fade, of: faded) == 0.4)
        let equal = MoodSignature(tones: p.tones.map(\.color), weights: Array(repeating: 1, count: p.tones.count))
        print(String(format: "H8b fuji measured: temperature %+.3f, Cmean %.4f (equal weights %.4f, temperature %+.3f), contrast %.4f",
                     s.temperature, s.Cmean, equal.Cmean, equal.temperature, s.contrast))
    }

    @Test(arguments: measuredDials)
    func offsetReachesAWantedValueWithinRange(dial: DialState.Dial) {
        let p = Fixtures.fujiDawn
        let m0 = DialInverse.measured(dial, of: p)
        for delta in [-0.05, -0.02, 0.01, 0.03] {
            let wanted = m0 + delta
            let o = DialInverse.offset(for: wanted, dial: dial, palette: p)
            #expect(dial.range.contains(o))
            var q = p
            q.dials[dial] = o
            let m = DialInverse.measured(dial, of: q)
            // Never past the wanted value, never back past the start.
            if delta > 0 { #expect(m >= m0 - 1e-12 && m <= wanted + 1e-9, "\(dial) \(delta): \(m)") }
            else { #expect(m <= m0 + 1e-12 && m >= wanted - 1e-9, "\(dial) \(delta): \(m)") }
            print(String(format: "H8b %@ wanted %.4f -> offset %+.4f measured %.4f", dial.rawValue, wanted, o, m))
        }
    }

    @Test(arguments: measuredDials)
    func unreachableValuesStopAtTheLimit(dial: DialState.Dial) {
        let p = Fixtures.fujiDawn
        let up = DialInverse.offset(for: 100, dial: dial, palette: p)
        let down = DialInverse.offset(for: -100, dial: dial, palette: p)
        var hi = p, lo = p
        hi.dials[dial] = up
        lo.dials[dial] = down
        #expect(DialInverse.measured(dial, of: hi) >= DialInverse.measured(dial, of: p))
        #expect(DialInverse.measured(dial, of: lo) <= DialInverse.measured(dial, of: p))
        #expect(dial.range.contains(up) && dial.range.contains(down))
        // Asking again from the limit does not move.
        #expect(DialInverse.offset(for: 100, dial: dial, palette: hi) == up)
    }

    @Test func fadeIsItsOwnValue() {
        let p = Fixtures.fujiDawn
        #expect(DialInverse.offset(for: 0.3, dial: .fade, palette: p) == 0.3)
        #expect(DialInverse.offset(for: 2, dial: .fade, palette: p) == 1)
        #expect(DialInverse.offset(for: -1, dial: .fade, palette: p) == 0)
    }

    @Test func deterministic() {
        let p = Fixtures.fujiDawn
        for dial in Self.measuredDials {
            let a = DialInverse.offset(for: DialInverse.measured(dial, of: p) + 0.02, dial: dial, palette: p)
            let b = DialInverse.offset(for: DialInverse.measured(dial, of: p) + 0.02, dial: dial, palette: p)
            #expect(a == b)
        }
    }
}

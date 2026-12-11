import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct ModelTests {
    static func tones(_ n: Int, weight: Double = 1) -> [Tone] {
        (0..<n).map { i in Tone(color: OKLCH(L: 0.5, C: 0.1, h: Double(i) * 30), weight: weight) }
    }

    @Test(arguments: [0, 13])
    func wrongToneCountThrows(_ n: Int) {
        #expect(throws: Palette.ModelError.toneCount(n)) {
            try Palette(name: "x", tones: Self.tones(n), source: .manual)
        }
    }

    @Test(arguments: [1, 12])
    func validToneCountWorks(_ n: Int) throws {
        let p = try Palette(name: "x", tones: Self.tones(n), source: .manual)
        #expect(p.tones.count == n)
    }

    @Test func normalisedWeightsSumToOne() throws {
        var tones = Self.tones(4)
        for (i, w) in [0.3, 1.7, 2.2, 0.05].enumerated() { tones[i].weight = w }
        let p = try Palette(name: "x", tones: tones, source: .manual).normalisedWeights()
        #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
    }

    @Test func zeroWeightsBecomeEqual() throws {
        let p = try Palette(name: "x", tones: Self.tones(4, weight: 0), source: .manual).normalisedWeights()
        #expect(p.tones.allSatisfy { $0.weight == 0.25 })
    }

    @Test func lockedTonesReturnsOnlyLocked() throws {
        var tones = Self.tones(5)
        tones[1].locked = true
        tones[3].locked = true
        let p = try Palette(name: "x", tones: tones, source: .manual)
        #expect(p.lockedTones == [tones[1], tones[3]])
    }
}

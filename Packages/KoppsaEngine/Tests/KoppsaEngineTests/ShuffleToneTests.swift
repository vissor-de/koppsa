import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct ShuffleToneTests {
    static let reedID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

    @Test func reedShuffles() throws {
        let palette = Fixtures.fujiDawn
        guard case .changed(let result) = Shuffle.tone(Self.reedID, in: palette, seed: 1) else {
            Issue.record("expected .changed")
            return
        }
        let newReed = try #require(result.tones.first { $0.id == Self.reedID })
        print("Shuffled Reed: \(newReed.hex), signatureDistance \(result.signature.distance(to: palette.signature))")
        for (old, new) in zip(palette.tones, result.tones) where old.id != Self.reedID {
            #expect(old == new)
        }
        let reedIndex = try #require(palette.tones.firstIndex { $0.id == Self.reedID })
        var expectedOthers = result.tones
        expectedOthers[reedIndex] = palette.tones[reedIndex]
        #expect(expectedOthers == palette.tones)
        for other in result.tones where other.id != Self.reedID {
            #expect(newReed.color.lab.distance(to: other.color.mapped(to: .sRGB).lab) >= Threshold.distinct)
        }
        #expect(result.signature.distance(to: palette.signature) <= MoodSignature.keepsMoodLimit)
        #expect(newReed.color.isInGamut(.sRGB))
    }

    @Test func lockedToneIsNoCandidate() {
        var palette = Fixtures.fujiDawn
        palette.tones[2].locked = true
        #expect(Shuffle.tone(Self.reedID, in: palette, seed: 1) == .noCandidate)
    }

    @Test func sameSeedSameResult() {
        let a = Shuffle.tone(Self.reedID, in: Fixtures.fujiDawn, seed: 5)
        let b = Shuffle.tone(Self.reedID, in: Fixtures.fujiDawn, seed: 5)
        #expect(a == b)
    }

    @Test func zeroStrengthIsNoCandidate() {
        // At strength 0 every candidate is the tone itself, so nothing changes.
        #expect(Shuffle.tone(Self.reedID, in: Fixtures.fujiDawn, strength: 0, seed: 1) == .noCandidate)
    }
}

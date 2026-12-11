import Testing
@testable import KoppsaColor

@Suite struct HueTests {
    @Test func shortestSignedDifference() {
        #expect(Hue.difference(from: 10, to: 350) == -20)
        #expect(Hue.difference(from: 350, to: 10) == 20)
        #expect(Hue.difference(from: 0, to: 180) == -180)
    }

    @Test func normalisation() {
        #expect(Hue.normalised(-30) == 330)
        #expect(Hue.normalised(725) == 5)
        #expect(Hue.normalised(360) == 0)
        #expect(Hue.normalised(0) == 0)
    }

    @Test func meanAcrossZero() throws {
        let mean = try #require(Hue.circularMean([350, 10], weights: [1, 1]))
        #expect(min(abs(mean), abs(360 - mean)) <= 1e-9, "mean \(mean)")
    }

    @Test func meanIsNilWhenVectorsCancel() {
        #expect(Hue.circularMean([0, 180], weights: [1, 1]) == nil)
        #expect(Hue.circularMean([], weights: []) == nil)
    }

    @Test func spreadOfOneHueIsZero() {
        #expect(abs(Hue.circularSpread([42], weights: [1])) <= 1e-12)
    }

    @Test func spreadOfEvenHuesIsOne() {
        #expect(abs(Hue.circularSpread([0, 120, 240], weights: [1, 1, 1]) - 1) <= 1e-9)
    }

    @Test func spreadOfEmptyListIsZero() {
        #expect(Hue.circularSpread([], weights: []) == 0)
    }
}

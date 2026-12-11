import Testing
@testable import KoppsaEngine

@Suite struct RandomTests {
    @Test func splitMix64SeedZero() {
        var rng = SplitMix64(seed: 0)
        #expect(rng.next() == 0xE220_A839_7B1D_CDAF)
        #expect(rng.next() == 0x6E78_9E6A_A1B9_65F4)
        #expect(rng.next() == 0x06C4_5D18_8009_454F)
    }

    @Test func unitIntervalIsHalfOpen() {
        var rng = SplitMix64(seed: 3)
        for _ in 0..<10_000 {
            let u = rng.nextUnit()
            #expect(u >= 0 && u < 1)
        }
    }
}

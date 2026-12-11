import Testing
@testable import KoppsaColor

/// SplitMix64, used so the colour set is identical on every run.
struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform double in 0...1 with 53 bits of precision.
    mutating func nextUnit() -> Double {
        Double(next() >> 11) / Double((1 as UInt64) << 53 - 1)
    }
    /// Uniform double in 0..<1 with 53 bits of precision.
    mutating func nextHalfOpen() -> Double {
        Double(next() >> 11) / Double((1 as UInt64) << 53)
    }
}

@Suite struct RoundTripTests {
    @Test func linearSRGBThroughOKLabAndBack() {
        var rng = SplitMix64(seed: 42)
        var maxError = 0.0
        for _ in 0..<10_000 {
            let rgb = RGB(r: rng.nextUnit(), g: rng.nextUnit(), b: rng.nextUnit())
            let linear = rgb.linear
            let back = OKLab(linear).linearRGB(in: .sRGB)
            maxError = max(maxError, abs(back.r - linear.r), abs(back.g - linear.g), abs(back.b - linear.b))
        }
        print("Largest round-trip error: \(maxError)")
        #expect(maxError <= 1e-9)
    }
}

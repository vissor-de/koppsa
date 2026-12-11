import Foundation
import KoppsaEngine

/// Seeded draws shared by the forms: a generator per (seed, purpose, index), so one element's values never depend on
/// how many others there are.
enum Draw {
    /// Purposes, so two uses of the same seed and index never draw the same numbers.
    enum Salt: UInt64 {
        case auroraDrift = 0x6175_726f_6472_6966
        case auroraShape = 0x6175_726f_7368_6170
        case bandVariation = 0x6261_6e64_7661_7269
        case ringWobble = 0x7269_6e67_776f_6262
        case stripeWidth = 0x7374_7269_7065_7769
        case tilePattern = 0x7469_6c65_7061_7474
        case tileJitter = 0x7469_6c65_6a69_7474
        case tileDither = 0x7469_6c65_6469_7468
        case shuffle = 0x7368_7566_666c_6531
        case shuffleTones = 0x7368_7566_746f_6e65
        case inherit = 0x696e_6865_7269_7431
    }

    static func rng(_ seed: UInt64, _ salt: Salt, _ index: Int) -> SplitMix64 {
        SplitMix64(seed: (seed ^ salt.rawValue) &+ 0x9e37_79b9_7f4a_7c15 &* UInt64(index + 1))
    }

    /// 0..<1.
    static func unit(_ r: inout SplitMix64) -> Double {
        Double(r.next() >> 11) / Double(1 << 53)
    }

    /// An index drawn by weight (all weights zero: uniform).
    static func weighted(_ weights: [Double], _ r: inout SplitMix64) -> Int {
        let total = weights.reduce(0, +)
        guard total > 0 else { return Int(unit(&r) * Double(weights.count)) }
        var x = unit(&r) * total
        for (i, w) in weights.enumerated() {
            if x < w { return i }
            x -= w
        }
        return weights.count - 1
    }

    /// A unit direction.
    static func direction(_ r: inout SplitMix64) -> (Double, Double) {
        let a = unit(&r) * 2 * .pi
        return (cos(a), sin(a))
    }
}

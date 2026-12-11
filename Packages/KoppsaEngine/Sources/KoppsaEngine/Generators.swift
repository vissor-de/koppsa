import Foundation
import KoppsaColor

/// Shared helpers for the seed and harmony generators (doc 02, 8.1 and 8.2).
enum Generators {
    /// Five lightness levels, evenly spaced from 0.25 to 0.92.
    static let spacedL = [0.25, 0.4175, 0.585, 0.7525, 0.92]

    static let distinctStep = 0.06
    static let distinctTries = 5
    static let lRange = 0.02...0.98

    /// Gamut-safe colour: chroma capped at 0.95 · MaxChroma.exact, then mapped to sRGB.
    static func capped(L: Double, C: Double, h: Double) -> OKLCH {
        let hue = Hue.normalised(h)
        let cap = 0.95 * MaxChroma.exact(L: L, h: hue, gamut: .sRGB)
        return OKLCH(L: L, C: max(0, min(C, cap)), h: hue).mapped(to: .sRGB)
    }

    /// Light ground, dark anchor and neutral at the reference hue. A hueless reference (C < 0.0001) gives C 0.
    static func lightGround(h: Double, hueless: Bool = false) -> OKLCH { capped(L: 0.96, C: hueless ? 0 : 0.008, h: h) }
    static func darkAnchor(h: Double, hueless: Bool = false) -> OKLCH { capped(L: 0.22, C: hueless ? 0 : 0.02, h: h) }
    static func neutral(h: Double, hueless: Bool = false) -> OKLCH { capped(L: 0.55, C: hueless ? 0 : 0.015, h: h) }

    /// Separates tones closer than `Threshold.distinct`. Fixed tones never move. A non-fixed tone moves its L away
    /// from the tone it is too close to, in steps of 0.06 (at most 5 tries, L kept in 0.02...0.98); if it is still
    /// too close, it is dropped. Tones are checked in order against those already kept; order is preserved.
    static func makeDistinct(_ colours: [OKLCH], fixed: Set<Int>) -> (colours: [OKLCH], kept: [Int]) {
        var placed = [Int: OKLCH]()
        for i in fixed where colours.indices.contains(i) { placed[i] = colours[i] }

        func tooClose(_ c: OKLCH) -> OKLCH? {
            let lab = c.lab
            return placed.values
                .map { ($0, lab.distance(to: $0.lab)) }
                .filter { $0.1 < Threshold.distinct }
                .min { $0.1 < $1.1 }?.0
        }

        for i in colours.indices where !fixed.contains(i) {
            var c = colours[i]
            var tries = 0
            while let other = tooClose(c), tries < distinctTries {
                let direction: Double
                if c.L != other.L {
                    direction = c.L > other.L ? 1 : -1
                } else {
                    direction = other.L < 0.5 ? 1 : -1  // toward the side with more room
                }
                let L = min(lRange.upperBound, max(lRange.lowerBound, c.L + direction * distinctStep))
                c = capped(L: L, C: c.C, h: c.h)
                tries += 1
            }
            if tooClose(c) == nil { placed[i] = c }
        }
        let kept = placed.keys.sorted()
        // Safe: kept is a subset of placed's keys.
        return (kept.map { placed[$0]! }, kept)
    }

    /// Every tone gets an equal weight. Tone IDs come from the operation seed and the slot index, as extraction
    /// does (`Extraction.toneID`), so the same call always gives the same IDs.
    static func tones(_ colours: [OKLCH], origin: Origin, locked: Set<Int> = [], seed: UInt64) -> [Tone] {
        let w = 1 / Double(colours.count)
        return colours.enumerated().map { i, c in
            Tone(id: Extraction.toneID(seed: seed, clusterIndex: i), color: c, weight: w, locked: locked.contains(i),
                 origin: origin)
        }
    }

    /// The palette ID, from the same seed with a slot index no tone uses.
    static func paletteID(seed: UInt64) -> UUID { Extraction.toneID(seed: seed, clusterIndex: paletteSlot) }
    static let paletteSlot = 1 << 20

    /// The operation seed of a generator call: FNV-1a over its inputs (doubles by their bit patterns, plus small
    /// integers such as the kind), so equal inputs give equal seeds.
    static func seed(_ doubles: [Double], _ ints: [Int]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ word: UInt64) {
            for i in 0..<8 {
                hash ^= (word >> (8 * UInt64(i))) & 0xff
                hash = hash &* 0x0000_0100_0000_01b3
            }
        }
        for d in doubles { mix(d.bitPattern) }
        for n in ints { mix(UInt64(bitPattern: Int64(n))) }
        return hash
    }
}

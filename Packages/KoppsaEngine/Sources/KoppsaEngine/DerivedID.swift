import Foundation

/// Deterministic tone IDs for operations that create tones, so that replay reproduces them exactly.
enum DerivedID {
    /// FNV-1a over the IDs' bytes and the salt words, then two SplitMix64 outputs as the UUID's 16 bytes.
    static func make(_ ids: [UUID], salt: [UInt64]) -> UUID {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ byte: UInt8) {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        for id in ids {
            withUnsafeBytes(of: id.uuid) { for b in $0 { mix(b) } }
        }
        for word in salt {
            for i in 0..<8 { mix(UInt8(truncatingIfNeeded: word >> (8 * UInt64(i)))) }
        }
        var rng = SplitMix64(seed: hash)
        let a = rng.next(), b = rng.next()
        func byte(_ v: UInt64, _ i: Int) -> UInt8 { UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
        return UUID(uuid: (
            byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5), byte(a, 6), byte(a, 7),
            byte(b, 0), byte(b, 1), byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)
        ))
    }
}

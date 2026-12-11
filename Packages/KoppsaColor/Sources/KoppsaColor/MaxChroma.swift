import Foundation

/// Largest in-gamut chroma at a given lightness and hue (doc 02, 5.3).
public enum MaxChroma: Sendable, Hashable {
    /// Source of truth for maximum chroma. Engine code must use this.
    ///
    /// Binary search on C from 0 to 0.5, tolerance 0.0001, with the strict gamut test (no channel tolerance).
    public static func exact(L: Double, h: Double, gamut: Gamut) -> Double {
        var lo = 0.0, hi = 0.5
        while hi - lo > 0.0001 {
            let mid = (lo + hi) / 2
            if OKLCH(L: L, C: mid, h: h).isStrictlyInGamut(gamut) {
                lo = mid
            } else {
                hi = mid
            }
        }
        return lo
    }
}

/// Approximation for drawing slider gamut edges in the UI only. Never use it for colour decisions.
///
/// Max chroma on a 101 x 360 grid (L 0.00...1.00 step 0.01, h 0...359 step 1), with bilinear lookup.
public struct MaxChromaTable: Sendable, Hashable {
    public let gamut: Gamut
    /// Row by row: L outer (101 rows), h inner (360 columns).
    let values: [Double]

    static let lightnessSteps = 101
    static let hueSteps = 360
    static let magic: [UInt8] = Array("KMC1".utf8)
    static let headerSize = 5
    static var byteCount: Int { headerSize + lightnessSteps * hueSteps * 8 }

    init(gamut: Gamut, values: [Double]) {
        // Safe: the table is a constant generated file.
        precondition(values.count == Self.lightnessSteps * Self.hueSteps)
        self.gamut = gamut
        self.values = values
    }

    public static func build(_ gamut: Gamut) -> MaxChromaTable {
        var values = [Double]()
        values.reserveCapacity(lightnessSteps * hueSteps)
        for i in 0..<lightnessSteps {
            let L = Double(i) / 100
            for j in 0..<hueSteps {
                values.append(MaxChroma.exact(L: L, h: Double(j), gamut: gamut))
            }
        }
        return MaxChromaTable(gamut: gamut, values: values)
    }

    /// Bilinear interpolation. Hue wraps from 359 to 0; L is clamped to 0...1.
    public func value(L: Double, h: Double) -> Double {
        let l = min(max(L.finiteOrZero, 0), 1) * 100
        let i0 = min(Int(l.rounded(.down)), Self.lightnessSteps - 1)
        let i1 = min(i0 + 1, Self.lightnessSteps - 1)
        let tL = l - Double(i0)

        var hue = h.finiteOrZero.truncatingRemainder(dividingBy: 360)
        if hue < 0 { hue += 360 }
        if hue >= 360 { hue -= 360 }
        let j0 = min(Int(hue.rounded(.down)), Self.hueSteps - 1)
        let j1 = (j0 + 1) % Self.hueSteps
        let tH = hue - Double(j0)

        func v(_ i: Int, _ j: Int) -> Double { values[i * Self.hueSteps + j] }
        let low = v(i0, j0) * (1 - tH) + v(i0, j1) * tH
        let high = v(i1, j0) * (1 - tH) + v(i1, j1) * tH
        return low * (1 - tL) + high * tL
    }

    /// Reads "KMC1", a gamut byte (0 sRGB, 1 Display P3) and 101 x 360 little-endian Float64 values.
    public init?(data: Data) {
        guard data.count == Self.byteCount else { return nil }
        let bytes = [UInt8](data)
        guard Array(bytes[0..<4]) == Self.magic else { return nil }
        let gamut: Gamut
        switch bytes[4] {
        case 0: gamut = .sRGB
        case 1: gamut = .displayP3
        default: return nil
        }
        var values = [Double]()
        values.reserveCapacity(Self.lightnessSteps * Self.hueSteps)
        var offset = Self.headerSize
        while offset < bytes.count {
            var bits: UInt64 = 0
            for k in 0..<8 { bits |= UInt64(bytes[offset + k]) << (8 * UInt64(k)) }
            values.append(Double(bitPattern: bits))
            offset += 8
        }
        self.init(gamut: gamut, values: values)
    }

    /// The table in the format `init?(data:)` reads.
    public var data: Data {
        var bytes = Self.magic
        bytes.append(gamut == .sRGB ? 0 : 1)
        bytes.reserveCapacity(Self.byteCount)
        for value in values {
            let bits = value.bitPattern
            for k in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: bits >> (8 * UInt64(k)))) }
        }
        return Data(bytes)
    }
}

/// The two tables, built lazily on first use and kept in memory.
public enum MaxChromaTables: Sendable, Hashable {
    public static let sRGB = MaxChromaTable.build(.sRGB)
    public static let displayP3 = MaxChromaTable.build(.displayP3)
}

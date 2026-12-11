import Foundation

/// The Composition steppers of Bands and Rings (screens 78, 79): elements added or dropped at the front or the
/// outside, with the tones continuing in the default's order (lightest first) and repeating when the count passes
/// the tones.
extension ToneTable {
    /// The usable tones, lightest first (ties in palette order): the order the Bands and Rings defaults use.
    var lightestFirst: [Entry] {
        usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L > $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
    }
}

extension BandsParams {
    /// Bands added or dropped at the front (the end of the array). Every band keeps its tone and wave; the offsets
    /// are spread again as the default spreads them (band 0 at 0, the rest evenly from 0.26 to 0.82).
    public func withBandCount(_ count: Int, tones table: ToneTable) -> BandsParams {
        let n = min(max(count, Self.countRange.lowerBound), Self.countRange.upperBound)
        var p = self
        if p.bands.count > n { p.bands.removeLast(p.bands.count - n) }
        let tones = table.lightestFirst
        while p.bands.count < n, !tones.isEmpty {
            let k = p.bands.count
            let t = tones[k % tones.count]
            p.bands.append(Band(tone: ToneRef(tone: t.id, lightness: t.lab.L), offset: 0, phase: Double(k) * 50))
        }
        let m = p.bands.count
        for k in p.bands.indices {
            p.bands[k].offset = k == 0 ? 0 : m == 2 ? 0.54 : 0.26 + (0.82 - 0.26) * Double(k - 1) / Double(m - 2)
        }
        return p.validated()
    }
}

extension RingsParams {
    /// Rings added or dropped on the outside. A new ring takes the next tone and the last ring's width and edge; with
    /// a width curve other than custom the widths follow the curve again.
    public func withRingCount(_ count: Int, tones table: ToneTable) -> RingsParams {
        let n = min(max(count, Self.countRange.lowerBound), Self.countRange.upperBound)
        var p = self
        if p.rings.count > n { p.rings.removeLast(p.rings.count - n) }
        let tones = table.lightestFirst
        while p.rings.count < n, !tones.isEmpty {
            let t = tones[p.rings.count % tones.count]
            let last = p.rings.last
            p.rings.append(Ring(tone: ToneRef(tone: t.id, lightness: t.lab.L), width: last?.width ?? 0.1,
                                edge: last?.edge ?? 0.5))
        }
        return p.validated()
    }
}

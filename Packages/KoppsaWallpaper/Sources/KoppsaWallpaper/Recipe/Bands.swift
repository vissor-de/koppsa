import Foundation
import KoppsaColor
import KoppsaEngine

/// One band (doc 10, 4.6 and 7.3): it covers everything below its wavy top edge.
public struct Band: Sendable, Hashable, Codable {
    public var tone: ToneRef
    /// 0...1: where its top edge sits along the stacking axis, 0 at the top of the frame.
    public var offset: Double
    /// 0...0.3 of the frame.
    public var waveHeight: Double
    /// 0.05...1 of the frame.
    public var waveLength: Double
    /// Degrees.
    public var phase: Double
    /// 0...1: how soft the edge is.
    public var edge: Double
    /// 4...8 offsets (-0.2...0.2) at evenly spaced points along the edge, joined with Catmull-Rom.
    public var nodes: [Double]

    public static let waveHeightRange = 0.0...0.3
    public static let waveLengthRange = 0.05...1.0
    public static let nodeRange = -0.2...0.2
    public static let nodeCountRange = 4...8

    public init(tone: ToneRef, offset: Double, waveHeight: Double = 0.05, waveLength: Double = 0.5, phase: Double = 0,
                edge: Double = 0.3, nodes: [Double] = [0, 0, 0, 0, 0, 0]) {
        self.tone = tone
        self.offset = offset
        self.waveHeight = waveHeight
        self.waveLength = waveLength
        self.phase = phase
        self.edge = edge
        self.nodes = nodes
    }

    func validated() -> Band {
        var b = self
        b.tone = tone.validated()
        b.offset = WallpaperRange.clamp(offset, WallpaperRange.unit, or: 0)
        b.waveHeight = WallpaperRange.clamp(waveHeight, Self.waveHeightRange, or: 0.05)
        b.waveLength = WallpaperRange.clamp(waveLength, Self.waveLengthRange, or: 0.5)
        b.phase = WallpaperRange.angle(phase)
        b.edge = WallpaperRange.clamp(edge, WallpaperRange.unit, or: 0.3)
        var n = Array(nodes.prefix(Self.nodeCountRange.upperBound)).map { WallpaperRange.clamp($0, Self.nodeRange, or: 0) }
        while n.count < Self.nodeCountRange.lowerBound { n.append(0) }
        b.nodes = n
        return b
    }
}

/// Bands (doc 10, 4.6 and 7.3): back to front in array order; band 0 fills the whole frame.
public struct BandsParams: Sendable, Hashable, Codable {
    public var bands: [Band]
    /// Degrees: 0 stacks the bands from the bottom up with horizontal waves; the stack turns clockwise.
    public var direction: Double
    /// 0...2, times every wave height.
    public var heightScale: Double
    /// 0.2...3, times every wave length.
    public var lengthScale: Double
    /// 0...1: seeded differences between the bands' height, length and phase.
    public var variation: Double
    /// 0...1, times every band's edge.
    public var edge: Double
    /// 0...1: bands further back are lighter.
    public var depth: Double

    public static let countRange = 1...16
    public static let heightScaleRange = 0.0...2.0
    public static let lengthScaleRange = 0.2...3.0

    public init(bands: [Band], direction: Double = 0, heightScale: Double = 1, lengthScale: Double = 1,
                variation: Double = 0.4, edge: Double = 1, depth: Double = 0.3) {
        self.bands = bands
        self.direction = direction
        self.heightScale = heightScale
        self.lengthScale = lengthScale
        self.variation = variation
        self.edge = edge
        self.depth = depth
    }

    public func validated() -> BandsParams {
        var p = self
        p.bands = Array(bands.prefix(Self.countRange.upperBound)).map { $0.validated() }
        p.direction = WallpaperRange.angle(direction)
        p.heightScale = WallpaperRange.clamp(heightScale, Self.heightScaleRange, or: 1)
        p.lengthScale = WallpaperRange.clamp(lengthScale, Self.lengthScaleRange, or: 1)
        p.variation = WallpaperRange.clamp(variation, WallpaperRange.unit, or: 0.4)
        p.edge = WallpaperRange.clamp(edge, WallpaperRange.unit, or: 1)
        p.depth = WallpaperRange.clamp(depth, WallpaperRange.unit, or: 0.3)
        return p
    }

    /// The default (doc 10, 4.6): one band per usable tone, lightest at the back (top). Band 0 at offset 0, the
    /// rest evenly from 0.26 to 0.82 (one band alone at 0.54); phases 0, 50, 100 and on.
    public static func makeDefault(tones table: ToneTable) -> BandsParams {
        let tones = table.usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L > $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
        let n = tones.count
        let bands = tones.enumerated().map { k, t -> Band in
            let offset = k == 0 ? 0 : n == 2 ? 0.54 : 0.26 + (0.82 - 0.26) * Double(k - 1) / Double(n - 2)
            return Band(tone: ToneRef(tone: t.id, lightness: t.lab.L), offset: offset, phase: Double(k) * 50)
        }
        return BandsParams(bands: Array(bands.prefix(Self.countRange.upperBound)))
    }

    /// Per band: wave height, length and phase as drawn, with the seeded variation (height x 1 +- 0.5 variation,
    /// length x 1 +- 0.4 variation, phase +- 90 degrees x variation).
    func drawn(seed: UInt64) -> [(height: Double, length: Double, phase: Double)] {
        bands.enumerated().map { i, b in
            var r = Draw.rng(seed, .bandVariation, i)
            let h = 1 + variation * 0.5 * (2 * Draw.unit(&r) - 1)
            let l = 1 + variation * 0.4 * (2 * Draw.unit(&r) - 1)
            let ph = variation * 90 * (2 * Draw.unit(&r) - 1)
            return (b.waveHeight * heightScale * h, b.waveLength * lengthScale * l, b.phase + ph)
        }
    }

    // MARK: Geometry for the editor's handles (K4), as the kernel draws it (doc 10, 7.3)

    /// A working-space point in the band frame: the working square turned by the direction around its centre
    /// (x along the edge, y down the stack, 0...1 over the square).
    public func bandPoint(_ w: WorkingPoint) -> WorkingPoint {
        let a = direction * .pi / 180, dx = w.x - 0.5, dy = w.y - 0.5
        return WorkingPoint(x: cos(a) * dx + sin(a) * dy + 0.5, y: -sin(a) * dx + cos(a) * dy + 0.5)
    }

    /// A band-frame point back in working space.
    public func workingPoint(_ b: WorkingPoint) -> WorkingPoint {
        let a = direction * .pi / 180, dx = b.x - 0.5, dy = b.y - 0.5
        return WorkingPoint(x: cos(a) * dx - sin(a) * dy + 0.5, y: sin(a) * dx + cos(a) * dy + 0.5)
    }

    /// A band-frame vector in working space (and back with `bandVector`).
    public func workingVector(_ dx: Double, _ dy: Double) -> (x: Double, y: Double) {
        let a = direction * .pi / 180
        return (cos(a) * dx - sin(a) * dy, sin(a) * dx + cos(a) * dy)
    }

    public func bandVector(_ dx: Double, _ dy: Double) -> (x: Double, y: Double) {
        let a = direction * .pi / 180
        return (cos(a) * dx + sin(a) * dy, -sin(a) * dx + cos(a) * dy)
    }

    /// Where band `i`'s top edge is at `x` along the band frame: offset, wave (with the seeded variation) and nodes.
    public func edge(_ i: Int, at x: Double, seed: UInt64) -> Double {
        guard bands.indices.contains(i) else { return 0 }
        let b = bands[i], w = drawn(seed: seed)[i]
        return b.offset + w.height * sin(2 * .pi / w.length * x + w.phase * .pi / 180) + Self.nodes(b.nodes, at: x)
    }

    /// Where node `k` of a band sits along the edge: evenly from 0 to 1.
    public static func nodeX(_ k: Int, count: Int) -> Double { count > 1 ? Double(k) / Double(count - 1) : 0 }

    /// The nodes joined with Catmull-Rom over 0...1 (held flat past the ends), as the kernel joins them.
    static func nodes(_ n: [Double], at x: Double) -> Double {
        let c = n.count
        guard c >= 2 else { return 0 }
        let s = min(max(x, 0), 1) * Double(c - 1)
        let i = min(Int(s.rounded(.down)), c - 2)
        let t = s - Double(i)
        let p0 = n[max(i - 1, 0)], p1 = n[i], p2 = n[i + 1], p3 = n[min(i + 2, c - 1)]
        return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                      + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)
    }

    /// The band whose colour shows at a working-space point: the frontmost that covers it (a band covers everything
    /// below its edge; band 0 covers the frame).
    public func band(at w: WorkingPoint, seed: UInt64) -> Int? {
        guard !bands.isEmpty else { return nil }
        let b = bandPoint(w)
        for i in bands.indices.reversed() where i > 0 && b.y >= edge(i, at: b.x, seed: seed) { return i }
        return 0
    }
}

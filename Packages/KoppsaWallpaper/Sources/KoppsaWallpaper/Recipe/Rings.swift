import Foundation
import KoppsaColor
import KoppsaEngine

/// One ring (doc 10, 4.7 and 7.3).
public struct Ring: Sendable, Hashable, Codable {
    /// A ring's own nudge of the centre, each axis -0.2...0.2.
    public struct Offset: Sendable, Hashable, Codable {
        public var dx: Double
        public var dy: Double

        public init(dx: Double = 0, dy: Double = 0) {
            self.dx = dx
            self.dy = dy
        }
    }

    public var tone: ToneRef
    /// Fraction of the long side, above 0.
    public var width: Double
    /// 0...1: how soft its outer edge is.
    public var edge: Double
    public var offset: Offset

    public static let widthRange = 0.001...2.0
    public static let offsetRange = -0.2...0.2

    public init(tone: ToneRef, width: Double, edge: Double = 0.5, offset: Offset = Offset()) {
        self.tone = tone
        self.width = width
        self.edge = edge
        self.offset = offset
    }

    func validated() -> Ring {
        var r = self
        r.tone = tone.validated()
        r.width = WallpaperRange.clamp(width, Self.widthRange, or: 0.1)
        r.edge = WallpaperRange.clamp(edge, WallpaperRange.unit, or: 0.5)
        r.offset = Offset(dx: WallpaperRange.clamp(offset.dx, Self.offsetRange, or: 0),
                          dy: WallpaperRange.clamp(offset.dy, Self.offsetRange, or: 0))
        return r
    }
}

/// Rings (doc 10, 4.7 and 7.3): concentric ellipses, inside out.
public struct RingsParams: Sendable, Hashable, Codable {
    public enum WidthCurve: String, Sendable, Hashable, Codable, CaseIterable {
        /// All rings as wide.
        case even
        /// Each ring 1.25 times the one inside it.
        case grow
        /// Each ring 0.8 times the one inside it.
        case shrink
        /// Widths as set by hand.
        case custom

        var factor: Double? {
            switch self {
            case .even: 1
            case .grow: 1.25
            case .shrink: 0.8
            case .custom: nil
            }
        }
    }

    public var center: WorkingPoint
    /// Inside out, 2...24.
    public var rings: [Ring]
    /// Even, grow and shrink set the widths (see `validated()`); custom keeps them.
    public var widthCurve: WidthCurve
    /// 0.3...3: width over height.
    public var ellipseRatio: Double
    /// Degrees, clockwise.
    public var rotation: Double
    /// 0...1: moves each ring's centre by up to 0.05 in a seeded direction at render time.
    public var wobble: Double
    /// 1...4: the whole sequence of tones and widths repeated outward.
    public var repeatCount: Int

    public static let countRange = 2...24
    public static let repeatRange = 1...4

    public init(center: WorkingPoint = WorkingPoint(x: 0.70, y: 0.60), rings: [Ring], widthCurve: WidthCurve = .grow,
                ellipseRatio: Double = 1, rotation: Double = 0, wobble: Double = 0, repeatCount: Int = 1) {
        self.center = center
        self.rings = rings
        self.widthCurve = widthCurve
        self.ellipseRatio = ellipseRatio
        self.rotation = rotation
        self.wobble = wobble
        self.repeatCount = repeatCount
    }

    /// Distance from the centre to the farthest corner of the centred 16:10 crop. Output-independent, so stored
    /// widths never depend on the size rendered.
    var farthestCorner: Double {
        let v = ReferenceView.self
        return [(0.0, v.top), (1.0, v.top), (0.0, v.bottom), (1.0, v.bottom)]
            .map { hypot($0.0 - center.x, $0.1 - center.y) }.max() ?? 1
    }

    /// Clamped. With a curve other than custom the widths follow it: ring k is factor^k of the first, scaled so that
    /// every drawn ring before the last (repeats included) fills 0.9 of the distance from the centre to the farthest
    /// corner of the centred 16:10 crop. The last ring still reaches every corner of any output.
    public func validated() -> RingsParams {
        var p = self
        p.center = center.validated()
        p.rings = Array(rings.prefix(Self.countRange.upperBound)).map { $0.validated() }
        // At least two rings: a lone ring is repeated.
        if p.rings.count == 1 { p.rings.append(p.rings[0]) }
        p.ellipseRatio = WallpaperRange.clamp(ellipseRatio, WallpaperRange.ellipseRatio, or: 1)
        p.rotation = WallpaperRange.angle(rotation)
        p.wobble = WallpaperRange.clamp(wobble, WallpaperRange.unit, or: 0)
        p.repeatCount = min(max(repeatCount, Self.repeatRange.lowerBound), Self.repeatRange.upperBound)
        if let factor = p.widthCurve.factor, !p.rings.isEmpty {
            let n = p.rings.count
            let base = (0..<n).map { pow(factor, Double($0)) }
            let drawn = n * p.repeatCount
            let inner = (0..<(drawn - 1)).reduce(0.0) { $0 + base[$1 % n] }
            let scale = inner > 0 ? 0.9 * p.farthestCorner / inner : 0.1
            for k in 0..<n { p.rings[k].width = WallpaperRange.clamp(base[k] * scale, Ring.widthRange, or: 0.1) }
        }
        return p
    }

    /// Sets one ring's width by hand: the curve becomes custom and every width stays as it is.
    public func settingWidth(_ width: Double, ofRing index: Int) -> RingsParams {
        var p = self
        guard p.rings.indices.contains(index) else { return p }
        p.widthCurve = .custom
        p.rings[index].width = width
        return p.validated()
    }

    /// A working point in a drawn ring's ellipse metric: 1 on an ellipse of radius 1 around `center` (the kernel's
    /// rho, in widths' units).
    public func rho(_ w: WorkingPoint, around center: WorkingPoint) -> Double {
        let r = rotation * .pi / 180, d = (x: w.x - center.x, y: w.y - center.y)
        let lx = cos(r) * d.x + sin(r) * d.y, ly = -sin(r) * d.x + cos(r) * d.y
        return hypot(lx / ellipseRatio, ly)
    }

    /// The ring whose colour shows at a working point: the innermost drawn ring that holds it (inner rings are
    /// drawn over outer ones), else the last.
    public func ring(at w: WorkingPoint, seed: UInt64) -> Int {
        let d = drawn(seed: seed)
        for x in d.dropLast() where rho(w, around: x.center) < x.outer { return x.ring }
        return d.last?.ring ?? 0
    }

    /// The default (doc 10, 4.7): one ring per usable tone, lightest inside, darkest outside, Grow.
    public static func makeDefault(tones table: ToneTable) -> RingsParams {
        let tones = table.usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L > $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
        var rings = tones.map { Ring(tone: ToneRef(tone: $0.id, lightness: $0.lab.L), width: 0.1) }
        // At least two rings: a one-tone palette repeats its tone.
        if rings.count == 1 { rings.append(rings[0]) }
        return RingsParams(rings: rings).validated()
    }

    /// The rings as drawn, inside out (repeats expanded): centre with offset and seeded wobble, inner and outer
    /// radius (the last one reaches past every corner), and the ring's own index.
    public func drawn(seed: UInt64) -> [(center: WorkingPoint, inner: Double, outer: Double, ring: Int)] {
        let n = rings.count, total = n * repeatCount
        var out: [(center: WorkingPoint, inner: Double, outer: Double, ring: Int)] = []
        var r0 = 0.0
        for j in 0..<total {
            let ring = rings[j % n]
            var rng = Draw.rng(seed, .ringWobble, j)
            let (dx, dy) = Draw.direction(&rng)
            let c = WorkingPoint(x: center.x + ring.offset.dx + wobble * 0.05 * dx,
                                 y: center.y + ring.offset.dy + wobble * 0.05 * dy)
            let r1 = j == total - 1 ? 1e6 : r0 + ring.width
            out.append((c, r0, r1, j % n))
            r0 = r1
        }
        return out
    }
}

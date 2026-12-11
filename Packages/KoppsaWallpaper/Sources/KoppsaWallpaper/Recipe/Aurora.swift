import Foundation
import KoppsaColor
import KoppsaEngine

/// One soft light of an aurora (doc 10, 4.5 and 7.3).
public struct AuroraShape: Sendable, Hashable, Codable {
    public enum Blend: String, Sendable, Hashable, Codable, CaseIterable {
        case normal, screen, softLight, multiply

        var code: Float {
            switch self {
            case .normal: 0
            case .screen: 1
            case .softLight: 2
            case .multiply: 3
            }
        }
    }

    /// Working space; may sit up to 0.3 outside the square.
    public var center: WorkingPoint
    /// 0.05...1.2: the radius along the major axis, as a fraction of the long side.
    public var size: Double
    /// 1...4: major over minor axis.
    public var stretch: Double
    /// Degrees, clockwise (the major axis runs across at 0).
    public var rotation: Double
    /// 0...1: how much of the radius fades out.
    public var softness: Double
    public var opacity: Double
    public var tone: ToneRef
    public var blend: Blend

    public static let centerRange = -0.3...1.3
    public static let sizeRange = 0.05...1.2
    public static let stretchRange = 1.0...4.0

    public init(center: WorkingPoint, size: Double, stretch: Double = 2, rotation: Double = 0, softness: Double = 0.8,
                opacity: Double = 1, tone: ToneRef, blend: Blend = .screen) {
        self.center = center
        self.size = size
        self.stretch = stretch
        self.rotation = rotation
        self.softness = softness
        self.opacity = opacity
        self.tone = tone
        self.blend = blend
    }

    func validated() -> AuroraShape {
        var s = self
        s.center = WorkingPoint(x: WallpaperRange.clamp(center.x, Self.centerRange, or: 0.5),
                                y: WallpaperRange.clamp(center.y, Self.centerRange, or: 0.5))
        s.size = WallpaperRange.clamp(size, Self.sizeRange, or: 0.5)
        s.stretch = WallpaperRange.clamp(stretch, Self.stretchRange, or: 2)
        s.rotation = WallpaperRange.angle(rotation)
        s.softness = WallpaperRange.clamp(softness, WallpaperRange.unit, or: 0.8)
        s.opacity = WallpaperRange.clamp(opacity, WallpaperRange.unit, or: 1)
        s.tone = tone.validated()
        return s
    }
}

/// Aurora (doc 10, 4.5 and 7.3): soft lights over a ground, drawn back to front in array order.
public struct AuroraParams: Sendable, Hashable, Codable {
    public var ground: ToneRef
    /// Back to front, 3...12.
    public var shapes: [AuroraShape]
    /// 0...1: moves every centre by up to 0.25 at render time, in a direction from the seed (stored centres never
    /// change).
    public var drift: Double
    /// 0...1, overall.
    public var softness: Double
    /// 0...1: lightens where lights overlap.
    public var glow: Double

    public static let countRange = 3...12

    public init(ground: ToneRef, shapes: [AuroraShape], drift: Double = 0, softness: Double = 0.8, glow: Double = 0.2) {
        self.ground = ground
        self.shapes = shapes
        self.drift = drift
        self.softness = softness
        self.glow = glow
    }

    /// Clamped; at most 12 shapes (the front ones beyond are dropped). Fewer than 3 is kept as is: only
    /// `withShapeCount` adds shapes, as it needs the palette.
    public func validated() -> AuroraParams {
        var p = self
        p.ground = ground.validated()
        p.shapes = Array(shapes.prefix(Self.countRange.upperBound)).map { $0.validated() }
        p.drift = WallpaperRange.clamp(drift, WallpaperRange.unit, or: 0)
        p.softness = WallpaperRange.clamp(softness, WallpaperRange.unit, or: 0.8)
        p.glow = WallpaperRange.clamp(glow, WallpaperRange.unit, or: 0.2)
        return p
    }

    /// The default (doc 10, 4.5): five screen-blended lights over the darkest tone, tones drawn by weight from the
    /// other tones, centres at least 0.25 apart.
    public static func makeDefault(tones table: ToneTable, seed: UInt64) -> AuroraParams {
        let usable = table.usable
        // Safe: a tone table always has a usable tone.
        let darkest = usable.min { $0.lab.L < $1.lab.L }!
        var p = AuroraParams(ground: ToneRef(tone: darkest.id, lightness: darkest.lab.L), shapes: [])
        p = p.withShapeCount(5, tones: table, seed: seed)
        return p
    }

    /// Adds shapes at the end (the front: seeded tones by weight from the tones other than the ground, seeded centres
    /// kept 0.25 from the others where possible, sizes 0.45...0.70), or drops shapes from the end (the front, the last
    /// drawn). Clamped to 3...12.
    public func withShapeCount(_ count: Int, tones table: ToneTable, seed: UInt64) -> AuroraParams {
        let n = min(max(count, Self.countRange.lowerBound), Self.countRange.upperBound)
        var p = self
        if p.shapes.count > n { p.shapes.removeLast(p.shapes.count - n) }
        let others = table.usable.filter { $0.id != ground.tone }
        let pool = others.isEmpty ? table.usable : others
        while p.shapes.count < n {
            let i = p.shapes.count
            var r = Draw.rng(seed, .auroraShape, i)
            let pick = pool[Draw.weighted(pool.map(\.weight), &r)]
            // Centres inside 0.1...0.9, at least 0.25 from the others; after 64 tries the farthest candidate.
            var best = WorkingPoint(x: 0.5, y: 0.5), bestGap = -1.0
            for _ in 0..<64 {
                let c = WorkingPoint(x: 0.1 + 0.8 * Draw.unit(&r), y: 0.1 + 0.8 * Draw.unit(&r))
                let gap = p.shapes.map { hypot($0.center.x - c.x, $0.center.y - c.y) }.min() ?? .infinity
                if gap > bestGap { best = c; bestGap = gap }
                if gap >= 0.25 { break }
            }
            p.shapes.append(AuroraShape(center: best, size: 0.45 + 0.25 * Draw.unit(&r),
                                        stretch: 1.6 + 1.0 * Draw.unit(&r), rotation: 360 * Draw.unit(&r),
                                        softness: 0.8, opacity: 0.9,
                                        tone: ToneRef(tone: pick.id, lightness: pick.lab.L), blend: .screen))
        }
        return p.validated()
    }

    /// `count` shapes placed as `withShapeCount` places them from none, for `seed` (Shuffle uses their layout).
    func scattered(count: Int, seed: UInt64) -> [AuroraShape] {
        let table = ToneTable(source: [(ground.tone, nil, OKLCH(L: ground.lightness, C: 0, h: 0))],
                              settings: ToneSettings())
        return AuroraParams(ground: ground, shapes: []).withShapeCount(count, tones: table, seed: seed).shapes
    }

    /// Centres as drawn: each moved by drift x 0.25 in a direction from the seed and its index.
    public func driftedCenters(seed: UInt64) -> [WorkingPoint] {
        shapes.enumerated().map { i, s in
            guard drift > 0 else { return s.center }
            var r = Draw.rng(seed, .auroraDrift, i)
            let (dx, dy) = Draw.direction(&r)
            return WorkingPoint(x: s.center.x + drift * 0.25 * dx, y: s.center.y + drift * 0.25 * dy)
        }
    }
}

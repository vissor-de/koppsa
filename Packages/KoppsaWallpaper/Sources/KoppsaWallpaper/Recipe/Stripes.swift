import Foundation
import KoppsaColor
import KoppsaEngine

/// One stripe (doc 10, 4.8 and 7.4).
public struct Stripe: Sendable, Hashable, Codable {
    public var tone: ToneRef
    /// A relative weight (above 0); the widths are normalised to fill the frame.
    public var width: Double
    /// pt at 1440 wide (0...40): how soft its boundary with the next stripe is.
    public var softness: Double

    public static let widthRange = 0.01...100.0
    public static let softnessRange = 0.0...40.0

    public init(tone: ToneRef, width: Double = 1, softness: Double = 1) {
        self.tone = tone
        self.width = width
        self.softness = softness
    }

    func validated() -> Stripe {
        var s = self
        s.tone = tone.validated()
        s.width = WallpaperRange.clamp(width, Self.widthRange, or: 1)
        s.softness = WallpaperRange.clamp(softness, Self.softnessRange, or: 1)
        return s
    }
}

/// Stripes (doc 10, 4.8 and 7.4): bands of tone across the frame at an angle, first to last along it.
public struct StripesParams: Sendable, Hashable, Codable {
    public enum WidthMode: String, Sendable, Hashable, Codable, CaseIterable {
        /// Every width 1.
        case even
        /// Widths 0.6...1.6 drawn by seed per stripe.
        case varied
        /// Widths as set by hand.
        case custom
    }

    /// Degrees, CSS: the stripes run across the line at this angle, from the first stripe to the last.
    public var angle: Double
    /// 2...40.
    public var stripes: [Stripe]
    public var widthMode: WidthMode
    /// 0...1: how far the stripes wave.
    public var bend: Double
    /// 0.05...1 of the frame: the wave's length along the stripes.
    public var bendLength: Double
    /// 0...1: softens every boundary up to 12 pt.
    public var edge: Double

    public static let countRange = 2...40
    public static let bendLengthRange = 0.05...1.0

    public init(angle: Double = 110, stripes: [Stripe], widthMode: WidthMode = .varied, bend: Double = 0,
                bendLength: Double = 0.3, edge: Double = 0) {
        self.angle = angle
        self.stripes = stripes
        self.widthMode = widthMode
        self.bend = bend
        self.bendLength = bendLength
        self.edge = edge
    }

    /// Clamped; at most 40 stripes. Even sets every width to 1; varied and custom keep the widths (varied draws them
    /// only when stripes are made or the mode is chosen, as it needs the seed).
    public func validated() -> StripesParams {
        var p = self
        p.angle = WallpaperRange.angle(angle)
        p.stripes = Array(stripes.prefix(Self.countRange.upperBound)).map { $0.validated() }
        if p.widthMode == .even { for i in p.stripes.indices { p.stripes[i].width = 1 } }
        p.bend = WallpaperRange.clamp(bend, WallpaperRange.unit, or: 0)
        p.bendLength = WallpaperRange.clamp(bendLength, Self.bendLengthRange, or: 0.3)
        p.edge = WallpaperRange.clamp(edge, WallpaperRange.unit, or: 0)
        return p
    }

    /// The varied width of stripe `index`: 0.6...1.6 from the seed.
    static func variedWidth(seed: UInt64, index: Int) -> Double {
        var r = Draw.rng(seed, .stripeWidth, index)
        return 0.6 + Draw.unit(&r)
    }

    /// A width mode: even sets every width to 1, varied draws them from the seed, custom keeps them.
    public func withWidthMode(_ mode: WidthMode, seed: UInt64) -> StripesParams {
        var p = self
        p.widthMode = mode
        if mode == .varied {
            for i in p.stripes.indices { p.stripes[i].width = Self.variedWidth(seed: seed, index: i) }
        }
        return p.validated()
    }

    /// Stripes added or dropped at the end; the tones repeat in tone order (the tones that are on). New stripes take
    /// the width the mode gives them (1 for even and custom) and the softness of the last stripe.
    public func withStripeCount(_ count: Int, tones table: ToneTable, seed: UInt64) -> StripesParams {
        let n = min(max(count, Self.countRange.lowerBound), Self.countRange.upperBound)
        var p = self
        if p.stripes.count > n { p.stripes.removeLast(p.stripes.count - n) }
        let usable = table.usable
        while p.stripes.count < n {
            let i = p.stripes.count
            let t = usable[i % usable.count]
            p.stripes.append(Stripe(tone: ToneRef(tone: t.id, lightness: t.lab.L),
                                    width: widthMode == .varied ? Self.variedWidth(seed: seed, index: i) : 1,
                                    softness: p.stripes.last?.softness ?? 1))
        }
        return p.validated()
    }

    /// Sets one stripe's width by hand: the mode becomes custom.
    public func settingWidth(_ width: Double, ofStripe index: Int) -> StripesParams {
        var p = self
        guard p.stripes.indices.contains(index) else { return p }
        p.widthMode = .custom
        p.stripes[index].width = width
        return p.validated()
    }

    /// The projected extent of the working square along the angle (|sin| + |cos|): what 0...1 across spans.
    public var extent: Double {
        let a = angle * .pi / 180
        return abs(sin(a)) + abs(cos(a))
    }

    /// The across direction (CSS angle) as a working vector.
    public var direction: (x: Double, y: Double) {
        let a = angle * .pi / 180
        return (sin(a), -cos(a))
    }

    /// Where a working point sits across the stripes, 0...1 over the extent, bend included (as the kernel).
    public func across(_ w: WorkingPoint) -> Double {
        let d = (x: w.x - 0.5, y: w.y - 0.5), dir = direction, along = (x: -dir.y, y: dir.x)
        var s = (d.x * dir.x + d.y * dir.y) / extent + 0.5
        s += bend * 0.06 * sin(2 * .pi / bendLength * (d.x * along.x + d.y * along.y))
        return s
    }

    /// The working point at `along` (from the centre, working units) on the line where `across(_:)` is `s`.
    public func point(across s: Double, along: Double) -> WorkingPoint {
        let dir = direction, al = (x: -dir.y, y: dir.x)
        let base = (s - 0.5 - bend * 0.06 * sin(2 * .pi / bendLength * along)) * extent
        return WorkingPoint(x: 0.5 + dir.x * base + al.x * along, y: 0.5 + dir.y * base + al.y * along)
    }

    /// The stripe whose colour shows at a working point (the hard boundaries).
    public func stripe(at w: WorkingPoint) -> Int {
        let s = across(w)
        return boundaries.firstIndex { s < $0 } ?? stripes.count - 1
    }

    /// Where each boundary sits, 0...1 across the frame: the widths normalised to sum 1.
    public var boundaries: [Double] {
        let total = stripes.reduce(0) { $0 + $1.width }
        var at = 0.0
        return stripes.dropLast().map { at += $0.width / total; return at }
    }

    /// The default (doc 10, 4.8): 110 degrees, two repeats of the tone order, varied, 1 pt softness, edge 0,
    /// bend 0, bend length 0.3.
    public static func makeDefault(tones table: ToneTable, seed: UInt64) -> StripesParams {
        let count = max(table.usable.count * 2, countRange.lowerBound)
        return StripesParams(stripes: []).withStripeCount(count, tones: table, seed: seed)
    }
}

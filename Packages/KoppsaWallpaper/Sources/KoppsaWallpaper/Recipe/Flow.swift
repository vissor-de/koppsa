import Foundation
import KoppsaColor
import KoppsaEngine

/// One push stroke on a Flow (doc 10, 4.11 and 7.5): it smears the flow along its path.
public struct FlowPush: Sendable, Hashable, Codable {
    /// Working space, 2...256 points in drawing order.
    public var points: [WorkingPoint]
    /// Working-space units (0.01...0.5): the Gaussian falloff across the stroke.
    public var radius: Double
    /// 0...1.
    public var strength: Double

    public static let pointRange = 2...256
    /// From 6 pt at 1440 wide (the push brush's smallest size, K4a) to half the working square.
    public static let radiusRange = (6.0 / 1440)...0.5
    /// Points may sit a little past the frame (a drag that leaves the preview).
    public static let coordinateRange = -0.5...1.5

    public init(points: [WorkingPoint], radius: Double = 0.08, strength: Double = 0.6) {
        self.points = points
        self.radius = radius
        self.strength = strength
    }

    /// Clamped; more than 256 points are thinned evenly to 256 (first and last kept). Nil with fewer than 2 points.
    func validated() -> FlowPush? {
        var p = self
        p.points = points.filter { $0.x.isFinite && $0.y.isFinite }.map {
            WorkingPoint(x: min(max($0.x, Self.coordinateRange.lowerBound), Self.coordinateRange.upperBound),
                         y: min(max($0.y, Self.coordinateRange.lowerBound), Self.coordinateRange.upperBound))
        }
        guard p.points.count >= Self.pointRange.lowerBound else { return nil }
        if p.points.count > Self.pointRange.upperBound {
            let n = p.points.count, m = Self.pointRange.upperBound
            p.points = (0..<m).map { p.points[Int((Double($0) * Double(n - 1) / Double(m - 1)).rounded())] }
        }
        p.radius = WallpaperRange.clamp(radius, Self.radiusRange, or: 0.08)
        p.strength = WallpaperRange.clamp(strength, WallpaperRange.unit, or: 0.6)
        return p
    }

    /// A brush stroke as the field sees it: simplified (Douglas-Peucker) to within a quarter of a field texel, the
    /// same rule the renderer applies, so storing it changes nothing drawn (K4a).
    public static func stroke(_ points: [WorkingPoint]) -> [WorkingPoint] {
        WallpaperRenderer.simplified(points, tolerance: 0.25 / Double(WallpaperRenderer.flowFieldSize))
    }

    /// Two pushes as one: the points of both in order, the larger radius, the mean strength.
    static func merged(_ a: FlowPush, _ b: FlowPush) -> FlowPush {
        FlowPush(points: a.points + b.points, radius: max(a.radius, b.radius), strength: (a.strength + b.strength) / 2)
    }
}

/// Flow (doc 10, 4.11 and 7.5): a marbled field from domain-warped fractal noise, coloured by the stops, smeared by
/// the pushes saved in the recipe.
public struct FlowParams: Sendable, Hashable, Codable {
    /// 0.1...1: 1 / scale noise cycles across the working square.
    public var scale: Double
    /// 0...1: the domain warp, up to 0.6 of the square.
    public var swirl: Double
    /// 1...6 octaves.
    public var detail: Int
    /// Degrees, CSS: the direction the flow is drawn out along.
    public var stretchAngle: Double
    /// 0...1: features up to 4 times longer along the stretch angle.
    public var stretchAmount: Double
    /// 0...1: 0 soft clouds, 1 thin sharp veins between the tones.
    public var contrast: Double
    public var stops: [GradientStop]
    /// Oldest first, at most 64.
    public var pushes: [FlowPush]

    public static let scaleRange = 0.1...1.0
    public static let detailRange = 1...6
    public static let maxPushes = 64

    public init(scale: Double = 0.5, swirl: Double = 0.6, detail: Int = 3, stretchAngle: Double = 0,
                stretchAmount: Double = 0, contrast: Double = 0.45, stops: [GradientStop], pushes: [FlowPush] = []) {
        self.scale = scale
        self.swirl = swirl
        self.detail = detail
        self.stretchAngle = stretchAngle
        self.stretchAmount = stretchAmount
        self.contrast = contrast
        self.stops = stops
        self.pushes = pushes
    }

    /// Clamped. Pushes with fewer than 2 points are dropped; past 64, the oldest two are merged until 64 remain.
    public func validated() -> FlowParams {
        var p = self
        p.scale = WallpaperRange.clamp(scale, Self.scaleRange, or: 0.5)
        p.swirl = WallpaperRange.clamp(swirl, WallpaperRange.unit, or: 0.6)
        p.detail = min(max(detail, Self.detailRange.lowerBound), Self.detailRange.upperBound)
        p.stretchAngle = WallpaperRange.angle(stretchAngle)
        p.stretchAmount = WallpaperRange.clamp(stretchAmount, WallpaperRange.unit, or: 0)
        p.contrast = WallpaperRange.clamp(contrast, WallpaperRange.unit, or: 0.45)
        p.stops = stops.validatedStops()
        var pushes = pushes.compactMap { $0.validated() }
        while pushes.count > Self.maxPushes {
            // Safe: validated pushes have 2 to 256 points, so the merge has at least 4 (thinned to 256 if over).
            let merged = FlowPush.merged(pushes[0], pushes[1]).validated()!
            pushes.replaceSubrange(0...1, with: [merged])
        }
        p.pushes = pushes
        return p
    }

    /// A push added on top of the others (the oldest two merge when it is the 65th).
    public func adding(_ push: FlowPush) -> FlowParams {
        var p = self
        p.pushes.append(push)
        return p.validated()
    }

    /// Every push removed ("Clear pushes").
    public func cleared() -> FlowParams {
        var p = self
        p.pushes = []
        return p
    }

    /// The default (doc 10, 4.11): scale 0.5, swirl 0.6, detail 3, no stretch, contrast 0.45, the tones from the
    /// lightest to the darkest evenly spaced, no pushes.
    public static func makeDefault(tones table: ToneTable) -> FlowParams {
        let byLightness = table.usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L > $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
        let n = byLightness.count
        let stops = byLightness.enumerated().map { i, t in
            GradientStop(position: n > 1 ? Double(i) / Double(n - 1) : 0, tone: ToneRef(tone: t.id, lightness: t.lab.L))
        }
        return FlowParams(stops: stops).validated()
    }
}

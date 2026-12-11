import Foundation
import KoppsaColor
import KoppsaEngine

/// Conic (doc 10, 4.3 and 7.2). The stops run clockwise from `startAngle` over `sweep`, `repeatCount` times. The
/// sequence is a ring: after the last stop comes a blend back to the first (over the segment between them, with the
/// last stop's easing), so a full sweep and the joins between repeats never show a seam. With a sweep under 360, the
/// last repeat ends on the last stop and the rest of the circle blends smoothly back to the first stop.
public struct ConicParams: Sendable, Hashable, Codable {
    public var center: WorkingPoint
    /// Degrees, CSS convention: 0 points up, clockwise.
    public var startAngle: Double
    /// 90...360 degrees.
    public var sweep: Double
    /// 0...1: within centreSoftness x 0.35 of the output's short side, the colour eases toward the mean of the stops.
    public var centreSoftness: Double
    /// 1...6.
    public var repeatCount: Int
    public var stops: [GradientStop]

    public static let sweepRange = 90.0...360.0
    public static let repeatRange = 1...6

    public init(center: WorkingPoint = WorkingPoint(x: 0.50, y: 0.55), startAngle: Double = 200, sweep: Double = 360,
                centreSoftness: Double = 0.4, repeatCount: Int = 1, stops: [GradientStop]) {
        self.center = center
        self.startAngle = startAngle
        self.sweep = sweep
        self.centreSoftness = centreSoftness
        self.repeatCount = repeatCount
        self.stops = stops
    }

    public func validated() -> ConicParams {
        var p = self
        p.center = center.validated()
        p.startAngle = WallpaperRange.angle(startAngle)
        p.sweep = WallpaperRange.clamp(sweep, Self.sweepRange, or: 360)
        p.centreSoftness = WallpaperRange.clamp(centreSoftness, WallpaperRange.unit, or: 0.4)
        p.repeatCount = min(max(repeatCount, Self.repeatRange.lowerBound), Self.repeatRange.upperBound)
        p.stops = stops.validatedStops()
        return p
    }

    /// Hue order (doc 10, 4.3): tones with chroma of at least 0.03 by OKLCH hue ascending, then the near-greys from
    /// light to dark; spaced evenly around the ring (position i / n, so the last stop blends back to the first).
    public static func hueOrderStops(_ tones: [Tone]) -> [GradientStop] {
        let coloured = tones.filter { $0.color.C >= 0.03 }.sorted { $0.color.h < $1.color.h }
        let greys = tones.filter { $0.color.C < 0.03 }.sorted { $0.color.L > $1.color.L }
        let ordered = coloured + greys
        return ordered.enumerated().map { i, t in
            GradientStop(position: Double(i) / Double(ordered.count), tone: ToneRef(t))
        }
    }
}

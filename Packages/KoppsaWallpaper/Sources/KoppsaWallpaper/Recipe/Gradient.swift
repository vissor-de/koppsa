import Foundation

/// How a segment blends to the next stop (doc 10, 3.3).
public enum Easing: String, Sendable, Hashable, Codable, CaseIterable {
    case smooth, linear, easeIn, easeOut
    /// No blend: a sharp edge at the segment's midpoint.
    case hard

    var code: Float {
        switch self {
        case .smooth: 0
        case .linear: 1
        case .easeIn: 2
        case .easeOut: 3
        case .hard: 4
        }
    }
}

/// What a colour sequence does past its ends.
public enum RepeatMode: String, Sendable, Hashable, Codable, CaseIterable {
    case none
    case `repeat`
    case mirror

    var code: UInt32 {
        switch self {
        case .none: 0
        case .repeat: 1
        case .mirror: 2
        }
    }
}

/// The reference view (doc 10, 7.1): the centred 16:10 crop of the working space, x 0...1, y 0.1875...0.8125.
/// Defaults are laid out for it; stored values never depend on the output.
public enum ReferenceView {
    public static let top = 0.1875
    public static let bottom = 0.8125
    public static let width = 1.0
    public static let height = bottom - top

    /// Linear's length (1 = corner to corner of the working square) whose ends fall on the corners of the reference
    /// view, for a line at `angle` degrees (CSS): the view's extent along the angle over the square's.
    public static func linearLength(angle: Double) -> Double {
        let a = angle * .pi / 180
        return (abs(sin(a)) * width + abs(cos(a)) * height) / (abs(sin(a)) + abs(cos(a)))
    }

    /// The view's diagonal, top left to bottom right, as a CSS angle (about 122°).
    public static let diagonalAngle = 90 + atan2(height, width) * 180 / .pi

    /// Linear's default share of the fitted length (K4b): 0.9, so both ends and the knobs past them sit inside a
    /// 16:10 preview.
    public static let linearDefaultShare = 0.9

    /// Linear's default (K4b): along the diagonal, 0.9 of its length (the fitted length at the diagonal is the
    /// diagonal itself).
    public static let linearDefaultLength = linearDefaultShare * linearLength(angle: diagonalAngle)
}

/// A point in the square working space, 0...1 on both axes, y from the top (doc 10, 5.1).
public struct WorkingPoint: Sendable, Hashable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    func validated() -> WorkingPoint {
        WorkingPoint(x: WallpaperRange.clamp(x, WallpaperRange.unit, or: 0.5),
                     y: WallpaperRange.clamp(y, WallpaperRange.unit, or: 0.5))
    }
}

public struct GradientStop: Sendable, Hashable, Codable {
    /// 0...1 along the sequence.
    public var position: Double
    public var tone: ToneRef
    /// Where the blend to the next stop is half way, as a share of the segment (0.1...0.9).
    public var midpoint: Double
    /// The easing of the segment after this stop.
    public var easing: Easing

    public init(position: Double, tone: ToneRef, midpoint: Double = 0.5, easing: Easing = .smooth) {
        self.position = position
        self.tone = tone
        self.midpoint = midpoint
        self.easing = easing
    }

    func validated() -> GradientStop {
        var s = self
        s.position = WallpaperRange.clamp(position, WallpaperRange.unit, or: 0)
        s.midpoint = WallpaperRange.clamp(midpoint, WallpaperRange.midpoint, or: 0.5)
        s.tone = tone.validated()
        return s
    }
}

extension [GradientStop] {
    /// Clamped, ordered by position (stable), at most 16.
    func validatedStops() -> [GradientStop] {
        let clamped = map { $0.validated() }.enumerated()
            .sorted { $0.element.position != $1.element.position ? $0.element.position < $1.element.position : $0.offset < $1.offset }
            .map(\.element)
        return Array(clamped.prefix(WallpaperRange.maxStops))
    }
}

/// Linear (doc 10, 4.1).
public struct LinearParams: Sendable, Hashable, Codable {
    /// Degrees; 0 runs to the top, 90 to the right, 135 to the bottom right (as in CSS).
    public var angle: Double
    /// How much of the frame the line spans: 1 runs corner to corner of the working square along the angle.
    public var length: Double
    public var repeatMode: RepeatMode
    public var stops: [GradientStop]

    public init(angle: Double = 135, length: Double = 1, repeatMode: RepeatMode = .none, stops: [GradientStop]) {
        self.angle = angle
        self.length = length
        self.repeatMode = repeatMode
        self.stops = stops
    }

    public func validated() -> LinearParams {
        var p = self
        p.angle = WallpaperRange.angle(angle)
        p.length = WallpaperRange.clamp(length, WallpaperRange.linearLength, or: 1)
        p.stops = stops.validatedStops()
        return p
    }
}

/// Radial (doc 10, 4.2).
public struct RadialParams: Sendable, Hashable, Codable {
    public var center: WorkingPoint
    /// Fraction of the long side (the working square's side).
    public var radius: Double
    /// Width over height of the ellipse before rotation (0.3...3); the radius is the height.
    public var ellipseRatio: Double
    /// Degrees, clockwise.
    public var rotation: Double
    /// How far the focal point sits from the centre, as a fraction of the radius (0...0.95).
    public var focalDistance: Double
    /// Degrees, clockwise from the ellipse's own x axis.
    public var focalAngle: Double
    public var repeatMode: RepeatMode
    public var stops: [GradientStop]

    public init(center: WorkingPoint = WorkingPoint(x: 0.30, y: 0.70), radius: Double = 0.9, ellipseRatio: Double = 1,
                rotation: Double = 0, focalDistance: Double = 0, focalAngle: Double = 0,
                repeatMode: RepeatMode = .none, stops: [GradientStop]) {
        self.center = center
        self.radius = radius
        self.ellipseRatio = ellipseRatio
        self.rotation = rotation
        self.focalDistance = focalDistance
        self.focalAngle = focalAngle
        self.repeatMode = repeatMode
        self.stops = stops
    }

    public func validated() -> RadialParams {
        var p = self
        p.center = center.validated()
        p.radius = WallpaperRange.clamp(radius, WallpaperRange.radius, or: 0.9)
        p.ellipseRatio = WallpaperRange.clamp(ellipseRatio, WallpaperRange.ellipseRatio, or: 1)
        p.rotation = WallpaperRange.angle(rotation)
        p.focalDistance = WallpaperRange.clamp(focalDistance, WallpaperRange.focalDistance, or: 0)
        p.focalAngle = WallpaperRange.angle(focalAngle)
        p.stops = stops.validatedStops()
        return p
    }
}

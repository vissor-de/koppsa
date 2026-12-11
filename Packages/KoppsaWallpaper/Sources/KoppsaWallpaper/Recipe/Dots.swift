import Foundation
import KoppsaColor
import KoppsaEngine

/// Dots (doc 10, 4.10 and 7.4): a lattice of dots whose size, tone or both follow a hidden gradient from `start` to
/// `end`.
public struct DotsParams: Sendable, Hashable, Codable {
    public enum Grid: String, Sendable, Hashable, Codable, CaseIterable {
        case square, hex
    }

    public enum Drive: String, Sendable, Hashable, Codable, CaseIterable {
        case size, tone, both

        var code: UInt32 {
            switch self {
            case .size: 0
            case .tone: 1
            case .both: 2
            }
        }
    }

    public enum Shape: String, Sendable, Hashable, Codable, CaseIterable {
        case circle, roundedSquare, line

        var code: Float {
            switch self {
            case .circle: 0
            case .roundedSquare: 1
            case .line: 2
            }
        }
    }

    public var grid: Grid
    /// pt at 1440 wide (6...80): distance between neighbouring dots.
    public var spacing: Double
    /// pt at 1440 wide (0.5...80): the dot's size at the gradient's start (when the size is driven) and end.
    public var sizeMin: Double
    public var sizeMax: Double
    public var drive: Drive
    public var shape: Shape
    public var ground: ToneRef
    public var start: WorkingPoint
    public var end: WorkingPoint
    public var stops: [GradientStop]

    public static let spacingRange = 6.0...80.0
    public static let sizeRange = 0.5...80.0

    public init(grid: Grid = .hex, spacing: Double = 24, sizeMin: Double = 2, sizeMax: Double = 18, drive: Drive = .both,
                shape: Shape = .circle, ground: ToneRef, start: WorkingPoint = WorkingPoint(x: 0.06, y: 0.78),
                end: WorkingPoint = WorkingPoint(x: 0.94, y: 0.22), stops: [GradientStop]) {
        self.grid = grid
        self.spacing = spacing
        self.sizeMin = sizeMin
        self.sizeMax = sizeMax
        self.drive = drive
        self.shape = shape
        self.ground = ground
        self.start = start
        self.end = end
        self.stops = stops
    }

    /// Clamped; sizeMin never above sizeMax (it follows sizeMax down).
    public func validated() -> DotsParams {
        var p = self
        p.spacing = WallpaperRange.clamp(spacing, Self.spacingRange, or: 24)
        p.sizeMax = WallpaperRange.clamp(sizeMax, Self.sizeRange, or: 18)
        p.sizeMin = min(WallpaperRange.clamp(sizeMin, Self.sizeRange, or: 2), p.sizeMax)
        p.ground = ground.validated()
        p.start = start.validated()
        p.end = end.validated()
        p.stops = stops.validatedStops()
        return p
    }

    /// The default (doc 10, 4.10): hex, spacing 24 pt, sizes 2 to 18 pt, both driven, circles, the darkest tone as
    /// ground, a diagonal from the bottom left to the top right of the reference view ((0.06, 0.78) to (0.94, 0.22)), stops from the second darkest tone to the lightest
    /// by lightness (the darkest alone when the palette has one tone).
    public static func makeDefault(tones table: ToneTable) -> DotsParams {
        let byLightness = table.usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L < $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
        // Safe: a tone table always has a usable tone.
        let darkest = byLightness[0]
        let lit = byLightness.count > 1 ? Array(byLightness.dropFirst()) : byLightness
        let n = lit.count
        let stops = lit.enumerated().map { i, t in
            GradientStop(position: n > 1 ? Double(i) / Double(n - 1) : 0, tone: ToneRef(tone: t.id, lightness: t.lab.L))
        }
        return DotsParams(ground: ToneRef(tone: darkest.id, lightness: darkest.lab.L), stops: stops).validated()
    }

    /// Lattice centres in working space near `p`: square cells `spacing` apart, or hex rows spacing x sqrt(3) / 2
    /// apart with every other row shifted by half a spacing (every neighbour exactly `spacing` away).
    static func centers(near p: WorkingPoint, spacing s: Double, grid: Grid) -> [WorkingPoint] {
        switch grid {
        case .square:
            let i = (p.x / s).rounded(.down), j = (p.y / s).rounded(.down)
            return [WorkingPoint(x: (i + 0.5) * s, y: (j + 0.5) * s)]
        case .hex:
            let h = s * 3.0.squareRoot() / 2
            let j = (p.y / h).rounded(.down)
            var out: [WorkingPoint] = []
            for row in [j - 1, j, j + 1] {
                let shift = Int(row).isMultiple(of: 2) ? 0 : s / 2
                let i = ((p.x - shift) / s).rounded()
                for col in [i - 1, i, i + 1] { out.append(WorkingPoint(x: col * s + shift, y: (row + 0.5) * h)) }
            }
            return out
        }
    }
}

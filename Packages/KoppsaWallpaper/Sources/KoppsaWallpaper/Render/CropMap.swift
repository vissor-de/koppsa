import CoreGraphics
import Foundation

/// Output pixels to the square working space (doc 10, 5.1). The output's long side covers the square's full side;
/// the short side is a centre crop. The Finish rotation (clockwise) and zoom turn the composition about the centre.
/// Every kernel uses `affine`; the editor's handles use `working(_:)` and `pixel(_:)`.
public struct CropMap: Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let rotation: Double
    public let zoom: Double

    /// working = (a x + b y + tx, c x + d y + ty) for pixel coordinates x, y (a pixel's centre is at + 0.5).
    public let a: Double, b: Double, c: Double, d: Double, tx: Double, ty: Double

    public init(outputSize width: Int, _ height: Int, rotation: Double = 0, zoom: Double = 1) {
        self.width = width
        self.height = height
        self.rotation = rotation
        self.zoom = zoom
        let long = Double(max(width, height, 1))
        let theta = rotation * .pi / 180, k = 1 / (max(zoom, 0.01) * long)
        // q = (pixel - centre) / long is the displayed point; the composition point is R(-theta) q / zoom.
        a = cos(theta) * k
        b = sin(theta) * k
        c = -sin(theta) * k
        d = cos(theta) * k
        let cx = Double(width) / 2, cy = Double(height) / 2
        tx = 0.5 - (a * cx + b * cy)
        ty = 0.5 - (c * cx + d * cy)
    }

    public init(outputSize width: Int, _ height: Int, finish: Finish) {
        self.init(outputSize: width, height, rotation: finish.rotation, zoom: finish.zoom)
    }

    /// The working-space point under pixel coordinates `p` (use x + 0.5, y + 0.5 for a pixel's centre).
    public func working(_ p: CGPoint) -> CGPoint {
        CGPoint(x: a * p.x + b * p.y + tx, y: c * p.x + d * p.y + ty)
    }

    /// The pixel coordinates of working-space point `w`.
    public func pixel(_ w: CGPoint) -> CGPoint {
        let det = a * d - b * c
        let x = w.x - tx, y = w.y - ty
        return CGPoint(x: (d * x - b * y) / det, y: (-c * x + a * y) / det)
    }
}

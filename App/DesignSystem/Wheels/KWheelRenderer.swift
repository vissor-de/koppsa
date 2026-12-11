import CoreGraphics
import Foundation
import KoppsaColor
import SwiftUI

/// Draws the harmony wheel's hue ring as a bitmap, from KoppsaColor: every hue at the ring's OKLCH lightness and
/// chroma (0.75, 0.13, the values the design's 24 conic stops measure), mapped into sRGB by the engine. Hue 0 points
/// up and hues grow clockwise, as the design's `conic-gradient(#f089aa 0deg, …)` runs.
///
/// Rendering happens once per size, scale and appearance, at the size the ring is shown (never a bitmap scaled
/// up); the cache hands back the same image object after that, so nothing is drawn per frame.
final class KWheelRenderer: @unchecked Sendable {
    struct Key: Hashable, Sendable {
        let diameter: CGFloat
        let inner: CGFloat
        let scale: CGFloat
        let dark: Bool
    }

    static let shared = KWheelRenderer()

    /// Wedges per full turn: 720 (half a degree each), each a little wider than its share so neighbours overlap.
    static let wedges = 720
    /// Rings kept at once.
    static let cacheLimit = 8

    private let lock = NSLock()
    private var images: [Key: CGImage] = [:]

    /// The ring for a size, scale and appearance, rendered on first use and cached; nil at a size with no pixels.
    func ring(diameter: CGFloat, scale: CGFloat, scheme: ColorScheme) -> CGImage? {
        ring(diameter: diameter, inner: KMetrics.Wheel.ringInner * diameter / KMetrics.Wheel.size, scale: scale,
             scheme: scheme)
    }

    /// The ring between radius `inner` and the outer edge (screen 12b: 166 and 206 of 500).
    func ring(diameter: CGFloat, inner: CGFloat, scale: CGFloat, scheme: ColorScheme) -> CGImage? {
        let key = Key(diameter: diameter, inner: inner, scale: scale, dark: scheme == .dark)
        lock.lock()
        defer { lock.unlock() }
        if let image = images[key] { return image }
        guard let image = Self.render(diameter: diameter, scale: scale, inner: inner) else { return nil }
        // The Harmony door draws the ring at the size it is shown (any size while the window is resized): the
        // cache keeps the latest few, so it stays small.
        if images.count >= Self.cacheLimit { images.removeAll(keepingCapacity: true) }
        images[key] = image
        return image
    }

    /// The engine's colour for a hue on the ring, as 0 ... 1 sRGB components.
    static func colour(hue: Double) -> (r: Double, g: Double, b: Double) {
        let e = OKLCH(L: KMetrics.Wheel.ringLightness, C: KMetrics.Wheel.ringChroma, h: Hue.normalised(hue))
            .mapped(to: .sRGB).encoded(in: .sRGB)
        return (min(max(e.r, 0), 1), min(max(e.g, 0), 1), min(max(e.b, 0), 1))
    }

    /// The hue under a point of the ring: 0 at the top, clockwise.
    static func hue(at point: CGPoint, centre: CGPoint) -> Double {
        Hue.normalised(atan2(point.x - centre.x, centre.y - point.y) * 180 / .pi)
    }

    /// Renders the ring between `inner` (less one point, so the disk covers its edge) and the outer edge, in pixels
    /// of `diameter x scale`, top row first.
    static func render(diameter: CGFloat, scale: CGFloat, inner: CGFloat) -> CGImage? {
        let px = Int((diameter * scale).rounded())
        // A zero or absurd size makes no bitmap context: nothing is drawn rather than trapping.
        guard px > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // y down, in points.
        ctx.translateBy(x: 0, y: CGFloat(px))
        ctx.scaleBy(x: scale, y: -scale)
        // Wedges without antialiasing, so each pixel takes the colour of the wedge holding its centre and no seam
        // shows between neighbours; the outer edge is antialiased below.
        ctx.setShouldAntialias(false)

        let c = CGPoint(x: diameter / 2, y: diameter / 2)
        // Wedges run 1 pt past the edge; the circle below trims them.
        let outer = diameter / 2 + 1
        let rIn = max(0, inner - 1)
        let step = 360.0 / Double(wedges)
        let overlap = step * 0.1
        func p(_ deg: Double, _ r: CGFloat) -> CGPoint {
            let a = deg * .pi / 180
            return CGPoint(x: c.x + r * sin(a), y: c.y - r * cos(a))
        }
        for i in 0..<wedges {
            let mid = Double(i) * step
            let a0 = mid - step / 2 - overlap, a1 = mid + step / 2 + overlap
            let rgb = colour(hue: mid)
            // Safe: four components in sRGB always make a colour.
            ctx.setFillColor(CGColor(colorSpace: space, components: [rgb.r, rgb.g, rgb.b, 1])!)
            ctx.beginPath()
            ctx.move(to: p(a0, rIn))
            ctx.addLine(to: p(a0, outer))
            ctx.addLine(to: p(a1, outer))
            ctx.addLine(to: p(a1, rIn))
            ctx.closePath()
            ctx.fillPath()
        }
        // Round the outer edge: clear everything outside the circle, antialiased. The region filled is the square
        // less the circle (even-odd), so the clear reaches every pixel outside it: a destination-in fill of the
        // circle alone changes nothing outside the shape it fills (Core Graphics composites only under the
        // shape), which left the wedges' 1 pt overshoot standing and cut flat by the bitmap's edges.
        ctx.setShouldAntialias(true)
        ctx.setBlendMode(.clear)
        ctx.addRect(CGRect(x: -1, y: -1, width: diameter + 2, height: diameter + 2))
        ctx.addEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        ctx.fillPath(using: .evenOdd)
        // The inner edge too, antialiased (screen 12b shows it: no disc covers it there).
        if inner > 0 {
            ctx.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: 2 * inner, height: 2 * inner))
            ctx.fillPath()
        }
        return ctx.makeImage()
    }
}

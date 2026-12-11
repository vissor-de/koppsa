import KoppsaColor
import SwiftUI

/// The colour lines under tracks and rulers. CSS interpolates them in OKLab or OKLCH; SwiftUI interpolates in sRGB,
/// so each is sampled through KoppsaColor into enough stops that the difference does not show.
enum KTrackGradient {
    /// `linear-gradient(90deg in oklab, from, to)`.
    static func oklab(from: OKLCH, to: OKLCH, samples: Int = 33) -> Gradient {
        let a = from.lab, b = to.lab
        return Gradient(stops: (0..<samples).map { i in
            let t = Double(i) / Double(samples - 1)
            let lab = OKLab(L: a.L + (b.L - a.L) * t, a: a.a + (b.a - a.a) * t, b: a.b + (b.b - a.b) * t)
            return .init(color: colour(OKLCH(lab)), location: t)
        })
    }

    /// `linear-gradient(90deg in oklch longer hue, oklch(L C 0), oklch(L C 360))`: the full hue circle.
    static func hueSweep(L: Double, C: Double, samples: Int = 37) -> Gradient {
        Gradient(stops: (0..<samples).map { i in
            let t = Double(i) / Double(samples - 1)
            return .init(color: colour(OKLCH(L: L, C: C, h: 360 * t)), location: t)
        })
    }

    /// The tracks on Controls and Iterate: black to white in OKLab.
    static var lightnessTrack: Gradient { oklab(from: OKLCH(L: 0, C: 0, h: 0), to: OKLCH(L: 1, C: 0, h: 0)) }
    /// The hue track on Controls: `oklch(62% 0.12 h)` round the circle.
    static var hueTrack: Gradient { hueSweep(L: 0.62, C: 0.12) }
    /// The Lightness ruler's colour track: `oklch(0% 0.05 h)` to `oklch(100% 0.05 h)` in OKLab, at a tone's hue.
    static func lightnessRuler(hue: Double) -> Gradient {
        oklab(from: OKLCH(L: 0, C: 0.05, h: hue), to: OKLCH(L: 1, C: 0.05, h: hue))
    }
    /// The Hue ruler's colour track: `oklch(51% 0.14 h)` round the circle.
    static var hueRuler: Gradient { hueSweep(L: 0.51, C: 0.14) }

    /// A swatch's components: in Display P3 when Settings asks for it and the display shows it, otherwise mapped into
    /// sRGB by the engine (doc 08 6.1).
    struct Swatch: Hashable, Sendable {
        enum Space: Hashable, Sendable { case sRGB, displayP3 }
        let space: Space
        let r: Double
        let g: Double
        let b: Double
    }

    static func swatch(_ c: OKLCH, p3: Bool) -> Swatch {
        let space: Gamut = p3 ? .displayP3 : .sRGB
        let e = c.mapped(to: space).encoded(in: space)
        return Swatch(space: p3 ? .displayP3 : .sRGB, r: e.r, g: e.g, b: e.b)
    }

    /// A palette colour as a swatch draws it (Settings, Colour, Working gamut).
    static func colour(_ c: OKLCH) -> Color {
        let s = swatch(c, p3: SwatchSpace.shared.p3)
        return Color(s.space == .displayP3 ? .displayP3 : .sRGB,
                     red: min(max(s.r, 0), 1), green: min(max(s.g, 0), 1), blue: min(max(s.b, 0), 1))
    }
}

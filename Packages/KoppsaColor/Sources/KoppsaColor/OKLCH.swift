import Foundation

/// OKLCH, the polar form of OKLab (doc 02, 3.5). `h` is in degrees, 0..<360.
public struct OKLCH: Sendable, Hashable, Codable {
    public var L: Double
    public var C: Double
    public var h: Double

    /// Below this chroma the hue is undefined.
    public static let achromaticThreshold = 0.0001

    public var hasHue: Bool { C >= OKLCH.achromaticThreshold }

    public init(L: Double, C: Double, h: Double) {
        self.L = L
        self.C = C
        self.h = h
    }

    public init(_ lab: OKLab) {
        let lab = lab.finite
        L = lab.L
        C = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        if C < OKLCH.achromaticThreshold {
            h = 0
        } else {
            var degrees = atan2(lab.b, lab.a) * 180 / .pi
            if degrees < 0 { degrees += 360 }
            if degrees >= 360 { degrees -= 360 }
            h = degrees
        }
    }

    public init(_ rgb: RGB) {
        self.init(OKLab(rgb.linear))
    }

    /// Parses a hex string as sRGB. Returns nil when `RGB(hex:)` does.
    public init?(hex: String) {
        guard let rgb = RGB(hex: hex) else { return nil }
        self.init(rgb)
    }

    public var lab: OKLab {
        let radians = h.finiteOrZero * .pi / 180
        let C = C.finiteOrZero
        return OKLab(L: L.finiteOrZero, a: C * cos(radians), b: C * sin(radians))
    }

    /// The colour with every NaN or infinite component as 0 (audit 1, S3): what conversions and mapping use.
    public var finite: OKLCH { OKLCH(L: L.finiteOrZero, C: C.finiteOrZero, h: h.finiteOrZero) }

    /// "#RRGGBB" through OKLab and sRGB, clamped per channel.
    public var hex: String {
        lab.linearRGB(in: .sRGB).encoded.hex
    }
}

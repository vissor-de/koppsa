import CoreGraphics
import KoppsaColor

/// The colour space a render is made in (doc 10 5.2; K4b): sRGB, or Display P3 for palettes with tones outside
/// sRGB. Both use the sRGB transfer curve; P3 converts OKLab to linear P3 in the kernels and maps tones into P3.
public enum WallpaperColorSpace: String, Sendable, Hashable, Codable, CaseIterable {
    case sRGB
    case displayP3

    public var gamut: Gamut {
        switch self {
        case .sRGB: .sRGB
        case .displayP3: .displayP3
        }
    }

    /// The CoreGraphics name attached to the image (and so its embedded profile).
    public var cgName: CFString {
        switch self {
        case .sRGB: CGColorSpace.sRGB
        case .displayP3: CGColorSpace.displayP3
        }
    }

    /// "sRGB" or "Display P3".
    public var title: String {
        switch self {
        case .sRGB: "sRGB"
        case .displayP3: "Display P3"
        }
    }
}

import Foundation

/// OKLab (Ottosson), doc 02, 3.2 and 3.3.
public struct OKLab: Sendable, Hashable, Codable {
    public var L: Double
    public var a: Double
    public var b: Double

    public init(L: Double, a: Double, b: Double) {
        self.L = L
        self.a = a
        self.b = b
    }

    /// Converts to linear sRGB first if needed, then applies doc 02, 3.2.
    public init(_ rgb: LinearRGB) {
        let c = rgb.converted(to: .sRGB)
        // A NaN or infinite channel counts as 0, so no conversion carries one on (audit 1, S3).
        let lms = Matrix3.linearSRGBToLMS.apply((c.r.finiteOrZero, c.g.finiteOrZero, c.b.finiteOrZero))
        let lms_ = (cbrt(lms.0), cbrt(lms.1), cbrt(lms.2))  // cbrt keeps the sign
        let lab = Matrix3.lmsToLab.apply(lms_)
        L = lab.0
        a = lab.1
        b = lab.2
    }

    /// Applies doc 02, 3.3 (as exact inverses of the 3.2 matrices), then converts to the requested gamut.
    public func linearRGB(in gamut: Gamut = .sRGB) -> LinearRGB {
        let lms_ = Matrix3.labToLMS.apply((L.finiteOrZero, a.finiteOrZero, b.finiteOrZero))
        let lms = (lms_.0 * lms_.0 * lms_.0, lms_.1 * lms_.1 * lms_.1, lms_.2 * lms_.2 * lms_.2)
        let v = Matrix3.lmsToLinearSRGB.apply(lms)
        return LinearRGB(r: v.0, g: v.1, b: v.2, gamut: .sRGB).converted(to: gamut)
    }
}

extension OKLab {
    /// The colour with every NaN or infinite component as 0.
    public var finite: OKLab { OKLab(L: L.finiteOrZero, a: a.finiteOrZero, b: b.finiteOrZero) }
}

extension Double {
    /// The value, or 0 when it is NaN or infinite: colour maths never carries either on (audit 1, S3).
    @inlinable public var finiteOrZero: Double { isFinite ? self : 0 }
}

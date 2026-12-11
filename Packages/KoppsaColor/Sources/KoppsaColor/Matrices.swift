/// A row-major 3x3 matrix.
struct Matrix3: Sendable, Hashable {
    var m: [Double]

    init(_ m: [Double]) {
        // Safe: only constant 3x3 tables reach this.
        precondition(m.count == 9)
        self.m = m
    }

    /// Linear Display P3 to linear sRGB, exactly as doc 02, 3.4.
    static let p3ToSRGB = Matrix3([
        1.2249401763, -0.2249401763, 0.0000000000,
        -0.0420569547, 1.0420569547, 0.0000000000,
        -0.0196375546, -0.0786360456, 1.0982736001,
    ])

    /// Linear sRGB to linear Display P3: the inverse of `p3ToSRGB`, computed once.
    static let sRGBToP3 = p3ToSRGB.inverse

    /// M1, linear sRGB to LMS, exactly as doc 02, 3.2.
    static let linearSRGBToLMS = Matrix3([
        0.4122214708, 0.5363325363, 0.0514459929,
        0.2119034982, 0.6806995451, 0.1073969566,
        0.0883024619, 0.2817188376, 0.6299787005,
    ])

    /// M2, cube-rooted LMS to OKLab, exactly as doc 02, 3.2.
    static let lmsToLab = Matrix3([
        0.2104542553, 0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050, 0.4505937099,
        0.0259040371, 0.7827717662, -0.8086757660,
    ])

    /// Inverse of M2 (doc 02, 3.3), computed once as an exact inverse.
    static let labToLMS = lmsToLab.inverse

    /// Inverse of M1 (doc 02, 3.3), computed once as an exact inverse.
    static let lmsToLinearSRGB = linearSRGBToLMS.inverse

    func apply(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
        (
            m[0] * v.0 + m[1] * v.1 + m[2] * v.2,
            m[3] * v.0 + m[4] * v.1 + m[5] * v.2,
            m[6] * v.0 + m[7] * v.1 + m[8] * v.2
        )
    }

    static func * (a: Matrix3, b: Matrix3) -> Matrix3 {
        var r = [Double](repeating: 0, count: 9)
        for i in 0..<3 {
            for j in 0..<3 {
                r[i * 3 + j] = a.m[i * 3] * b.m[j] + a.m[i * 3 + 1] * b.m[3 + j] + a.m[i * 3 + 2] * b.m[6 + j]
            }
        }
        return Matrix3(r)
    }

    var determinant: Double {
        m[0] * (m[4] * m[8] - m[5] * m[7])
            - m[1] * (m[3] * m[8] - m[5] * m[6])
            + m[2] * (m[3] * m[7] - m[4] * m[6])
    }

    /// The inverse by cofactors.
    var inverse: Matrix3 {
        let d = determinant
        // Safe: only constant, invertible colour-space matrices are inverted.
        precondition(d != 0, "Matrix is singular")
        return Matrix3([
            (m[4] * m[8] - m[5] * m[7]) / d,
            (m[2] * m[7] - m[1] * m[8]) / d,
            (m[1] * m[5] - m[2] * m[4]) / d,
            (m[5] * m[6] - m[3] * m[8]) / d,
            (m[0] * m[8] - m[2] * m[6]) / d,
            (m[2] * m[3] - m[0] * m[5]) / d,
            (m[3] * m[7] - m[4] * m[6]) / d,
            (m[1] * m[6] - m[0] * m[7]) / d,
            (m[0] * m[4] - m[1] * m[3]) / d,
        ])
    }
}

/// CIE xy chromaticities of an RGB space's primaries.
struct Primaries: Sendable {
    var red: (x: Double, y: Double)
    var green: (x: Double, y: Double)
    var blue: (x: Double, y: Double)
}

/// Builds the linear RGB to XYZ matrix from xy primaries and a white point (Y = 1).
/// Used by the tests to check the matrices in doc 02, 3.4.
func rgbToXYZMatrix(primaries p: Primaries, white w: (x: Double, y: Double)) -> Matrix3 {
    func xyz(_ c: (x: Double, y: Double)) -> (Double, Double, Double) {
        (c.x / c.y, 1, (1 - c.x - c.y) / c.y)
    }
    let r = xyz(p.red), g = xyz(p.green), b = xyz(p.blue), wp = xyz(w)
    let columns = Matrix3([
        r.0, g.0, b.0,
        r.1, g.1, b.1,
        r.2, g.2, b.2,
    ])
    let s = columns.inverse.apply(wp)
    return Matrix3([
        s.0 * r.0, s.1 * g.0, s.2 * b.0,
        s.0 * r.1, s.1 * g.1, s.2 * b.1,
        s.0 * r.2, s.1 * g.2, s.2 * b.2,
    ])
}

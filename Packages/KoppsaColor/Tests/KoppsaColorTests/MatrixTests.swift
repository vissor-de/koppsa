import Testing
@testable import KoppsaColor

@Suite struct MatrixTests {
    static let sRGBPrimaries = Primaries(red: (0.640, 0.330), green: (0.300, 0.600), blue: (0.150, 0.060))
    static let p3Primaries = Primaries(red: (0.680, 0.320), green: (0.265, 0.690), blue: (0.150, 0.060))
    static let d65 = (x: 0.3127, y: 0.3290)

    static func derivedP3ToSRGB() -> Matrix3 {
        let p3ToXYZ = rgbToXYZMatrix(primaries: p3Primaries, white: d65)
        let sRGBToXYZ = rgbToXYZMatrix(primaries: sRGBPrimaries, white: d65)
        return sRGBToXYZ.inverse * p3ToXYZ
    }

    static func expectClose(_ a: Matrix3, _ b: Matrix3, tolerance: Double = 1e-9) {
        for i in 0..<9 {
            #expect(abs(a.m[i] - b.m[i]) <= tolerance, "element \(i): \(a.m[i]) vs \(b.m[i])")
        }
    }

    @Test func p3ToSRGBMatchesDoc() {
        Self.expectClose(Self.derivedP3ToSRGB(), Matrix3.p3ToSRGB)
    }

    @Test func cachedInverseMatchesPrimaries() {
        Self.expectClose(Self.derivedP3ToSRGB().inverse, Matrix3.sRGBToP3)
    }
}

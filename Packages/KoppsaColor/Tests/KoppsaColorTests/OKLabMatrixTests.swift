import Testing
@testable import KoppsaColor

@Suite struct OKLabMatrixTests {
    /// The rounded 3.3 numbers from doc 02, kept here so the doc stays checked.
    static let docM2Inverse = Matrix3([
        1, 0.3963377774, 0.2158037573,
        1, -0.1055613458, -0.0638541728,
        1, -0.0894841775, -1.2914855480,
    ])
    static let docM1Inverse = Matrix3([
        4.0767416621, -3.3077115913, 0.2309699292,
        -1.2684380046, 2.6097574011, -0.3413193965,
        -0.0041960863, -0.7034186147, 1.7076147010,
    ])

    static func maxDifference(_ a: Matrix3, _ b: Matrix3) -> Double {
        zip(a.m, b.m).map { abs($0 - $1) }.max()!
    }

    @Test func labToLMSMatchesDoc() {
        let d = Self.maxDifference(Matrix3.labToLMS, Self.docM2Inverse)
        print("Largest difference, inverse of M2 vs doc 3.3: \(d)")
        #expect(d <= 1e-7)
    }

    @Test func lmsToLinearSRGBMatchesDoc() {
        let d = Self.maxDifference(Matrix3.lmsToLinearSRGB, Self.docM1Inverse)
        print("Largest difference, inverse of M1 vs doc 3.3: \(d)")
        #expect(d <= 1e-7)
    }

    @Test func inversesAreExact() {
        let identity = Matrix3([1, 0, 0, 0, 1, 0, 0, 0, 1])
        #expect(Self.maxDifference(Matrix3.lmsToLab * Matrix3.labToLMS, identity) <= 1e-12)
        #expect(Self.maxDifference(Matrix3.linearSRGBToLMS * Matrix3.lmsToLinearSRGB, identity) <= 1e-12)
    }
}

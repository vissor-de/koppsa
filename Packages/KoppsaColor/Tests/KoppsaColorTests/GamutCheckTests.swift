import Testing
@testable import KoppsaColor

@Suite struct GamutCheckTests {
    @Test func pureSRGBRedIsSRGB() throws {
        let red = try #require(OKLCH(hex: "#FF0000"))
        #expect(red.gamutStatus == .sRGB)
    }

    @Test func p3RedIsP3Only() {
        let red = OKLCH(RGB(r: 1, g: 0, b: 0, gamut: .displayP3))
        #expect(red.gamutStatus == .p3Only)
    }

    @Test func extremeGreenIsOutOfGamut() {
        #expect(OKLCH(L: 0.7, C: 0.4, h: 150).gamutStatus == .outOfGamut)
    }

    @Test(arguments: ["#FFFFFF", "#000000"])
    func whiteAndBlackAreInGamut(_ hex: String) throws {
        let c = try #require(OKLCH(hex: hex))
        #expect(c.isInGamut(.sRGB))
        #expect(c.isInGamut(.displayP3))
        #expect(c.gamutStatus == .sRGB)
    }

    @Test func clippedIsInGamut() {
        let c = OKLCH(L: 0.7, C: 0.4, h: 150)
        #expect(c.clipped(to: .sRGB).isInGamut(.sRGB))
        #expect(c.clipped(to: .displayP3).isInGamut(.displayP3))
    }
}

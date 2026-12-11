import Testing
@testable import KoppsaColor

@Suite struct HexTests {
    @Test(arguments: ["#B4532A", "B4532A", "#b4532a", "b4532A"])
    func parsesSixDigits(_ text: String) throws {
        let rgb = try #require(RGB(hex: text))
        #expect(rgb.r == 0xB4 / 255.0)
        #expect(rgb.g == 0x53 / 255.0)
        #expect(rgb.b == 0x2A / 255.0)
        #expect(rgb.gamut == .sRGB)
    }

    @Test(arguments: ["#F0A", "F0A", "#f0a", "f0A"])
    func parsesThreeDigits(_ text: String) throws {
        let rgb = try #require(RGB(hex: text))
        #expect(rgb.r == 1.0)
        #expect(rgb.g == 0.0)
        #expect(rgb.b == 0xAA / 255.0)
        #expect(rgb.hex == "#FF00AA")
    }

    @Test(arguments: ["#GG0000", "12345", ""])
    func rejectsInvalid(_ text: String) {
        #expect(RGB(hex: text) == nil)
    }

    @Test func roundsHalfStepsAwayFromZero() {
        // Exactly half-way between two 8-bit steps rounds up.
        #expect(RGB(r: 0.5, g: 0.5, b: 0.5).hex == "#808080")            // 127.5 -> 128
        #expect(RGB(r: 1.5 / 255, g: 2.5 / 255, b: 254.5 / 255).hex == "#0203FF")
        // Just below half-way rounds down.
        #expect(RGB(r: 1.49 / 255, g: 2.49 / 255, b: 254.49 / 255).hex == "#0102FE")
    }

    @Test func clampsOutOfRange() {
        #expect(RGB(r: 1.2, g: -0.3, b: 0.0).hex == "#FF0000")
    }

    @Test func formatsUppercase() {
        #expect(RGB(r: 0xAB / 255.0, g: 0xCD / 255.0, b: 0xEF / 255.0).hex == "#ABCDEF")
    }
}

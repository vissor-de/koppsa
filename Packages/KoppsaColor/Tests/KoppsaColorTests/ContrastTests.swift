import Testing
@testable import KoppsaColor

struct ContrastRow: Sendable, CustomTestStringConvertible {
    let text: String
    let background: String
    let ratio: Double
    var testDescription: String { "\(text) on \(background)" }
}

@Suite struct ContrastTests {
    /// Doc 02, 9.3, WCAG 2 column.
    static let doc02Rows: [ContrastRow] = [
        .init(text: "#000000", background: "#FFFFFF", ratio: 21.00),
        .init(text: "#FFFFFF", background: "#000000", ratio: 21.00),
        .init(text: "#777777", background: "#FFFFFF", ratio: 4.48),
        .init(text: "#1F3A5F", background: "#E9E4DA", ratio: 9.06),
        .init(text: "#B4532A", background: "#FFFFFF", ratio: 4.99),
    ]

    /// Fuji dawn pairs of the designed fixture (Fixtures.fujiDawn), not of the tones fuji.jpg gives.
    static let fujiRows: [ContrastRow] = [
        .init(text: "#050d39", background: "#efeeff", ratio: 16.33),  // Night on Snow
        .init(text: "#efeeff", background: "#1f40b6", ratio: 7.44),   // Snow on Fuji
        .init(text: "#050d39", background: "#fdaa24", ratio: 9.75),   // Night on Sunrise
    ]

    @Test(arguments: doc02Rows + fujiRows)
    func ratioMatches(_ row: ContrastRow) throws {
        let text = try #require(OKLCH(hex: row.text))
        let background = try #require(OKLCH(hex: row.background))
        let r = WCAG.ratio(text, background)
        print("\(row.text) on \(row.background): \(r)")
        #expect(abs(r - row.ratio) <= 0.01, "\(r) vs \(row.ratio)")
    }

    @Test(arguments: doc02Rows + fujiRows)
    func ratioIsSymmetric(_ row: ContrastRow) throws {
        let a = try #require(OKLCH(hex: row.text))
        let b = try #require(OKLCH(hex: row.background))
        #expect(WCAG.ratio(a, b) == WCAG.ratio(b, a))
    }

    @Test func targets() {
        #expect(WCAG.target(.aaNormal) == 4.5)
        #expect(WCAG.target(.aaLarge) == 3.0)
        #expect(WCAG.target(.aaaNormal) == 7.0)
        #expect(WCAG.target(.aaaLarge) == 4.5)
    }

    @Test func luminanceOfWhiteAndBlack() throws {
        #expect(abs(WCAG.luminance(try #require(OKLCH(hex: "#FFFFFF"))) - 1) <= 1e-6)
        #expect(abs(WCAG.luminance(try #require(OKLCH(hex: "#000000")))) <= 1e-12)
    }
}

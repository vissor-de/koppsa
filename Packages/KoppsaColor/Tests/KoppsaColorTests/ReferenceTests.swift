import Testing
@testable import KoppsaColor

struct ReferenceRow: Sendable, CustomTestStringConvertible {
    let name: String
    let rgb: RGB
    let hex: String?
    let L: Double
    let C: Double
    let h: Double?   // nil = undefined

    var testDescription: String { name }
}

let referenceRows: [ReferenceRow] = [
    .init(name: "#FFFFFF", rgb: RGB(hex: "#FFFFFF")!, hex: "#FFFFFF", L: 1.0000, C: 0.0000, h: nil),
    .init(name: "#000000", rgb: RGB(hex: "#000000")!, hex: "#000000", L: 0.0000, C: 0.0000, h: nil),
    .init(name: "#808080", rgb: RGB(hex: "#808080")!, hex: "#808080", L: 0.5999, C: 0.0000, h: nil),
    .init(name: "#FF0000", rgb: RGB(hex: "#FF0000")!, hex: "#FF0000", L: 0.6280, C: 0.2577, h: 29.23),
    .init(name: "#00FF00", rgb: RGB(hex: "#00FF00")!, hex: "#00FF00", L: 0.8664, C: 0.2948, h: 142.50),
    .init(name: "#0000FF", rgb: RGB(hex: "#0000FF")!, hex: "#0000FF", L: 0.4520, C: 0.3132, h: 264.05),
    .init(name: "#B4532A", rgb: RGB(hex: "#B4532A")!, hex: "#B4532A", L: 0.5574, C: 0.1375, h: 41.94),
    .init(name: "#1F3A5F", rgb: RGB(hex: "#1F3A5F")!, hex: "#1F3A5F", L: 0.3467, C: 0.0731, h: 256.69),
    .init(name: "#E9E4DA", rgb: RGB(hex: "#E9E4DA")!, hex: "#E9E4DA", L: 0.9200, C: 0.0145, h: 84.58),
    .init(name: "P3 color(display-p3 1 0 0)", rgb: RGB(r: 1, g: 0, b: 0, gamut: .displayP3), hex: nil, L: 0.6486, C: 0.2995, h: 28.96),
]

@Suite struct ReferenceTests {
    @Test(arguments: referenceRows)
    func matchesDoc02(_ row: ReferenceRow) {
        let lch = OKLCH(row.rgb)
        #expect(abs(lch.L - row.L) <= 0.0005, "L \(lch.L) vs \(row.L)")
        #expect(abs(lch.C - row.C) <= 0.0005, "C \(lch.C) vs \(row.C)")
        if let h = row.h {
            #expect(lch.hasHue)
            #expect(abs(lch.h - h) <= 0.05, "h \(lch.h) vs \(h)")
        } else {
            #expect(lch.hasHue == false, "C \(lch.C) should be below the achromatic threshold")
        }
    }

    @Test(arguments: referenceRows.filter { $0.hex != nil })
    func hexRoundTrip(_ row: ReferenceRow) throws {
        let hex = try #require(row.hex)
        let lch = try #require(OKLCH(hex: hex))
        #expect(lch.hex == hex)
    }
}

import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Screen 14's strip (build step H9b): four rows of 11, the tone itself in the middle.
@Suite struct AlternativesTests {
    static let fujiID = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!

    static func close(_ a: OKLCH, _ b: OKLCH) -> Bool {
        a.lab.distance(to: b.lab) < 1e-9
    }

    @Test func fujiStripRowsFollowScreen14() throws {
        let palette = Fixtures.fujiDawn
        let fuji = palette.tones.first { $0.id == Self.fujiID }!.color
        let strip = try #require(Alternatives.strip(for: Self.fujiID, in: palette))
        let rows = [strip.hue, strip.chroma, strip.lightness, strip.temperature]
        for row in rows {
            #expect(row.count == 11)
            #expect(Self.close(row[Alternatives.currentIndex].color, fuji.mapped(to: .sRGB)))
            #expect(row.allSatisfy { $0.color.isInGamut(.sRGB) })
        }
        for (i, k) in (-5...5).enumerated() {
            let d = Double(k)
            #expect(Self.close(strip.hue[i].color, OKLCH(L: fuji.L, C: fuji.C, h: Hue.normalised(fuji.h + 15 * d)).mapped(to: .sRGB)))
            let factor = k < 0 ? 1 - 0.15 * -d : 1 + 0.2 * d
            #expect(Self.close(strip.chroma[i].color, OKLCH(L: fuji.L, C: fuji.C * factor, h: fuji.h).mapped(to: .sRGB)))
            #expect(Self.close(strip.lightness[i].color, OKLCH(L: fuji.L + 0.05 * d, C: fuji.C, h: fuji.h).mapped(to: .sRGB)))
            // Fuji (266°) reaches the warm hue (55°) by going up, so the warmer side (left) adds 8° per step.
            #expect(Self.close(strip.temperature[i].color, OKLCH(L: fuji.L, C: fuji.C, h: Hue.normalised(fuji.h - 8 * d)).mapped(to: .sRGB)))
        }
    }

    @Test func screen14Hexes() throws {
        let strip = try #require(Alternatives.strip(for: Self.fujiID, in: Fixtures.fujiDawn))
        let drawn: [[String]] = [
            ["#0c5c59", "#0c5b63", "#0c596d", "#0b577a", "#0a528f", "#1f40b6", "#4534b3", "#5e29a9", "#711d9a", "#800f86", "#8a0e6c"],
            ["#465066", "#3f4f75", "#374d84", "#304b93", "#2847a2", "#1f40b6", "#1735ca", "#1423de", "#1418e5", "#1418e5", "#1418e5"],
            ["#020245", "#040462", "#070881", "#0b1d95", "#142fa5", "#1f40b6", "#2b50c7", "#3860d8", "#4570e9", "#5480f9", "#6a93fa"],
            ["#6b21a0", "#6028a8", "#552eae", "#4734b3", "#373ab5", "#1f40b6", "#094ca1", "#0a528d", "#0b5581", "#0b5778", "#0c5871"],
        ]
        let f = Fixtures.fujiDawn.tones.first { $0.id == Self.fujiID }!.color
        let raws: [[OKLCH]] = [
            (-5...5).map { OKLCH(L: f.L, C: f.C, h: Hue.normalised(f.h + 15 * Double($0))) },
            (-5...5).map { k in OKLCH(L: f.L, C: f.C * (k < 0 ? 1 + 0.15 * Double(k) : 1 + 0.2 * Double(k)), h: f.h) },
            (-5...5).map { OKLCH(L: f.L + 0.05 * Double($0), C: f.C, h: f.h) },
            (-5...5).map { OKLCH(L: f.L, C: f.C, h: Hue.normalised(f.h - 8 * Double($0))) },
        ]
        let rows = [strip.hue, strip.chroma, strip.lightness, strip.temperature]
        var off = 0
        for ((row, hexes), raw) in zip(zip(rows, drawn), raws) {
            for ((c, hex), r) in zip(zip(row, hexes), raw) {
                let d = c.color.lab.distance(to: OKLCH(hex: hex)!.lab)
                // Candidates already inside sRGB match the drawing; ones the engine's mapping brought in land
                // close to the drawn edge colour (the drawing reduced chroma alone).
                #expect(d <= (r.isInGamut(.sRGB) ? 0.01 : 0.04), "\(c.color.hex) vs \(hex)")
                if d > 0.01 { off += 1; print("H9b strip \(c.color.hex.lowercased()) vs drawn \(hex): dE \(d)") }
            }
        }
        print("H9b strip swatches more than dE 0.01 from screen 14: \(off) of 44")
    }

    @Test func mappedDuplicatesAreKept() throws {
        // A light tone: L + 0.05k clamps at 0.98 from k = 2, so the right of the lightness row repeats.
        let light = Tone(color: OKLCH(L: 0.9, C: 0.05, h: 90), weight: 0.5)
        let dark = Tone(color: OKLCH(L: 0.3, C: 0.05, h: 250), weight: 0.5)
        let palette = try Palette(name: "l", tones: [light, dark], source: .manual)
        let strip = try #require(Alternatives.strip(for: light.id, in: palette))
        #expect(strip.lightness.count == 11)
        #expect(Set(strip.lightness[7...].map { $0.color.hex }).count == 1)
        // Fuji's chroma row keeps all 11, the top three at the sRGB edge.
        let fuji = try #require(Alternatives.strip(for: Self.fujiID, in: Fixtures.fujiDawn))
        #expect(fuji.chroma.count == 11)
    }

    @Test func neighbourScoreIsMinimumDistance() throws {
        let palette = Fixtures.fujiDawn
        let strip = try #require(Alternatives.strip(for: Self.fujiID, in: palette))
        let others = palette.tones.filter { $0.id != Self.fujiID }.map { $0.color.mapped(to: .sRGB).lab }
        for c in strip.hue + strip.lightness {
            let expected = others.map { c.color.lab.distance(to: $0) }.min()!
            #expect(abs(c.neighbourScore - expected) <= 1e-12)
        }
    }

    @Test func neutralToneIsTinted() throws {
        let grey = Tone(color: try #require(OKLCH(hex: "#808080")), weight: 0.5)
        let navy = Tone(color: try #require(OKLCH(hex: "#1F3A5F")), weight: 0.5)
        let palette = try Palette(name: "n", tones: [grey, navy], source: .manual)
        let strip = try #require(Alternatives.strip(for: grey.id, in: palette))
        for row in [strip.hue, strip.temperature] {
            #expect(row.count == 11)
            for (i, c) in row.enumerated() where i != Alternatives.currentIndex {
                #expect(c.tinted)
                #expect(abs(c.color.C - 0.04) <= 1e-3, "C \(c.color.C)")
            }
            #expect(!row[Alternatives.currentIndex].tinted)
        }
        #expect(strip.chroma.allSatisfy { !$0.tinted } && strip.lightness.allSatisfy { !$0.tinted })
    }

    @Test func unknownIDIsNil() {
        #expect(Alternatives.strip(for: UUID(), in: Fixtures.fujiDawn) == nil)
    }
}

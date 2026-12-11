import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct EditTests {
    static let snow = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let reed = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let fuji = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    static let night = UUID(uuidString: "00000000-0000-0000-0000-000000000005")!

    @Test(arguments: SplitMode.allCases)
    func splitMakesSixTones(_ mode: SplitMode) throws {
        let p = try Fixtures.fujiDawn.splitting(Self.reed, mode: mode)
        #expect(p.tones.count == 6)
        #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
        #expect(p.tones[2].id == Self.reed)
        #expect(p.tones[3].id != Self.reed)
        #expect(p.tones[2].weight == 0.045 && p.tones[3].weight == 0.045)
        #expect(p.tones[2].name == "Reed" && p.tones[3].name == "Reed")
        #expect(p.tones[3].origin == p.tones[2].origin)
        print("split \(mode): \(p.tones[2].hex) \(p.tones[3].hex)")
        for t in p.tones { #expect(t.color.isInGamut(.sRGB)) }
        let original = Fixtures.fujiDawn.tones[2].color
        switch mode {
        case .lightness:
            #expect(abs(p.tones[2].color.L - (original.L - 0.07)) <= 1e-9)
            #expect(abs(p.tones[3].color.L - (original.L + 0.07)) <= 1e-9)
        case .hue:
            // Gamut mapping may take the clip exit, which stays within jnd of the unmapped split (doc 02, 16.3).
            let rawA = OKLCH(L: original.L, C: original.C, h: original.h - 15)
            let rawB = OKLCH(L: original.L, C: original.C, h: original.h + 15)
            #expect(p.tones[2].color.lab.distance(to: rawA.lab) < Threshold.jnd)
            #expect(p.tones[3].color.lab.distance(to: rawB.lab) < Threshold.jnd)
        case .chroma:
            #expect(p.tones[2].color.C < original.C && p.tones[3].color.C > original.C)
        }
    }

    @Test func lightnessSplitOnSnowShiftsToFit() throws {
        let p = try Fixtures.fujiDawn.splitting(Self.snow, mode: .lightness)
        let a = p.tones[0].color.L, b = p.tones[1].color.L
        print("Snow split L: \(a), \(b)")
        #expect(b <= 0.98 + 1e-9)
        #expect(a >= 0.02)
        // Before mapping the pair sits at 0.84 and 0.98; the upper one is out of sRGB and may take the clip exit.
        let snow = Fixtures.fujiDawn.tones[0].color
        #expect(abs(a - 0.84) <= 1e-9)
        #expect(p.tones[1].color.lab.distance(to: OKLCH(L: 0.98, C: snow.C * 0.95, h: snow.h).lab) < Threshold.jnd)
    }

    @Test func splitAtTwelveThrows() throws {
        let tones = (0..<12).map { Tone(color: OKLCH(L: 0.5, C: 0.1, h: Double($0) * 30), weight: 1) }
        let p = try Palette(name: "twelve", tones: tones, source: .manual)
        #expect(throws: EditError.toneCount) { try p.splitting(tones[0].id) }
    }

    @Test func mergeFujiAndNight() throws {
        let base = Fixtures.fujiDawn
        let p = try base.merging(Self.fuji, Self.night)
        #expect(p.tones.count == 4)
        let merged = p.tones[3]
        #expect(merged.id == Self.fuji && merged.name == "Fuji")
        #expect(abs(merged.weight - 0.84) <= 1e-12)
        let f = base.tones[3].color.lab, n = base.tones[4].color.lab
        let expected = OKLab(L: (f.L * 0.46 + n.L * 0.38) / 0.84, a: (f.a * 0.46 + n.a * 0.38) / 0.84, b: (f.b * 0.46 + n.b * 0.38) / 0.84)
        #expect(merged.color.lab.distance(to: expected) <= 1e-9, "merged \(merged.color) vs \(OKLCH(expected))")
        print("merge Fuji + Night: \(merged.hex)")
    }

    @Test func removeSharesWeight() throws {
        let p = try Fixtures.fujiDawn.removing(Self.reed)
        #expect(p.tones.count == 4)
        #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
        let originals = Fixtures.fujiDawn.tones.filter { $0.id != Self.reed }
        for (o, n) in zip(originals, p.tones) {
            #expect(abs(n.weight - o.weight / 0.91) <= 1e-12)
            #expect(n.color == o.color)
        }
    }

    @Test func errors() throws {
        var locked = Fixtures.fujiDawn
        locked.tones[2].locked = true
        #expect(throws: EditError.locked) { try locked.splitting(Self.reed) }
        #expect(throws: EditError.locked) { try locked.merging(Self.reed, Self.fuji) }
        #expect(throws: EditError.locked) { try locked.merging(Self.fuji, Self.reed) }
        #expect(throws: EditError.locked) { try locked.removing(Self.reed) }

        let unknown = UUID()
        #expect(throws: EditError.unknownTone) { try Fixtures.fujiDawn.splitting(unknown) }
        #expect(throws: EditError.unknownTone) { try Fixtures.fujiDawn.merging(unknown, Self.fuji) }
        #expect(throws: EditError.unknownTone) { try Fixtures.fujiDawn.merging(Self.fuji, unknown) }
        #expect(throws: EditError.unknownTone) { try Fixtures.fujiDawn.removing(unknown) }

        #expect(throws: EditError.sameTone) { try Fixtures.fujiDawn.merging(Self.fuji, Self.fuji) }

        let single = try Palette(name: "one", tones: [Fixtures.fujiDawn.tones[0]], source: .manual)
        #expect(throws: EditError.toneCount) { try single.removing(Self.snow) }
    }
}

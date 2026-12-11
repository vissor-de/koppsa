import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step H10: the split's distance (doc 02, 7.5; screen 57's Distance ruler, 0 to 0.40 in steps of 0.01).
@Suite struct SplitDistanceTests {
    static let reed = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let fuji = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!

    @Test func rulerRangeAndDefault() {
        #expect(Palette.splitDistanceRange == 0...0.40)
        #expect(Palette.splitDistanceStep == 0.01)
        #expect(Palette.splitDistance == 0.14)
    }

    /// The default distance gives exactly the result before H10, for every mode and tone.
    @Test(arguments: SplitMode.allCases)
    func defaultIsTheOldResult(_ mode: SplitMode) throws {
        for tone in Fixtures.fujiDawn.tones {
            let old = try Fixtures.fujiDawn.splitting(tone.id, mode: mode)
            let explicit = try Fixtures.fujiDawn.splitting(tone.id, mode: mode, distance: Palette.splitDistance)
            #expect(old == explicit)
            #expect(try Operations.apply(.split(toneID: tone.id, mode: mode), to: Fixtures.fujiDawn) == old)
            #expect(try Operations.apply(.split(toneID: tone.id, mode: mode, distance: 0.14), to: Fixtures.fujiDawn) == old)
        }
        // Before H10 the lightness pair sat 0.07 either side of the tone.
        let p = try Fixtures.fujiDawn.splitting(Self.reed, mode: .lightness)
        let reed = Fixtures.fujiDawn.tones[2].color
        #expect(abs(p.tones[2].color.L - (reed.L - 0.07)) <= 1e-9)
        #expect(abs(p.tones[3].color.L - (reed.L + 0.07)) <= 1e-9)
    }

    /// A larger distance moves the two tones further apart along the chosen axis.
    @Test(arguments: SplitMode.allCases)
    func largerDistanceMovesFurtherApart(_ mode: SplitMode) throws {
        func gap(_ d: Double) throws -> Double {
            let p = try Fixtures.fujiDawn.splitting(Self.reed, mode: mode, distance: d)
            let a = p.tones[2].color, b = p.tones[3].color
            switch mode {
            case .lightness: return abs(b.L - a.L)
            case .hue: return abs(Hue.difference(from: a.h, to: b.h))
            case .chroma: return abs(b.C - a.C)
            }
        }
        let distances = [0.06, 0.10, 0.14, 0.20, 0.26]
        let gaps = try distances.map(gap)
        print("H10 split \(mode) gaps: \(gaps)")
        for (a, b) in zip(gaps, gaps.dropFirst()) { #expect(b > a) }
    }

    /// In lightness the distance is the gap between the two tones' L (screen 57: 0.53 and 0.34, 0.19 apart).
    @Test func lightnessDistanceIsTheGap() throws {
        let p = try Fixtures.fujiDawn.splitting(Self.fuji, mode: .lightness, distance: 0.19)
        let fuji = Fixtures.fujiDawn.tones[3].color
        #expect(abs(p.tones[3].color.L - (fuji.L - 0.095)) <= 1e-9)
        #expect(abs(p.tones[4].color.L - (fuji.L + 0.095)) <= 1e-9)
    }

    /// Hue and chroma scale with the distance: 15° and ±25 % at the default.
    @Test func hueAndChromaScaleWithDistance() throws {
        let reed = Fixtures.fujiDawn.tones[2].color
        let p = try Fixtures.fujiDawn.splitting(Self.reed, mode: .hue, distance: 0.28)
        let rawA = OKLCH(L: reed.L, C: reed.C, h: Hue.normalised(reed.h - 30))
        let rawB = OKLCH(L: reed.L, C: reed.C, h: Hue.normalised(reed.h + 30))
        #expect(p.tones[2].color.lab.distance(to: rawA.mapped(to: .sRGB).lab) < 1e-9)
        #expect(p.tones[3].color.lab.distance(to: rawB.mapped(to: .sRGB).lab) < 1e-9)
        let q = try Fixtures.fujiDawn.splitting(Self.reed, mode: .chroma, distance: 0.07)
        #expect(q.tones[2].color.lab.distance(to: OKLCH(L: reed.L, C: reed.C * 0.875, h: reed.h).mapped(to: .sRGB).lab) < 1e-9)
    }

    /// The weights still add up to the original tone's, at any distance.
    @Test(arguments: SplitMode.allCases)
    func weightsSumToTheOriginal(_ mode: SplitMode) throws {
        for d in stride(from: 0.0, through: 0.40, by: 0.05) {
            for tone in Fixtures.fujiDawn.tones {
                let p = try Fixtures.fujiDawn.splitting(tone.id, mode: mode, distance: d)
                let i = try #require(p.tones.firstIndex { $0.id == tone.id })
                #expect(abs(p.tones[i].weight + p.tones[i + 1].weight - tone.weight) <= 1e-12)
                #expect(abs(p.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
                for t in p.tones { #expect(t.color.isInGamut(.sRGB)) }
            }
        }
    }

    /// Distances outside the ruler are clamped to it.
    @Test func distanceIsClampedToTheRuler() throws {
        let over = try Fixtures.fujiDawn.splitting(Self.reed, mode: .lightness, distance: 0.9)
        let top = try Fixtures.fujiDawn.splitting(Self.reed, mode: .lightness, distance: 0.40)
        #expect(over == top)
        let under = try Fixtures.fujiDawn.splitting(Self.reed, mode: .lightness, distance: -1)
        let zero = try Fixtures.fujiDawn.splitting(Self.reed, mode: .lightness, distance: 0)
        #expect(under == zero)
    }

    /// The operation stores the distance only when it is not the default, so older history lines read unchanged.
    @Test func operationCodable() throws {
        let enc = JSONEncoder()
        enc.outputFormatting = .sortedKeys
        let plain = OperationKind.split(toneID: Self.reed, mode: .hue)
        let json = String(decoding: try enc.encode(plain), as: UTF8.self)
        #expect(!json.contains("distance"))
        #expect(try JSONDecoder().decode(OperationKind.self, from: Data(json.utf8)) == plain)
        let far = OperationKind.split(toneID: Self.reed, mode: .hue, distance: 0.25)
        let back = try JSONDecoder().decode(OperationKind.self, from: enc.encode(far))
        #expect(back == far)
        // Replay gives the same result.
        let after = try Operations.apply(far, to: Fixtures.fujiDawn)
        let op = Operation(kind: far, date: Date(timeIntervalSince1970: 0), before: Fixtures.fujiDawn, after: after)
        #expect(try Operations.replay(op) == after)
    }
}

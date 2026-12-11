import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// Doc 10 4.9: every Tiles pattern colours from the form's own slots (Mix, shifts and custom colours kept), weighted by
/// share times tone weight; a Tiles of plain palette tones draws as it always did.
@Suite struct TilesSlotsTests {
    static let teal = OKLCH(L: 0.62, C: 0.13, h: 190)

    /// Three edited slots: Snow mixed toward Night, Reed hue-shifted, a custom teal.
    static var slots: [ToneRef] {
        var mixed = K2b.ref("Snow")
        mixed.mix = .init(WP.tone("Night"), amount: 0.5)
        var shifted = K2b.ref("Reed")
        shifted.hueShift = 90
        shifted.lightnessShift = 0.1
        return [mixed, shifted, K2b.ref("Fuji").customised(teal)]
    }

    static func tiles(_ pattern: TilesParams.Pattern) throws -> WallpaperRecipe {
        try WP.tiles {
            $0.pattern = pattern
            $0.stops = Self.slots.enumerated().map { GradientStop(position: Double($0.offset) / 2, tone: $0.element) }
            $0.gap = 12
            $0.cornerRadius = 0
            $0.shape = .square
        }
    }

    @Test(arguments: TilesParams.Pattern.allCases)
    func everyPatternDrawsTheEditedSlots(pattern: TilesParams.Pattern) throws {
        let r = try Self.tiles(pattern)
        let p = WP.tilesParams(r)
        let drawn = p.drawn(tones: K2b.table, seed: 42)
        let slots = Set(Self.slots)
        #expect(drawn.allSatisfy { slots.contains($0.tone) }, "\(pattern): only the form's slots")
        #expect(Set(drawn.map(\.tone)) == slots, "\(pattern): every slot used")
        // On the render, each tile centre shows its slot's resolved colour.
        let n = 480
        let px = try WP.render(r, n, n)
        for t in drawn where t.index.row < 16 {
            let x = (t.index.column * n + n / 2) / 16, y = (t.index.row * n + n / 2) / 16
            #expect(BandsTests.shows(px, x, y, K2b.lab(t.tone)), "\(pattern) tile \(t.index)")
        }
    }

    @Test func randomWeighsSharesTimesToneWeight() throws {
        let slots = Self.slots
        var p = WP.tilesParams(try Self.tiles(.random))
        p.columns = 48
        p = p.validated()
        func count(_ p: TilesParams, _ table: ToneTable = K2b.table) -> [Int] {
            let drawn = p.drawn(tones: table, seed: 42)
            return slots.map { s in drawn.filter { $0.tone == s }.count }
        }
        // No shares: each stop counts the same.
        let even = count(p)
        #expect(even.allSatisfy { abs(Double($0) / 2304 - 1.0 / 3) < 0.05 })
        // Shares from a first visit: the custom slot 60 %.
        p.shares = [ColourSlot(tone: slots[0], share: 0.2), ColourSlot(tone: slots[1], share: 0.2),
                    ColourSlot(tone: slots[2], share: 0.6)]
        p = p.validated()
        let shared = count(p)
        #expect(abs(Double(shared[2]) / 2304 - 0.6) < 0.05)
        // Snow's tone weight 2 doubles the mixed slot (a custom colour weighs 1).
        let settings = ToneSettings(entries: WP.palette.tones.map {
            .init(tone: $0.id, enabled: true, weight: $0.name == "Snow" ? 2 : 1)
        })
        let weighted = count(p, ToneTable(palette: WP.palette, settings: settings))
        #expect(abs(Double(weighted[0]) / 2304 - 0.4 / 1.2) < 0.05)
        // Seeded: the same every time.
        #expect(count(p) == shared)
    }

    @Test func plainPaletteTilesDrawAsBefore() throws {
        // The default stops are the palette's tones, unedited: the patterns use the palette's order and weights, so
        // the goldens (tiles-default, tiles-circle-checker-jitter) stay byte for byte.
        let p = WP.tilesParams(try WP.tiles { $0.pattern = .sequence })
        let slots = p.patternSlots(tones: K2b.table)
        #expect(slots.refs == K2b.table.usable.map { ToneRef(tone: $0.id, lightness: $0.lab.L) })
        #expect(slots.weights == K2b.table.usable.map(\.weight))
    }

    @Test func determinismAtTwoSizes() throws {
        for pattern in [TilesParams.Pattern.random, .checker] {
            var r = try Self.tiles(pattern)
            r.formParams = .tiles({ var p = WP.tilesParams(r); p.jitter = 0.5; return p }())
            for (w, h) in [(320, 200), (512, 512)] {
                #expect(try WP.render(r, w, h) == WP.render(r, w, h), "\(pattern) \(w) x \(h)")
            }
            #expect(WP.tilesParams(r).drawn(tones: K2b.table, seed: 42) == WP.tilesParams(r).drawn(tones: K2b.table, seed: 42))
        }
    }

    @Test func shuffleTonesReverseAndPaletteSwapKeepSharesOnTheirSlots() throws {
        let src = try FormStateTests.editedMesh()
        let tiles = try src.switchingForm(to: .tiles, palette: WP.palette)
        let p = WP.tilesParams(tiles)
        #expect(!p.shares.isEmpty && Set(p.shares.map(\.tone)) == Set(p.stops.map(\.tone)))
        // Shuffle tones: the shares move with their slots.
        let shuffled = WP.tilesParams(tiles.shuffledTones(seed: 9))
        #expect(Set(shuffled.shares.map(\.tone)) == Set(shuffled.stops.map(\.tone)))
        #expect(shuffled.shares.map(\.share) == p.shares.map(\.share))
        // Reversing the stops keeps the slots and their shares.
        var reversed = p
        reversed.stops = p.stops.map { var s = $0; s.position = 1 - s.position; return s }
        reversed = reversed.validated()
        #expect(reversed.shares == p.shares)
        #expect(Set(reversed.drawn(tones: K2b.table, seed: 42).map(\.tone)).isSubset(of: Set(p.stops.map(\.tone))))
        // The file round-trips; an older file without shares reads with none.
        #expect(try JSONDecoder().decode(TilesParams.self, from: JSONEncoder().encode(p)) == p)
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
        object["shares"] = nil
        let old = try JSONDecoder().decode(TilesParams.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.shares.isEmpty && old.stops == p.stops)
    }
}

import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K3: the editor's recipe changes: palette swap (doc 10, 2 and 5.3), the form strip, and the Bands and Rings
/// steppers.
@Suite struct EditingTests {
    /// Three tones, light to dark, none of Fuji dawn's ids.
    static func dusk() throws -> Palette {
        let tones = [("Pale", "#f2e8d8"), ("Ember", "#d0612f"), ("Deep", "#1b1a2e")].enumerated().map { i, t in
            Tone(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000a\(i)")!, color: OKLCH(hex: t.1)!, name: t.0,
                 weight: 1, salience: 0, role: nil, locked: false, origin: .manual)
        }
        return try Palette(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000b0")!, name: "Dusk", tones: tones,
                           source: .manual)
    }

    @Test func lightnessOrderWithoutRoles() {
        let id = { (n: Int) in UUID(uuidString: "00000000-0000-0000-0000-00000000000\(n)")! }
        let old = [WallpaperRecipe.SwapTone(id: id(1), lightness: 0.9), .init(id: id(2), lightness: 0.2),
                   .init(id: id(3), lightness: 0.5)]
        let new = [WallpaperRecipe.SwapTone(id: id(7), lightness: 0.1), .init(id: id(8), lightness: 0.95)]
        let map = WallpaperRecipe.toneMap(from: old, roles: nil, to: new, roles: nil)
        // Darkest to darkest, lightest to lightest; the middle one to the nearer end of an even spread.
        #expect(map[id(2)]?.id == id(7))
        #expect(map[id(1)]?.id == id(8))
        #expect(map[id(3)] != nil)
    }

    @Test func rolesComeBeforeLightness() {
        let id = { (n: Int) in UUID(uuidString: "00000000-0000-0000-0000-00000000000\(n)")! }
        let old = [WallpaperRecipe.SwapTone(id: id(1), lightness: 0.9), .init(id: id(2), lightness: 0.2)]
        let new = [WallpaperRecipe.SwapTone(id: id(7), lightness: 0.1), .init(id: id(8), lightness: 0.95)]
        // The light old tone is the background, and so is the dark new one: the ground stays the ground.
        let oldRoles = RoleMap(background: .tone(id(1)), surface: .tone(id(1)), text: .tone(id(2)),
                               accent: .tone(id(2)), highlight: .tone(id(2)), lowContrastAccent: false)
        let newRoles = RoleMap(background: .tone(id(7)), surface: .tone(id(7)), text: .tone(id(8)),
                               accent: .tone(id(8)), highlight: .tone(id(8)), lowContrastAccent: false)
        let map = WallpaperRecipe.toneMap(from: old, roles: oldRoles, to: new, roles: newRoles)
        #expect(map[id(1)]?.id == id(7))
        #expect(map[id(2)]?.id == id(8))
    }

    @Test(arguments: WallpaperForm.allCases)
    func paletteSwapKeepsFormAndComposition(form: WallpaperForm) throws {
        let r = try WallpaperRecipe.makeDefault(form: form, palette: WP.palette, seed: 42)
        let dusk = try Self.dusk()
        let s = r.onPalette(dusk, id: dusk.id, roles: Roles.automatic(for: dusk), from: WP.palette,
                            roles: Roles.automatic(for: WP.palette))
        #expect(s.paletteID == dusk.id && s.form == form && s.id == r.id && s.name == r.name && s.seed == r.seed)
        #expect(s.finish == r.finish)
        let ids = Set(dusk.tones.map(\.id))
        #expect(s.formParams.toneRefs.allSatisfy { ids.contains($0.tone) })
        // Only the tones changed: the same structure as before.
        #expect(ShuffleTests.structure(s) == ShuffleTests.structure(r))
        #expect(s == s.validated())
        // It renders with the new palette.
        _ = try WP.render(s, palette: dusk, 32, 20)
    }

    @Test(arguments: WallpaperForm.allCases)
    func formSwitchKeepsTheWallpaper(form: WallpaperForm) throws {
        var r = try WallpaperRecipe.makeDefault(form: .mesh, palette: WP.palette, seed: 42)
        r.name = "Dawn fabric"
        r.finish.grainAmount = 0.15
        let s = try r.switchingForm(to: form, palette: WP.palette)
        #expect(s.form == form && s.paletteID == r.paletteID && s.tones == r.tones && s.frozen == r.frozen)
        #expect(s.id == r.id && s.name == "Dawn fabric" && s.finish == r.finish && s.seed == r.seed)
        // Reset form: that form's own default for the palette.
        let d = try WallpaperRecipe.makeDefault(form: form, palette: WP.palette, seed: 42)
        #expect(try s.resettingForm(palette: WP.palette).formParams == d.formParams)
    }

    @Test func bandAndRingCounts() throws {
        let table = ToneTable(palette: WP.palette)
        let bands = BandsParams.makeDefault(tones: table)
        let seven = bands.withBandCount(7, tones: table)
        #expect(seven.bands.count == 7)
        #expect(Array(seven.bands.prefix(5)).map(\.tone) == bands.bands.map(\.tone))
        // The sixth band starts the tones again, lightest first.
        #expect(seven.bands[5].tone == bands.bands[0].tone)
        #expect(seven.bands.map(\.offset) == seven.bands.map(\.offset).sorted())
        #expect(bands.withBandCount(5, tones: table) == bands)
        #expect(bands.withBandCount(0, tones: table).bands.count == 1)

        let rings = RingsParams.makeDefault(tones: table)
        let more = rings.withRingCount(6, tones: table)
        #expect(more.rings.count == 6 && more.rings[5].tone == rings.rings[0].tone)
        #expect(rings.withRingCount(1, tones: table).rings.count == 2)
        #expect(rings.withRingCount(rings.rings.count, tones: table) == rings)
    }
}

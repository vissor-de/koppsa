import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K1: tone slots (doc 10, 3.2, 3.5 and 5.3).
@Suite struct ToneRefTests {
    static func table(_ recipe: WallpaperRecipe? = nil, palette: Palette? = WP.palette) throws -> ToneTable {
        try ToneTable(recipe: recipe ?? WP.linear(), palette: palette)
    }

    static func close(_ a: OKLab, _ b: OKLab, _ tolerance: Double = 1e-6) -> Bool { a.distance(to: b) < tolerance }

    @Test func resolvesThePaletteTone() throws {
        let t = try Self.table()
        for tone in WP.palette.tones {
            let r = t.resolve(ToneRef(tone))
            #expect(Self.close(r.lab, OKLCH(tone.color.lab).mapped(to: .sRGB).lab))
            #expect(r.alpha == 1)
        }
    }

    @Test func mixesThenAdjusts() throws {
        let t = try Self.table()
        let snow = WP.tone("Snow"), night = WP.tone("Night")
        var ref = ToneRef(snow)
        ref.mix = .init(night, amount: 0.5)
        let mixed = t.resolve(ref).lab
        #expect(abs(mixed.L - (snow.color.lab.L + night.color.lab.L) / 2) < 1e-6)

        ref.lightnessShift = 0.1
        #expect(abs(t.resolve(ref).lab.L - (mixed.L + 0.1)) < 1e-3)
        ref.chromaScale = 0
        let grey = t.resolve(ref).lab
        #expect(abs(grey.a) < 1e-6 && abs(grey.b) < 1e-6)
        ref.opacity = 0.5
        #expect(t.resolve(ref).alpha == 0.5)
        #expect(ref.isAdjusted)
        #expect(!ToneRef(snow).isAdjusted)
    }

    static func nearestByLightness(to tone: Tone, among palette: Palette, excluding: UUID) -> Tone {
        palette.tones.filter { $0.id != excluding }.min { abs($0.color.L - tone.color.L) < abs($1.color.L - tone.color.L) }!
    }

    @Test func aRemovedToneFallsBackByLightness() throws {
        let reed = WP.tone("Reed")
        var edited = WP.palette
        edited.tones.removeAll { $0.id == reed.id }
        let expected = Self.nearestByLightness(to: reed, among: WP.palette, excluding: reed.id)
        let r = try Self.table(palette: edited).resolve(ToneRef(reed))
        #expect(Self.close(r.lab, OKLCH(expected.color.lab).mapped(to: .sRGB).lab))
    }

    @Test func aDisabledToneFallsBackByLightness() throws {
        let fuji = WP.tone("Fuji")
        var recipe = try WP.linear()
        recipe.set(\.tones, ToneSettings(entries: WP.palette.tones.map { .init(tone: $0.id, enabled: $0.id != fuji.id) }))
        let expected = Self.nearestByLightness(to: fuji, among: WP.palette, excluding: fuji.id)
        let r = try Self.table(recipe).resolve(ToneRef(fuji))
        #expect(Self.close(r.lab, OKLCH(expected.color.lab).mapped(to: .sRGB).lab))
        // The table keeps the user's order and every tone.
        #expect(try Self.table(recipe).entries.count == 5)
    }

    static var editedPalette: Palette {
        var p = WP.palette
        // Safe: a fixture hex.
        p.tones[1].color = OKLCH(hex: "#2fa84f")!
        return p
    }

    @Test func frozenIgnoresPaletteEdits() throws {
        var recipe = try WP.linear()
        recipe.set(\.frozen, FrozenTone.freeze(WP.palette))
        let before = try WP.render(recipe, 160, 100)
        #expect(try WP.render(recipe, palette: Self.editedPalette, 160, 100) == before)
        // A deleted palette: frozen colours still render; a following recipe cannot.
        #expect(try WP.render(recipe, palette: nil, 160, 100) == before)
        #expect(throws: WallpaperError.paletteMissing) { try WP.render(try WP.linear(), palette: nil, 160, 100) }
    }

    @Test func followingRecipesTrackPaletteEdits() throws {
        let recipe = try WP.linear()
        #expect(try WP.render(recipe, palette: Self.editedPalette, 160, 100) != WP.render(recipe, 160, 100))
    }
}

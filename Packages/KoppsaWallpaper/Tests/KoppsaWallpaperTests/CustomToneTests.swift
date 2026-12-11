import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// Schema 2 tone slots (doc 10 3 and 3.2): wider shifts with a hue shift that still follow the palette, and custom
/// colours that never do.
@Suite struct CustomToneTests {
    static let teal = OKLCH(L: 0.62, C: 0.13, h: 190)

    /// Linear on Fuji dawn with stop 1 custom (teal, 80% opaque) and stop 2 shifted.
    static func recipe() throws -> WallpaperRecipe {
        try WP.linear {
            $0.stops[1].tone = $0.stops[1].tone.customised(teal)
            $0.stops[1].tone.opacity = 0.8
            $0.stops[2].tone.hueShift = 40
            $0.stops[2].tone.lightnessShift = 0.3
        }
    }

    static func custom(_ r: WallpaperRecipe) -> [ToneRef] { r.formParams.toneRefs.filter(\.isCustom) }

    // MARK: Migration and ranges

    @Test func schemaOneFilesReadAsTheyWere() throws {
        var linear = try WP.linear {
            $0.stops[0].tone.lightnessShift = -0.12
            $0.stops[0].tone.chromaScale = 1.4
            $0.stops[0].tone.opacity = 0.7
            $0.stops[1].tone.mix = .init(WP.tone("Night"), amount: 0.3)
        }
        linear.set(\.finish, WP.fullFinish)
        var object = try RecipeTests.json(linear)
        object["schema"] = 1
        var params = (object["formParams"] as! [String: Any])["linear"] as! [String: Any]
        var stops = params["stops"] as! [[String: Any]]
        for i in stops.indices {
            var tone = stops[i]["tone"] as! [String: Any]
            tone["hueShift"] = nil
            tone["custom"] = nil
            stops[i]["tone"] = tone
        }
        params["stops"] = stops
        object["formParams"] = ["linear": params]
        let read = try RecipeTests.decode(object)
        #expect(read.schema == WallpaperRecipe.currentSchema && WallpaperRecipe.currentSchema == 3)
        #expect(read.formParams == linear.formParams, "every value kept")
        #expect(read.formParams.toneRefs.allSatisfy { $0.hueShift == 0 && $0.custom == nil })
        // Written back as the current schema, with the new fields.
        let again = try RecipeTests.json(read)
        #expect(again["schema"] as? Int == 3)
        let tone = ((again["formParams"] as! [String: Any])["linear"] as! [String: Any])["stops"] as! [[String: Any]]
        #expect((tone[0]["tone"] as! [String: Any])["hueShift"] as? Double == 0)
        // Custom colours round-trip.
        let r = try Self.recipe()
        #expect(try JSONDecoder().decode(WallpaperRecipe.self, from: JSONEncoder().encode(r)) == r)
    }

    @Test func newRangesAndClamping() {
        #expect(WallpaperRange.lightnessShift == -0.4...0.4)
        #expect(WallpaperRange.chromaScale == 0...3)
        #expect(WallpaperRange.hueShift == -180...180)
        let id = UUID()
        let wild = ToneRef(tone: id, lightness: 0.5, lightnessShift: 0.9, chromaScale: 5, hueShift: 500, opacity: 2,
                           custom: OKLCH(L: 1.4, C: 0.9, h: 400)).validated()
        #expect(wild.lightnessShift == 0.4 && wild.chromaScale == 3 && wild.hueShift == 180 && wild.opacity == 1)
        #expect(wild.custom == OKLCH(L: 1, C: 0.4, h: 40))
        let low = ToneRef(tone: id, lightness: 0.5, lightnessShift: -0.9, chromaScale: -1, hueShift: -500,
                          custom: OKLCH(L: -1, C: -1, h: -30)).validated()
        #expect(low.lightnessShift == -0.4 && low.chromaScale == 0 && low.hueShift == -180)
        #expect(low.custom == OKLCH(L: 0, C: 0, h: 330))
        let nan = ToneRef(tone: id, lightness: 0.5, hueShift: .nan, custom: OKLCH(L: .nan, C: .nan, h: .nan)).validated()
        #expect(nan.hueShift == 0 && nan.custom == OKLCH(L: 0.5, C: 0, h: 0))
        // Inside the ranges, values are kept.
        let inside = ToneRef(tone: id, lightness: 0.5, lightnessShift: 0.35, chromaScale: 2.5, hueShift: -150).validated()
        #expect(inside.lightnessShift == 0.35 && inside.chromaScale == 2.5 && inside.hueShift == -150)
    }

    @Test func marksReadApart() {
        let base = ToneRef(WP.tone("Night"))
        #expect(!base.isAdjusted && !base.isCustom)
        var hue = base
        hue.hueShift = 10
        #expect(hue.isAdjusted)
        let custom = hue.customised(Self.teal)
        #expect(custom.isCustom && !custom.isAdjusted)
    }

    // MARK: Hue shift and gamut mapping

    @Test func theHueShiftTurnsAroundTheTonesOwnHue() throws {
        let table = ToneTable(palette: WP.palette)
        let tone = try #require(table.usable.max { OKLCH($0.lab).C < OKLCH($1.lab).C })
        var ref = ToneRef(tone: tone.id, lightness: tone.lab.L)
        let own = OKLCH(tone.lab)
        for shift in [-180.0, -90, 45, 120, 180] {
            ref.hueShift = shift
            let h = table.unmapped(ref).h
            var expected = (own.h + shift).truncatingRemainder(dividingBy: 360)
            if expected < 0 { expected += 360 }
            #expect(abs(h - expected) < 1e-9, "\(shift)")
            #expect(abs(table.unmapped(ref).C - own.C) < 1e-9 && abs(table.unmapped(ref).L - own.L) < 1e-9)
        }
        #expect(table.canShiftHue(ref))
        // A near-neutral tone: no hue to shift.
        let grey = try FrozenTones.palette([OKLCH(L: 0.5, C: 0.01, h: 80), OKLCH(L: 0.3, C: 0.15, h: 20)])
        let greyTable = ToneTable(palette: grey)
        let g = ToneRef(tone: grey.tones[0].id, lightness: 0.5)
        #expect(!greyTable.canShiftHue(g) && greyTable.canShiftHue(ToneRef(tone: grey.tones[1].id, lightness: 0.3)))
        #expect(ToneTable.hueShiftMinChroma == 0.02)
        // Mixed half way to the chromatic tone, it has hue again.
        var mixed = g
        mixed.mix = .init(grey.tones[1], amount: 0.5)
        #expect(greyTable.canShiftHue(mixed))
    }

    @Test func shiftedColoursAreGamutMapped() throws {
        let table = ToneTable(palette: WP.palette)
        for entry in table.usable {
            for (l, c, h) in [(0.4, 3.0, 0.0), (-0.4, 3.0, 120), (0.3, 2.0, -90), (0, 3, 180)] {
                let ref = ToneRef(tone: entry.id, lightness: entry.lab.L, lightnessShift: l, chromaScale: c, hueShift: h)
                let resolved = table.resolve(ref)
                #expect(OKLCH(resolved.lab).isInGamut(.sRGB), "\(entry.name ?? "") \(l) \(c) \(h)")
                // The engine's mapping, as palette tones get.
                #expect(resolved.lab == table.unmapped(ref).mapped(to: .sRGB).lab)
            }
        }
        // A P3 table keeps what sRGB would clip.
        let vivid = ToneRef(tone: UUID(), lightness: 0.6, custom: OKLCH(L: 0.65, C: 0.28, h: 145))
        #expect(!table.unmapped(vivid).isInGamut(.sRGB))
        #expect(OKLCH(table.mapped(to: .displayP3).resolve(vivid).lab).isInGamut(.displayP3))
        #expect(OKLCH(table.resolve(vivid).lab).isInGamut(.sRGB))
    }

    // MARK: Custom slots never follow the palette

    @Test func customSlotsStayOnEveryPalettePath() throws {
        let r = try Self.recipe()
        let teal = Self.teal.mapped(to: .sRGB).lab
        func resolvedCustom(_ r: WallpaperRecipe, palette: Palette?) throws -> ResolvedTone {
            let table = try ToneTable(recipe: r, palette: palette)
            return table.resolve(try #require(Self.custom(r).first))
        }
        #expect(try resolvedCustom(r, palette: WP.palette) == ResolvedTone(lab: teal, alpha: 0.8))

        // Palette change: palette slots map to the new palette, the custom one is untouched.
        let dusk = try EditingTests.dusk()
        let swapped = r.onPalette(dusk, id: dusk.id, roles: Roles.automatic(for: dusk), from: WP.palette,
                                  roles: Roles.automatic(for: WP.palette))
        #expect(Self.custom(swapped) == Self.custom(r))
        let duskIDs = Set(dusk.tones.map(\.id))
        #expect(swapped.formParams.toneRefs.filter { !$0.isCustom }.allSatisfy { duskIDs.contains($0.tone) })
        #expect(try resolvedCustom(swapped, palette: dusk) == ResolvedTone(lab: teal, alpha: 0.8))

        // Palette edits (another palette under the same ids), freeze and unfreeze, a deleted palette (frozen).
        var edited = WP.palette
        edited = try Palette(id: edited.id, name: edited.name, tones: edited.tones.map { t in
            var t = t
            t.color = OKLCH(L: t.color.L * 0.8, C: t.color.C, h: t.color.h + 30)
            return t
        }, source: .manual)
        let palette = try ToneTable(recipe: r, palette: WP.palette)
        let other = try ToneTable(recipe: r, palette: edited)
        let stop0 = r.formParams.toneRefs[0]
        #expect(palette.resolve(stop0) != other.resolve(stop0), "palette slots follow edits")
        #expect(try resolvedCustom(r, palette: edited) == ResolvedTone(lab: teal, alpha: 0.8))
        var frozen = r
        frozen.set(\.frozen, FrozenTone.freeze(edited))
        #expect(try resolvedCustom(frozen, palette: nil) == ResolvedTone(lab: teal, alpha: 0.8))
        var thawed = frozen
        thawed.set(\.frozen, nil)
        #expect(Self.custom(thawed) == Self.custom(r))

        // Tone on/off and weights.
        var settings = r
        settings.set(\.tones, ToneSettings(entries: WP.palette.tones.enumerated().map { i, t in
            ToneSettings.Entry(tone: t.id, enabled: i == 0, weight: 3)
        }))
        #expect(try resolvedCustom(settings, palette: WP.palette) == ResolvedTone(lab: teal, alpha: 0.8))
        #expect(Self.custom(settings) == Self.custom(r))

        // Shuffle tones: palette slots trade, the custom one keeps its place.
        for seed: UInt64 in [1, 2, 3, 42] {
            let shuffled = r.shuffledTones(seed: seed)
            #expect(shuffled.formParams.toneRefs[1] == r.formParams.toneRefs[1], "seed \(seed)")
        }
        #expect(r.shuffledTones(seed: 7).formParams.toneRefs != r.formParams.toneRefs)
    }

    @Test func describeItAndTheSequenceKeepCustomSlots() throws {
        let r = try Self.recipe()
        let custom = r.formParams.toneRefs[1]
        // Describe it puts a tone at stop 1 by swapping: the custom slot stays, and the swap elsewhere skips it.
        let night = WP.tone("Night")
        let target = IntentTone(id: night.id, name: "Night", lightness: night.color.L)
        let at = IntentMapper.swapping(.stop(1), to: target, in: r.formParams)
        #expect(at == r.formParams)
        let elsewhere = IntentMapper.swapping(.stop(0), to: target, in: r.formParams)
        #expect(elsewhere.toneRefs[1] == custom)
        // Apply a whole intent: still there.
        var intent = WallpaperIntent()
        intent.contrast = 0.8
        let applied = try IntentMapper.apply(intent, to: r, palette: WP.palette, aspect: 16 / 10)
        #expect(applied.formParams.toneRefs.contains(custom))
        // Reset form (a new default of the same form) clears it.
        let reset = try r.resettingForm(palette: WP.palette)
        #expect(Self.custom(reset).isEmpty)
    }

    @Test func backToPaletteToneIsTheNearest() throws {
        let table = ToneTable(palette: WP.palette)
        for entry in table.usable {
            // A colour a little off each tone comes back to that tone, with no adjustments.
            var lch = OKLCH(entry.lab)
            lch.L += 0.01
            let back = try #require(ToneRef.nearest(to: lch.lab, in: table))
            #expect(back == ToneRef(tone: entry.id, lightness: entry.lab.L))
            #expect(!back.isAdjusted && !back.isCustom)
        }
        // Distance in OKLab: a mid grey goes to whichever tone is closest overall.
        let grey = OKLCH(L: 0.5, C: 0, h: 0).lab
        func d(_ x: OKLab) -> Double { pow(x.L - grey.L, 2) + pow(x.a - grey.a, 2) + pow(x.b - grey.b, 2) }
        let best = try #require(table.usable.min { d($0.lab) < d($1.lab) })
        #expect(ToneRef.nearest(to: grey, in: table)?.tone == best.id)
    }

    // MARK: Rendering

    @Test func customSlotsRenderTheSameAtEverySize() throws {
        var r = try WP.radial()
        r.formParams = r.formParams.mappingTones { $0.customised(OKLCH(L: 0.7, C: 0.12, h: 30)) }
        // Same bytes twice.
        #expect(try WP.render(r, 640, 400) == WP.render(r, 640, 400))
        // The same picture at two sizes: the centres match, and the custom colour is the one drawn.
        let small = try WP.render(r, 320, 200), large = try WP.render(r, 1280, 800)
        #expect(Pixels.diff(small[160, 100], large[640, 400]) <= 2)
        let drawn = small.oklch(x: 160, y: 100)
        #expect(abs(drawn.L - 0.7) < 0.02 && abs(drawn.C - 0.12) < 0.02)
        // With a palette missing, a frozen copy still draws it.
        var frozen = r
        frozen.set(\.frozen, FrozenTone.freeze(WP.palette))
        #expect(try WP.render(frozen, palette: nil, 320, 200) == small)
    }
}

/// A palette from plain colours, for tone tests.
enum FrozenTones {
    static func palette(_ colours: [OKLCH]) throws -> Palette {
        let tones = colours.enumerated().map { i, c in
            Tone(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000c\(i)")!, color: c, name: "T\(i)", weight: 1,
                 salience: 0, role: nil, locked: false, origin: .manual)
        }
        return try Palette(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000d0")!, name: "Test", tones: tones,
                           source: .manual)
    }
}

import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// Schema 3 (doc 10 3): a form switch never changes the palette; each form keeps its own state; a form opened for
/// the first time takes the current form's colours in order.
@Suite struct FormStateTests {
    static let teal = OKLCH(L: 0.62, C: 0.13, h: 190)

    /// The default Mesh on Fuji dawn with edited colours: a Mix on point 0, a hue shift on point 5, point 10 custom.
    static func editedMesh() throws -> WallpaperRecipe {
        var r = try WP.mesh {
            $0.points[0].tone.mix = .init(WP.tone("Night"), amount: 0.4)
            $0.points[5].tone.hueShift = 30
            $0.points[5].tone.lightnessShift = 0.1
            $0.points[10].tone = $0.points[10].tone.customised(teal)
        }
        r.name = "Edited mesh"
        r.finish.grainAmount = 0.2
        return r
    }

    static func sequence(_ r: WallpaperRecipe) throws -> [ColourSlot] {
        r.colourSequence(tones: try ToneTable(recipe: r, palette: WP.palette))
    }

    static func stops(_ r: WallpaperRecipe) -> [GradientStop] { r.formParams.stops }

    // MARK: The palette link

    @Test func thePaletteLinkNeverChangesOnAnyFormSwitchPath() throws {
        let r = try Self.editedMesh()
        // Even a caller handing over another palette (a sample, the first library palette) cannot move the link.
        let other = try EditingTests.dusk()
        for palette in [WP.palette, other] {
            for form in WallpaperForm.allCases {
                let s = try r.switchingForm(to: form, palette: palette, aspect: 16 / 10)
                #expect(s.paletteID == r.paletteID && s.frozen == r.frozen && s.tones == r.tones)
                #expect(try s.switchingForm(to: .mesh, palette: palette).paletteID == r.paletteID)
                #expect(try s.resettingForm(palette: palette).paletteID == r.paletteID)
                var intent = WallpaperIntent()
                intent.form = form
                intent.grain = 0.1
                #expect(try IntentMapper.apply(intent, to: r, palette: palette, aspect: 16 / 10).paletteID == r.paletteID)
            }
        }
        // Frozen: the frozen colours stay and the link with them.
        var frozen = r
        frozen.frozen = FrozenTone.freeze(WP.palette)
        let s = try frozen.switchingForm(to: .radial, palette: WP.palette)
        #expect(s.frozen == frozen.frozen && s.paletteID == r.paletteID)
    }

    // MARK: Each form keeps its own state

    @Test func meshToRadialKeepsTheColoursAndBackBringsMeshBackExactly() throws {
        let mesh = try Self.editedMesh()
        let seq = try Self.sequence(mesh)
        let radial = try mesh.switchingForm(to: .radial, palette: WP.palette)
        let stops = Self.stops(radial)
        // One stop per slot of the Mesh's sequence, in order, evenly spread.
        #expect(stops.map(\.tone) == seq.map(\.tone))
        #expect(stops.map(\.position) == stops.indices.map { Double($0) / Double(stops.count - 1) })
        #expect(stops.contains { $0.tone.mix?.amount == 0.4 })
        #expect(stops.contains { $0.tone.hueShift == 30 && $0.tone.lightnessShift == 0.1 })
        #expect(stops.contains { $0.tone.custom == RecipeRound.custom(Self.teal) })
        // Radial's own default geometry.
        let d = try WallpaperRecipe.makeDefault(form: .radial, palette: WP.palette, seed: 42)
        guard case .radial(let a) = radial.formParams, case .radial(let b) = d.formParams else { Issue.record(); return }
        #expect(a.center == b.center && a.radius == b.radius)
        // Back to Mesh: as it was.
        let back = try radial.switchingForm(to: .mesh, palette: WP.palette)
        #expect(back.formParams == mesh.formParams && back.seed == mesh.seed)
        #expect(back.savedForms.map(\.form) == [.radial])
        // And Radial again: as it was left.
        #expect(try back.switchingForm(to: .radial, palette: WP.palette).formParams == radial.formParams)
    }

    @Test func visitingAllElevenFormsAndBackLeavesEachAsItWas() throws {
        var r = try WP.linear {
            $0.stops[1].tone = $0.stops[1].tone.customised(Self.teal)
            $0.stops[2].tone.hueShift = -45
        }
        let first = r
        var seen: [WallpaperForm: FormParams] = [:]
        for form in WallpaperForm.allCases.dropFirst() {
            r = try r.switchingForm(to: form, palette: WP.palette, aspect: 16 / 10)
            // Shuffle each one, so its state is its own.
            r = r.shuffled(seed: UInt64(100 + WallpaperForm.order(form)))
            seen[form] = r.formParams
        }
        #expect(r.savedForms.count == 10)
        r = try r.switchingForm(to: .linear, palette: WP.palette)
        #expect(r.formParams == first.formParams && r.seed == first.seed)
        // A second round: every form exactly as left.
        for form in WallpaperForm.allCases.dropFirst() {
            r = try r.switchingForm(to: form, palette: WP.palette)
            #expect(r.formParams == seen[form], "\(form)")
        }
        // The file round-trips with every state.
        #expect(try JSONDecoder().decode(WallpaperRecipe.self, from: JSONEncoder().encode(r)) == r)
    }

    // MARK: First visits

    /// A Linear with `colours` stops, each a different custom colour (so every slot is its own), darkest last.
    static func linear(_ colours: Int) throws -> WallpaperRecipe {
        try WP.linear { p in
            let base = p.stops[0]
            p.stops = (0..<colours).map { i in
                var s = base
                s.position = colours > 1 ? Double(i) / Double(colours - 1) : 0
                s.tone = s.tone.customised(OKLCH(L: 0.9 - 0.5 * Double(i) / Double(max(colours, 2)), C: 0.1,
                                                 h: Double(i) * 23))
                return s
            }
        }
    }

    @Test func stopAndSequenceFormsTakeOneStopPerSlotInOrder() throws {
        let src = try Self.linear(4)
        let seq = try Self.sequence(src).map(\.tone)
        #expect(seq.count == 4)
        for form in [WallpaperForm.radial, .flow, .tiles] {
            let s = try src.switchingForm(to: form, palette: WP.palette)
            #expect(Self.stops(s).map(\.tone) == seq, "\(form)")
            #expect(Self.stops(s).map(\.position) == [0, 1.0 / 3, 2.0 / 3, 1], "\(form)")
        }
        // Conic: round the circle, evenly.
        let conic = try src.switchingForm(to: .conic, palette: WP.palette)
        #expect(Self.stops(conic).map(\.tone) == seq && Self.stops(conic).map(\.position) == [0, 0.25, 0.5, 0.75])
        // Tiles and Dots: the darkest slot is the ground; Dots' stops are the others.
        #expect(WP.tilesParams(try src.switchingForm(to: .tiles, palette: WP.palette)).ground == seq[3])
        let dots = WP.dotsParams(try src.switchingForm(to: .dots, palette: WP.palette))
        #expect(dots.ground == seq[3] && dots.stops.map(\.tone) == Array(seq.prefix(3)))
        // Bands bottom to top, rings inside out, stripes left to right.
        #expect(WP.bandsParams(try src.switchingForm(to: .bands, palette: WP.palette)).bands.map(\.tone) == seq)
        #expect(WP.ringsParams(try src.switchingForm(to: .rings, palette: WP.palette)).rings.map(\.tone) == seq)
        #expect(WP.stripesParams(try src.switchingForm(to: .stripes, palette: WP.palette)).stripes.map(\.tone) == seq)
        // Aurora: the darkest is the ground, the shapes draw from the rest.
        let aurora = WP.auroraParams(try src.switchingForm(to: .aurora, palette: WP.palette))
        #expect(aurora.ground == seq[3] && aurora.shapes.allSatisfy { seq.prefix(3).contains($0.tone) })
        #expect(aurora.shapes.count == 5)
        // Mesh: every point a slot of the sequence, in order along the diagonal.
        let mesh = WP.meshParams(try src.switchingForm(to: .mesh, palette: WP.palette))
        #expect(mesh.points[0].tone == seq[0] && mesh.points[15].tone == seq[3])
        #expect(Set(mesh.points.map(\.tone)) == Set(seq))
    }

    @Test func countsAreClampedToEachForm() throws {
        // One slot: below every minimum, repeated from the start.
        let one = try WP.linear { p in
            let t = p.stops[0].tone
            for i in p.stops.indices { p.stops[i].tone = t }
        }
        #expect(try Self.sequence(one).count == 1)
        let slot = try Self.sequence(one)[0].tone
        #expect(Self.stops(try one.switchingForm(to: .radial, palette: WP.palette)).map(\.tone) == [slot, slot])
        #expect(WP.ringsParams(try one.switchingForm(to: .rings, palette: WP.palette)).rings.map(\.tone) == [slot, slot])
        #expect(WP.stripesParams(try one.switchingForm(to: .stripes, palette: WP.palette)).stripes.count == 2)
        #expect(WP.bandsParams(try one.switchingForm(to: .bands, palette: WP.palette)).bands.map(\.tone) == [slot])
        // Twenty slots on a 6 x 6 mesh: past the most, the first ones kept.
        let many = try WP.mesh { p in
            p = p.resized(columns: 6, rows: 6, tones: ToneTable(palette: WP.palette), seed: 42)
            for i in p.points.indices {
                p.points[i].tone = ToneRef(WP.tone("Night")).customised(OKLCH(L: 0.3 + 0.03 * Double(i % 20), C: 0.1, h: Double(i % 20) * 17))
            }
        }
        let seq = try Self.sequence(many).map(\.tone)
        #expect(seq.count == 20, "\(seq.count) slots from \(WP.meshParams(many).points.count) points")
        #expect(Self.stops(try many.switchingForm(to: .linear, palette: WP.palette)).map(\.tone) == Array(seq.prefix(16)))
        #expect(WP.bandsParams(try many.switchingForm(to: .bands, palette: WP.palette)).bands.map(\.tone) == Array(seq.prefix(16)))
        #expect(WP.ringsParams(try many.switchingForm(to: .rings, palette: WP.palette)).rings.map(\.tone) == seq)
        #expect(WP.stripesParams(try many.switchingForm(to: .stripes, palette: WP.palette)).stripes.map(\.tone) == seq)
    }

    @Test func sharesAndToneWeightsSetMeshCountsAndAuroraDraws() throws {
        // Four stripes, three of them the same slot: shares 3/4 and 1/4.
        var src = try WP.stripes { p in
            let a = p.stripes[0].tone, b = p.stripes[1].tone
            p.stripes = [a, a, b, a].map { Stripe(tone: $0) }
        }
        let seq = try Self.sequence(src)
        #expect(seq.map(\.share) == [0.75, 0.25])
        var mesh = WP.meshParams(try src.switchingForm(to: .mesh, palette: WP.palette))
        #expect(mesh.points.filter { $0.tone == seq[0].tone }.count == 12)
        #expect(mesh.points.filter { $0.tone == seq[1].tone }.count == 4)
        // The second tone weighted 2 and the first 0.5 (the shared tone weights): 3/8 against 2/8.
        src.tones = ToneSettings(entries: [.init(tone: seq[0].tone.tone, enabled: true, weight: 0.5),
                                           .init(tone: seq[1].tone.tone, enabled: true, weight: 2)])
        mesh = WP.meshParams(try src.switchingForm(to: .mesh, palette: WP.palette))
        let n0 = mesh.points.filter { $0.tone == seq[0].tone }.count
        #expect(n0 == MeshParams.apportion(16, [0.375, 0.5])[0])
        #expect(n0 < 12)
        // Aurora: the ground is the darker slot, the shapes the other.
        let aurora = WP.auroraParams(try src.switchingForm(to: .aurora, palette: WP.palette))
        #expect(Set(aurora.shapes.map(\.tone)).count == 1 && aurora.ground != aurora.shapes[0].tone)
    }

    @Test func theSequenceIsInElementOrderWithoutDuplicates() throws {
        let r = try Self.editedMesh()
        let refs = WP.meshParams(r).points.map(\.tone)
        let seq = try Self.sequence(r)
        var expected: [ToneRef] = []
        for t in refs where !expected.contains(t) { expected.append(t) }
        #expect(seq.map(\.tone) == expected)
        #expect(abs(seq.map(\.share).reduce(0, +) - 1) < 1e-9)
        #expect(seq.map(\.share) == expected.map { t in Double(refs.filter { $0 == t }.count) / 16 })
    }

    // MARK: Palette, Reset form, migration, Describe it

    @Test func changingThePaletteMapsEverySavedForm() throws {
        let mesh = try Self.editedMesh()
        let visited = try mesh.switchingForm(to: .radial, palette: WP.palette).switchingForm(to: .bands, palette: WP.palette)
        #expect(visited.savedForms.map(\.form) == [.radial, .mesh])
        let dusk = try EditingTests.dusk()
        let s = visited.onPalette(dusk, id: dusk.id, roles: Roles.automatic(for: dusk), from: WP.palette,
                                  roles: Roles.automatic(for: WP.palette))
        let ids = Set(dusk.tones.map(\.id))
        for state in s.savedForms + [FormState(formParams: s.formParams, seed: s.seed)] {
            let refs = state.formParams.toneRefs
            #expect(refs.filter { !$0.isCustom }.allSatisfy { ids.contains($0.tone) && ($0.mix.map { ids.contains($0.tone) } ?? true) },
                    "\(state.form)")
        }
        // Custom colours stay as they are, in the saved Mesh too.
        let savedMesh = try #require(s.state(of: .mesh))
        #expect(savedMesh.formParams.toneRefs.filter(\.isCustom) == mesh.formParams.toneRefs.filter(\.isCustom))
        // Structure kept.
        #expect(s.savedForms.map(\.form) == [.radial, .mesh])
    }

    @Test func resetFormResetsOnlyTheCurrentForm() throws {
        let radial = try Self.editedMesh().switchingForm(to: .radial, palette: WP.palette)
        let reset = try radial.resettingForm(palette: WP.palette)
        let d = try WallpaperRecipe.makeDefault(form: .radial, palette: WP.palette, seed: 42)
        #expect(reset.formParams == d.formParams)
        #expect(reset.savedForms == radial.savedForms)
        #expect(try reset.switchingForm(to: .mesh, palette: WP.palette).formParams == (try Self.editedMesh()).formParams)
    }

    @Test func aSchemaTwoFileBecomesItsCurrentFormsState() throws {
        let mesh = try Self.editedMesh()
        var object = try RecipeTests.json(mesh)
        object["schema"] = 2
        object["savedForms"] = nil
        let read = try RecipeTests.decode(object)
        #expect(read.schema == 3 && read.savedForms.isEmpty)
        #expect(read.formParams == mesh.formParams && read.seed == mesh.seed && read.state(of: .mesh) != nil)
        #expect(read.state(of: .radial) == nil)
        let again = try RecipeTests.json(read)
        #expect(again["schema"] as? Int == 3 && (again["savedForms"] as? [Any])?.isEmpty == true)
        // Then switching works as for any wallpaper.
        let back = try read.switchingForm(to: .linear, palette: WP.palette).switchingForm(to: .mesh, palette: WP.palette)
        #expect(back.formParams == mesh.formParams)
    }

    @Test func describeItStartsFromAVisitedFormOrInherits() throws {
        let mesh = try Self.editedMesh()
        var intent = WallpaperIntent()
        intent.form = .radial
        intent.grain = 0.3
        // Unvisited: the inherited Radial, then the change.
        let first = try IntentMapper.apply(intent, to: mesh, palette: WP.palette, aspect: 16 / 10)
        #expect(Self.stops(first).map(\.tone) == (try Self.sequence(mesh)).map(\.tone))
        #expect(first.finish.grainAmount == 0.3)
        // Visited: Radial as it was left (shuffled here), then the change.
        let left = try mesh.switchingForm(to: .radial, palette: WP.palette).shuffled(seed: 7)
            .switchingForm(to: .mesh, palette: WP.palette)
        let second = try IntentMapper.apply(intent, to: left, palette: WP.palette, aspect: 16 / 10)
        let saved = try #require(left.state(of: .radial))
        #expect(second.formParams == saved.formParams && second.seed == 7)
        #expect(second.state(of: .mesh)?.formParams == mesh.formParams)
    }
}

/// A custom colour as `ToneRef.validated()` stores it.
enum RecipeRound {
    static func custom(_ c: OKLCH) -> OKLCH { ToneRef(tone: UUID(), lightness: 0.5).customised(c).custom! }
}

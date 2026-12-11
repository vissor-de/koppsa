import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// Audit 1, S1 and S2: no file content crashes a wallpaper. A form below its fewest elements is repaired from the
/// wallpaper's own colours when the recipe is validated (as decoding always does); the renderer and the drawing
/// helpers never trap on what they are given. The cases that trapped before run in a child process
/// (`processExitsWith`), so a regression fails one test instead of taking down the run.
@Suite struct AuditRepairTests {
    static let palette = Fixtures.fujiDawn

    static func recipe(_ form: WallpaperForm) throws -> WallpaperRecipe {
        try WallpaperRecipe.makeDefault(form: form, palette: palette, seed: 42)
    }

    /// The recipe as a file holds it, with the current form's `key` set to `value`, read back (decoding validates).
    static func decoded(_ form: WallpaperForm, _ key: String, _ value: Any) throws -> WallpaperRecipe {
        let data = try JSONEncoder().encode(try recipe(form))
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var params = try #require(json["formParams"] as? [String: Any])
        var inner = try #require(params[form.rawValue] as? [String: Any])
        inner[key] = value
        params[form.rawValue] = inner
        json["formParams"] = params
        return try JSONDecoder().decode(WallpaperRecipe.self, from: try JSONSerialization.data(withJSONObject: json))
    }

    // MARK: S1: Mesh with no points

    @Test func aMeshFileWithNoPointsIsRepairedToTheFullGridFromItsColours() throws {
        let original = try Self.recipe(.mesh)
        guard case .mesh(let before) = original.formParams else { Issue.record("not a mesh"); return }
        let r = try Self.decoded(.mesh, "points", [Any]())
        guard case .mesh(let m) = r.formParams else { Issue.record("not a mesh"); return }
        #expect(m.points.count == m.columns * m.rows)
        // Every other field kept.
        #expect(m.columns == before.columns && m.rows == before.rows && m.warp == before.warp
                && m.smoothness == before.smoothness && m.frame == before.frame)
        // Nothing left to take colours from in the form itself: the saved forms, then frozen tones, then grey.
        #expect(Set(m.points.map(\.tone)) == [WallpaperRecipe.repairGrey])
        // Validation is idempotent.
        #expect(r.validated() == r)
    }

    @Test func aRepairedMeshDrawsAndAnUnvalidatedOneFailsCleanly() async throws {
        let r = try Self.decoded(.mesh, "points", [Any]())
        let image = try await WallpaperRenderer.shared().render(recipe: r, palette: Self.palette,
                                                                size: WallpaperSize(width: 64, height: 40))
        #expect(image.width == 64)
        // Built in code without validation: the renderer validates (so repairs) what it is given.
        var raw = try Self.recipe(.mesh)
        guard case .mesh(var m) = raw.formParams else { return }
        m.points = []
        raw.formParams = .mesh(m)
        let drawn = try await WallpaperRenderer.shared().render(recipe: raw, palette: Self.palette,
                                                                size: WallpaperSize(width: 64, height: 40))
        #expect(drawn.height == 40)
    }

    @Test func s1DidCrashAndNowExitsCleanly() async {
        await #expect(processExitsWith: .success) {
            let data = try! JSONEncoder().encode(try! WallpaperRecipe.makeDefault(form: .mesh, palette: Fixtures.fujiDawn, seed: 42))
            var text = String(decoding: data, as: UTF8.self)
            text = text.replacingOccurrences(of: #""points":\[.*?\],"rows""#, with: #""points":[],"rows""#,
                                             options: .regularExpression)
            let r = try! JSONDecoder().decode(WallpaperRecipe.self, from: Data(text.utf8))
            guard case .mesh(let m) = r.formParams else { exit(2) }
            _ = MeshGeometry.triangles(m, seed: r.seed)
        }
    }

    // MARK: S2: Tiles with no stops

    @Test func aTilesFileWithNoStopsIsRepairedAndNeverTraps() throws {
        let r = try Self.decoded(.tiles, "stops", [Any]())
        guard case .tiles(let p) = r.formParams else { Issue.record("not tiles"); return }
        #expect(p.stops.count >= FormParams.minimumStops)
        // The ground and the shares are the wallpaper's colours, so the stops come from them.
        #expect(Set(p.stops.map(\.tone)).isSubset(of: Set(p.shares.map(\.tone) + [p.ground])))
        // The colour sequence and the drawing helpers work on it.
        let table = try ToneTable(recipe: r, palette: Self.palette)
        #expect(!r.colourSequence(tones: table).isEmpty)
        // No stops at all draws the fallback instead of trapping.
        #expect(TilesParams.snapped([], t: 0.5, threshold: 0.5, or: p.ground) == p.ground)
    }

    @Test func s2DidCrashAndNowExitsCleanly() async {
        await #expect(processExitsWith: .success) {
            var r = try! WallpaperRecipe.makeDefault(form: .tiles, palette: Fixtures.fujiDawn, seed: 42)
            guard case .tiles(var p) = r.formParams else { exit(2) }
            p.pattern = .gradient
            p.stops = []
            r.formParams = .tiles(p)            // unvalidated: the editor's first frame used to reach fatalError
            let table = try! ToneTable(recipe: r, palette: Fixtures.fujiDawn)
            _ = r.colourSequence(tones: table)
        }
    }

    // MARK: The sweep: every collection with a fewest

    @Test(arguments: [WallpaperForm.linear, .radial, .conic, .flow, .dots, .tiles])
    func stopFormsBelowTwoStopsAreRepaired(_ form: WallpaperForm) throws {
        let none = try Self.decoded(form, "stops", [Any]())
        #expect(none.formParams.stops.count >= 2, "\(form) with no stops")
        // A lone stop is doubled at the far end, same tone.
        let full = try Self.recipe(form)
        let first = try #require(full.formParams.stops.first)
        let encoded = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(first))
        let lone = try Self.decoded(form, "stops", [encoded])
        #expect(lone.formParams.stops.count == 2 && Set(lone.formParams.stops.map(\.tone)) == [first.tone], "\(form)")
    }

    @Test func sequencesBelowTheirFewestAreRepairedFromTheWallpapersColours() throws {
        // Aurora: under 3 shapes, filled to 3; the ground kept.
        let aurora = try Self.decoded(.aurora, "shapes", [Any]())
        guard case .aurora(let a) = aurora.formParams else { Issue.record("aurora"); return }
        #expect(a.shapes.count == AuroraParams.countRange.lowerBound)
        guard case .aurora(let a0) = try Self.recipe(.aurora).formParams else { return }
        #expect(a.ground == a0.ground && a.shapes.allSatisfy { $0.tone == a0.ground })
        // Bands: none become one per colour (at least 1).
        let bands = try Self.decoded(.bands, "bands", [Any]())
        guard case .bands(let b) = bands.formParams else { Issue.record("bands"); return }
        #expect(b.bands.count >= BandsParams.countRange.lowerBound)
        // Rings: none become at least 2.
        let rings = try Self.decoded(.rings, "rings", [Any]())
        guard case .rings(let g) = rings.formParams else { Issue.record("rings"); return }
        #expect(g.rings.count >= RingsParams.countRange.lowerBound)
        // Stripes: none, or one, become at least 2.
        let stripes = try Self.decoded(.stripes, "stripes", [Any]())
        guard case .stripes(let s) = stripes.formParams else { Issue.record("stripes"); return }
        #expect(s.stripes.count >= StripesParams.countRange.lowerBound)
        guard case .stripes(let s0) = try Self.recipe(.stripes).formParams else { return }
        let one = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(s0.stripes[0]))
        let lone = try Self.decoded(.stripes, "stripes", [one])
        guard case .stripes(let s1) = lone.formParams else { return }
        #expect(s1.stripes.count == 2 && s1.stripes[0] == s0.stripes[0].validated())
        // Flow pushes have no fewest; a push under 2 points is dropped, as before.
        let flow = try Self.decoded(.flow, "pushes", [["points": [["x": 0.5, "y": 0.5]], "radius": 0.08, "strength": 0.6]])
        guard case .flow(let f) = flow.formParams else { Issue.record("flow"); return }
        #expect(f.pushes.isEmpty)
    }

    @Test func colourlessSequencesUseTheOtherFormsColoursThenFrozenTonesThenGrey() throws {
        // A Linear with no stops, a saved Rings state with colours: the stops take the rings' colours.
        var r = try Self.recipe(.linear)
        guard case .rings(let rings) = try Self.recipe(.rings).formParams else { return }
        r.savedForms = [FormState(formParams: .rings(rings), seed: 1)]
        guard case .linear(var p) = r.formParams else { return }
        p.stops = []
        r.formParams = .linear(p)
        let fixed = r.validated()
        #expect(Set(fixed.formParams.stops.map(\.tone)).isSubset(of: Set(rings.rings.map(\.tone))))
        // Frozen tones next.
        var frozen = r
        frozen.savedForms = []
        let tone = Self.palette.tones[0]
        frozen.frozen = [FrozenTone(id: tone.id, color: tone.color)]
        #expect(frozen.validated().formParams.stops.allSatisfy { $0.tone.tone == tone.id })
        // Nothing at all: grey.
        frozen.frozen = nil
        #expect(frozen.validated().formParams.stops.allSatisfy { $0.tone == WallpaperRecipe.repairGrey })
    }

    @Test func savedFormStatesFromSchema3AreRepairedToo() throws {
        var r = try Self.recipe(.linear)
        guard case .mesh(var m) = try Self.recipe(.mesh).formParams,
              case .tiles(var t) = try Self.recipe(.tiles).formParams else { return }
        m.points = []
        t.stops = []
        r.savedForms = [FormState(formParams: .mesh(m), seed: 3), FormState(formParams: .tiles(t), seed: 4)]
        let data = try JSONEncoder().encode(r)
        let back = try JSONDecoder().decode(WallpaperRecipe.self, from: data)
        for state in back.savedForms {
            #expect(!state.formParams.needsRepair, "\(state.form)")
        }
        // The stops come from the current form's colours.
        let linearTones = Set(r.formParams.stops.map(\.tone))
        let tiles = try #require(back.savedForms.first { $0.form == .tiles })
        #expect(Set(tiles.formParams.stops.map(\.tone)).isSubset(of: linearTones.union(Set(t.shares.map(\.tone) + [t.ground]))))
    }
}

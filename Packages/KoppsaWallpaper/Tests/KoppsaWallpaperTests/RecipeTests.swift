import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K1: the recipe model (doc 10, 3, 4.1, 4.2 and 7.1).
@Suite struct RecipeTests {
    static func json(_ r: WallpaperRecipe) throws -> [String: Any] {
        // Safe: a recipe encodes as a JSON object.
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as! [String: Any]
    }

    static func decode(_ object: [String: Any]) throws -> WallpaperRecipe {
        try JSONDecoder().decode(WallpaperRecipe.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test func roundTrips() throws {
        var linear = try WP.linear {
            $0.repeatMode = .mirror
            $0.stops[1].tone.mix = .init(WP.tone("Night"), amount: 0.4)
            $0.stops[2].tone.lightnessShift = -0.1
            $0.stops[2].easing = .hard
        }
        linear.set(\.finish, WP.fullFinish)
        linear.set(\.frozen, FrozenTone.freeze(WP.palette))
        let radial = try WP.radial { $0.focalDistance = 0.5; $0.ellipseRatio = 2 }
        for r in [linear, radial] {
            let back = try JSONDecoder().decode(WallpaperRecipe.self, from: JSONEncoder().encode(r))
            #expect(back == r)
        }
        // Params are keyed by the form.
        #expect((try Self.json(radial)["formParams"] as? [String: Any])?.keys.first == "radial")
    }

    @Test func clampsOnDecodeAndOnSet() throws {
        var object = try Self.json(try WP.linear())
        var finish = object["finish"] as! [String: Any]
        finish["grainAmount"] = 4.0
        finish["blur"] = -3.0
        finish["falloff"] = -9.0
        finish["rotation"] = -30.0
        finish["zoom"] = 10.0
        object["finish"] = finish
        var params = (object["formParams"] as! [String: Any])["linear"] as! [String: Any]
        params["length"] = 7.0
        params["angle"] = 725.0
        var stops = params["stops"] as! [[String: Any]]
        stops[0]["position"] = 0.9
        stops[0]["midpoint"] = 0.0
        var tone = stops[0]["tone"] as! [String: Any]
        tone["chromaScale"] = 5.0
        tone["opacity"] = -1.0
        stops[0]["tone"] = tone
        params["stops"] = stops
        object["formParams"] = ["linear": params]

        let r = try Self.decode(object)
        #expect(r.finish.grainAmount == 1)
        #expect(r.finish.blur == 0)
        #expect(r.finish.falloff == -1)
        #expect(r.finish.rotation == 330)
        #expect(r.finish.zoom == 3)
        guard case .linear(let p) = r.formParams else { Issue.record("not linear"); return }
        #expect(p.length == 2)
        #expect(p.angle == 5)
        // The moved stop is sorted into place and clamped.
        #expect(p.stops.map(\.position) == [0.25, 0.5, 0.75, 0.9, 1])
        let moved = try #require(p.stops.first { $0.position == 0.9 })
        #expect(moved.midpoint == 0.1)
        #expect(moved.tone.chromaScale == 3)
        #expect(moved.tone.opacity == 0)

        var set = try WP.radial()
        set.set(\.finish.zoom, 0.1)
        set.set(\.finish.grainAmount, .nan)
        #expect(set.finish.zoom == 0.5)
        #expect(set.finish.grainAmount == 0)
    }

    @Test func formsThisBuildDoesNotRenderThrow() throws {
        var object = try Self.json(try WP.linear())
        let params = (object["formParams"] as! [String: Any])["linear"]!
        for name in ["glass", "noise"] {
            object["form"] = name
            object["formParams"] = [name: params]
            #expect(throws: WallpaperError.formNotAvailable(name)) { try Self.decode(object) }
        }
        object = try Self.json(try WP.linear())
        object["schema"] = 4
        #expect(throws: WallpaperError.newerSchema(4)) { try Self.decode(object) }
    }

    @Test func allElevenFormsInDocOrder() {
        #expect(WallpaperForm.allCases.map(\.rawValue) == ["linear", "radial", "conic", "mesh", "aurora", "bands",
                                                            "rings", "stripes", "tiles", "dots", "flow"])
        #expect(WallpaperForm.available == Set(WallpaperForm.allCases))
    }

    /// Doc 10, 4.1 (K4b): along the reference view's diagonal (about 122 degrees), 0.9 of its length, all tones in
    /// palette order, evenly spaced, Smooth.
    @Test func linearDefault() throws {
        let r = try WallpaperRecipe.makeDefault(form: .linear, palette: WP.palette, seed: 7)
        #expect(r.form == .linear)
        #expect(r.paletteID == Fixtures.fujiDawnPaletteID)
        #expect(r.seed == 7)
        #expect(r.frozen == nil)
        #expect(r.finish == Finish())
        guard case .linear(let p) = r.formParams else { Issue.record("not linear"); return }
        #expect(abs(p.angle - (90 + atan(0.625) * 180 / .pi)) < 1e-12)
        // The line's extent (length x (|sin| + |cos|), doc 10, 7.1) is 0.9 of the view's diagonal.
        let a = p.angle * .pi / 180
        #expect(abs(p.length * (abs(sin(a)) + abs(cos(a))) - 0.9 * (1 + 0.625 * 0.625).squareRoot()) < 1e-12)
        // Both ends inside the reference view.
        for t in [-0.5, 0.5] {
            let x = 0.5 + t * p.length * (abs(sin(a)) + abs(cos(a))) * sin(a)
            let y = 0.5 - t * p.length * (abs(sin(a)) + abs(cos(a))) * cos(a)
            #expect(x > 0 && x < 1 && y > ReferenceView.top && y < ReferenceView.bottom)
        }
        #expect(p.repeatMode == .none)
        #expect(p.stops.map(\.tone.tone) == WP.palette.tones.map(\.id))
        #expect(p.stops.map(\.position) == [0, 0.25, 0.5, 0.75, 1])
        #expect(p.stops.allSatisfy { $0.easing == .smooth && $0.midpoint == 0.5 && !$0.tone.isAdjusted })
        #expect(r.tones.entries.map(\.tone) == WP.palette.tones.map(\.id))
    }

    /// Doc 10, 4.2: centre 30 % / 70 %, radius 90 % of the long side, lightest in the centre, darkest outside.
    @Test func radialDefault() throws {
        let r = try WallpaperRecipe.makeDefault(form: .radial, palette: WP.palette, seed: 7)
        guard case .radial(let p) = r.formParams else { Issue.record("not radial"); return }
        #expect(p.center == WorkingPoint(x: 0.30, y: 0.70))
        #expect(p.radius == 0.9)
        #expect(p.ellipseRatio == 1)
        #expect(p.focalDistance == 0)
        #expect(p.stops.map(\.position) == [0, 0.25, 0.5, 0.75, 1])
        let names = p.stops.map { ref in WP.palette.tones.first { $0.id == ref.tone.tone }?.name }
        #expect(names == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        let lightness = p.stops.map(\.tone.lightness)
        #expect(lightness == lightness.sorted(by: >))
    }
}

/// K1: crop of the working square (doc 10, 5.1).
@Suite struct CropMapTests {
    @Test func longSideCoversTheSquare() {
        let landscape = CropMap(outputSize: 400, 200)
        #expect(landscape.working(CGPoint(x: 0, y: 100)) == CGPoint(x: 0, y: 0.5))
        #expect(landscape.working(CGPoint(x: 400, y: 0)) == CGPoint(x: 1, y: 0.25))
        let portrait = CropMap(outputSize: 200, 400)
        #expect(portrait.working(CGPoint(x: 100, y: 0)) == CGPoint(x: 0.5, y: 0))
        #expect(portrait.working(CGPoint(x: 0, y: 200)) == CGPoint(x: 0.25, y: 0.5))
    }

    @Test func rotationAndZoomTurnAboutTheCentre() {
        let m = CropMap(outputSize: 400, 400, rotation: 90, zoom: 2)
        let centre = m.working(CGPoint(x: 200, y: 200))
        #expect(abs(centre.x - 0.5) < 1e-12 && abs(centre.y - 0.5) < 1e-12)
        // Zoom 2: the frame's right edge shows a quarter of the way out; turned 90 degrees clockwise, the
        // composition's top now sits on the right.
        let right = m.working(CGPoint(x: 400, y: 200))
        #expect(abs(right.x - 0.5) < 1e-12 && abs(right.y - 0.25) < 1e-12)
        let p = CGPoint(x: 37, y: 311)
        let back = m.pixel(m.working(p))
        #expect(abs(back.x - p.x) < 1e-9 && abs(back.y - p.y) < 1e-9)
    }
}

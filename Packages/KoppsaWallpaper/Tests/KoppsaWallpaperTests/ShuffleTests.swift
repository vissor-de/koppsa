import Foundation
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K3: Shuffle and Shuffle tones (doc 10, 5.5).
@Suite struct ShuffleTests {
    static func recipe(_ form: WallpaperForm) throws -> WallpaperRecipe {
        try WallpaperRecipe.makeDefault(form: form, palette: WP.palette, seed: 42)
    }

    /// Every tone slot replaced by one ref: what is left is the structure.
    static func structure(_ r: WallpaperRecipe) -> FormParams {
        let fixed = ToneRef(tone: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, lightness: 0.5)
        return r.formParams.mappingTones { ref in
            var f = fixed
            f.mix = ref.mix
            f.lightnessShift = ref.lightnessShift
            f.chromaScale = ref.chromaScale
            f.opacity = ref.opacity
            return f
        }
    }

    @Test(arguments: WallpaperForm.allCases)
    func shuffleIsDeterministicKeepsTonesAndStaysInRange(form: WallpaperForm) throws {
        let r = try Self.recipe(form)
        let a = r.shuffled(seed: 9001), b = r.shuffled(seed: 9001)
        #expect(a == b)
        #expect(a.seed == 9001)
        #expect(a.formParams.toneRefs == r.formParams.toneRefs)
        #expect(a.tones == r.tones && a.finish == r.finish && a.name == r.name && a.id == r.id)
        #expect(a == a.validated())
        #expect(a.form == form)
        // Another seed gives another layout (Mesh and Flow: through the seed alone, the warp and the field).
        let c = r.shuffled(seed: 77)
        if form != .flow && form != .mesh { #expect(c.formParams != a.formParams, "\(form)") }
    }

    @Test func shuffleRulesPerForm() throws {
        for seed in UInt64(1)...40 {
            guard case .linear(let l) = try Self.recipe(.linear).shuffled(seed: seed).formParams,
                  case .linear(let l0) = try Self.recipe(.linear).formParams else { Issue.record("linear"); return }
            #expect(l.angle.truncatingRemainder(dividingBy: 15) == 0)
            #expect(abs(l.length - ReferenceView.linearDefaultShare * ReferenceView.linearLength(angle: l.angle)) < 1e-9)
            #expect(zip(l.stops, l0.stops).allSatisfy { abs($0.position - $1.position) <= 0.06 + 1e-9 })
            #expect(l.stops.map(\.tone) == l0.stops.map(\.tone))

            guard case .radial(let rp) = try Self.recipe(.radial).shuffled(seed: seed).formParams else { return }
            #expect(Shuffle.inView(rp.center))
            #expect(Shuffle.inView(Shuffle.focal(center: rp.center, radius: rp.radius, ratio: rp.ellipseRatio,
                                                 rotation: rp.rotation, distance: rp.focalDistance, angle: rp.focalAngle)))

            guard case .rings(let rg) = try Self.recipe(.rings).shuffled(seed: seed).formParams else { return }
            #expect(Shuffle.inView(rg.center))

            guard case .stripes(let st) = try Self.recipe(.stripes).shuffled(seed: seed).formParams else { return }
            #expect(st.angle.truncatingRemainder(dividingBy: 10) == 0 && st.widthMode == .varied)

            guard case .tiles(let tl) = try Self.recipe(.tiles).shuffled(seed: seed).formParams else { return }
            #expect([.gradient, .diagonal, .random].contains(tl.pattern))

            guard case .dots(let d) = try Self.recipe(.dots).shuffled(seed: seed).formParams else { return }
            #expect(Shuffle.inView(d.start) && Shuffle.inView(d.end))
            #expect(abs((d.start.x + d.end.x) / 2 - 0.5) < 1e-9 && abs((d.start.y + d.end.y) / 2 - 0.5) < 1e-9)

            guard case .bands(let bd) = try Self.recipe(.bands).shuffled(seed: seed).formParams else { return }
            #expect(bd.bands[0].offset == 0)
            #expect(bd.bands.map(\.offset) == bd.bands.map(\.offset).sorted())
        }
        // Mesh: a moved point goes back on the grid.
        var mesh = try WP.mesh { $0.points[5].position = WorkingPoint(x: 0.41, y: 0.29) }
        mesh = mesh.shuffled(seed: 3)
        #expect(WP.meshParams(mesh).points[5].position == MeshParams.regular(1, 1, 4, 4))
        // Flow: pushes kept.
        let flow = try WP.flow { $0.pushes = WP.threeStrokes }
        #expect(WP.flowParams(flow.shuffled(seed: 3)).pushes == WP.flowParams(flow).pushes)
    }

    @Test(arguments: WallpaperForm.allCases)
    func shuffleTonesMovesEverySlotAndKeepsStructure(form: WallpaperForm) throws {
        var r = try Self.recipe(form)
        // An adjusted slot keeps its adjustments.
        r.formParams = r.formParams.mappingTones { var t = $0; t.lightnessShift = 0.05; return t }
        let a = r.shuffledTones(seed: 5), b = r.shuffledTones(seed: 5)
        #expect(a == b)
        #expect(a.seed == r.seed)
        #expect(Self.structure(a) == Self.structure(r))
        #expect(a == a.validated())
        let before = r.formParams.toneRefs, after = a.formParams.toneRefs
        #expect(Set(before.map(\.tone)) == Set(after.map(\.tone)))
        if Set(before.map(\.tone)).count > 1 {
            #expect(zip(before, after).allSatisfy { $0.tone != $1.tone }, "\(form)")
        }
        // Slots that shared a tone still share one.
        for i in before.indices {
            for j in before.indices where before[i].tone == before[j].tone { #expect(after[i].tone == after[j].tone) }
        }
    }
}

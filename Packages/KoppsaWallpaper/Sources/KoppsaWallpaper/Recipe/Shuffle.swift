import Foundation
import KoppsaEngine

// Shuffle and Shuffle tones (doc 10, 3.6 and 5.5: Space and Shift-Space). Both are pure: the same recipe and seed
// always give the same result.

extension WallpaperRecipe {
    /// A new layout for the current form; tones never change. The recipe seed becomes `seed`, so every seeded draw
    /// (warp, drift, wobble, variation, Flow's field, grain) moves too.
    /// - Linear: angle in 15 degree steps; stop positions jittered by up to 0.06, order kept. A length that fitted the
    ///   reference view for the old angle is refitted for the new one.
    /// - Radial: centre and focal point inside the reference view.
    /// - Conic: centre inside the reference view, start angle in 15 degree steps.
    /// - Mesh: positions back on the regular grid (the new seed gives a new warp).
    /// - Aurora: shapes re-scattered as when made (centre, size, stretch, rotation); tone, blend, softness and opacity
    ///   kept.
    /// - Bands: phases jittered by up to 60 degrees, offsets by up to 0.06 (band 0 stays at 0, order kept).
    /// - Rings: centre inside the reference view.
    /// - Stripes: new varied widths, angle in 10 degree steps.
    /// - Tiles: pattern from Gradient, Diagonal and Random, gradient angle in 15 degree steps.
    /// - Dots: a new direction through the view's centre, ends at 0.88 of the way to the view's edge.
    /// - Flow: the new seed only; pushes kept.
    public func shuffled(seed newSeed: UInt64) -> WallpaperRecipe {
        var r = Draw.rng(newSeed, .shuffle, 0)
        var out = self
        out.seed = newSeed
        switch formParams {
        case .linear(var p):
            // A length fitted to the reference view (whole, or the default's 0.9) stays fitted at the new angle.
            let share = p.length / ReferenceView.linearLength(angle: p.angle)
            let fitted = [1, ReferenceView.linearDefaultShare].first { abs(share - $0) < 1e-9 }
            p.angle = Shuffle.steppedAngle(15, &r)
            if let fitted { p.length = fitted * ReferenceView.linearLength(angle: p.angle) }
            p.stops = Shuffle.jittered(p.stops, by: 0.06, &r)
            out.formParams = .linear(p)
        case .radial(var p):
            p.center = Shuffle.pointInView(&r)
            // The focal point (centre + distance x radius along the angle, in the ellipse's frame) inside the view;
            // after 32 tries the focal point sits on the centre.
            p.focalDistance = 0
            for _ in 0..<32 {
                let d = 0.6 * Draw.unit(&r), a = 360 * Draw.unit(&r)
                let f = Shuffle.focal(center: p.center, radius: p.radius, ratio: p.ellipseRatio, rotation: p.rotation,
                                      distance: d, angle: a)
                if Shuffle.inView(f) { p.focalDistance = d; p.focalAngle = a; break }
            }
            out.formParams = .radial(p)
        case .conic(var p):
            p.center = Shuffle.pointInView(&r)
            p.startAngle = Shuffle.steppedAngle(15, &r)
            out.formParams = .conic(p)
        case .mesh(var p):
            for i in p.points.indices {
                p.points[i].position = p.home(column: i % p.columns, row: i / p.columns)
            }
            out.formParams = .mesh(p)
        case .aurora(var p):
            let scattered = AuroraParams(ground: p.ground, shapes: [], drift: p.drift, softness: p.softness, glow: p.glow)
                .scattered(count: p.shapes.count, seed: newSeed)
            for i in p.shapes.indices where i < scattered.count {
                p.shapes[i].center = scattered[i].center
                p.shapes[i].size = scattered[i].size
                p.shapes[i].stretch = scattered[i].stretch
                p.shapes[i].rotation = scattered[i].rotation
            }
            out.formParams = .aurora(p)
        case .bands(var p):
            var offsets = p.bands.map(\.offset)
            for i in offsets.indices where i > 0 {
                offsets[i] = min(max(offsets[i] + 0.06 * (2 * Draw.unit(&r) - 1), 0.05), 0.95)
            }
            let rest = offsets.dropFirst().sorted()
            for i in p.bands.indices {
                p.bands[i].offset = i == 0 ? offsets[0] : rest[rest.startIndex + i - 1]
                p.bands[i].phase += 60 * (2 * Draw.unit(&r) - 1)
            }
            out.formParams = .bands(p)
        case .rings(var p):
            p.center = Shuffle.pointInView(&r)
            out.formParams = .rings(p)
        case .stripes(var p):
            p.angle = Shuffle.steppedAngle(10, &r)
            p = p.withWidthMode(.varied, seed: newSeed)
            out.formParams = .stripes(p)
        case .tiles(var p):
            let patterns: [TilesParams.Pattern] = [.gradient, .diagonal, .random]
            p.pattern = patterns[min(Int(Draw.unit(&r) * 3), 2)]
            p.gradientAngle = Shuffle.steppedAngle(15, &r)
            out.formParams = .tiles(p)
        case .dots(var p):
            let a = 2 * .pi * Draw.unit(&r)
            let (dx, dy) = (cos(a), sin(a))
            // How far along (dx, dy) from the view's centre the view's edge is.
            let toEdge = min(abs(dx) > 1e-9 ? ReferenceView.width / 2 / abs(dx) : .infinity,
                             abs(dy) > 1e-9 ? ReferenceView.height / 2 / abs(dy) : .infinity)
            let reach = 0.88 * toEdge
            p.start = WorkingPoint(x: 0.5 - dx * reach, y: 0.5 - dy * reach)
            p.end = WorkingPoint(x: 0.5 + dx * reach, y: 0.5 + dy * reach)
            out.formParams = .dots(p)
        case .flow:
            break
        }
        return out.validated()
    }

    /// The palette tones moved between the elements: the tones in use are permuted with no tone kept in place (when
    /// two or more are in use), and every slot of a tone takes its new tone. Structure, positions, mixes and
    /// adjustments are kept; the seed does not change.
    public func shuffledTones(seed: UInt64) -> WallpaperRecipe {
        var used: [UUID] = []
        var lightness: [UUID: Double] = [:]
        // Custom colours keep their places: only palette slots trade tones.
        _ = formParams.mappingTones { ref in
            if !ref.isCustom, lightness[ref.tone] == nil {
                used.append(ref.tone)
                lightness[ref.tone] = ref.lightness
            }
            return ref
        }
        guard used.count > 1 else { return self }
        // Sattolo's algorithm: a single cycle through every tone, so none stays in place.
        var r = Draw.rng(seed, .shuffleTones, 0)
        var order = used
        for i in stride(from: order.count - 1, to: 0, by: -1) {
            let j = min(Int(Draw.unit(&r) * Double(i)), i - 1)
            order.swapAt(i, j)
        }
        let map = Dictionary(uniqueKeysWithValues: zip(used, order))
        var out = self
        out.formParams = formParams.mappingTones { ref in
            guard !ref.isCustom else { return ref }
            var ref = ref
            if let to = map[ref.tone] {
                ref.tone = to
                ref.lightness = lightness[to] ?? ref.lightness
            }
            return ref
        }
        return out.validated()
    }
}

extension FormParams {
    /// Every element's tone slot passed through `f`, in a fixed order (ground first, then elements in order).
    func mappingTones(_ f: (ToneRef) -> ToneRef) -> FormParams {
        func stops(_ s: [GradientStop]) -> [GradientStop] { s.map { var s = $0; s.tone = f(s.tone); return s } }
        switch self {
        case .linear(var p): p.stops = stops(p.stops); return .linear(p)
        case .radial(var p): p.stops = stops(p.stops); return .radial(p)
        case .conic(var p): p.stops = stops(p.stops); return .conic(p)
        case .mesh(var p):
            for i in p.points.indices { p.points[i].tone = f(p.points[i].tone) }
            return .mesh(p)
        case .aurora(var p):
            p.ground = f(p.ground)
            for i in p.shapes.indices { p.shapes[i].tone = f(p.shapes[i].tone) }
            return .aurora(p)
        case .bands(var p):
            for i in p.bands.indices { p.bands[i].tone = f(p.bands[i].tone) }
            return .bands(p)
        case .rings(var p):
            for i in p.rings.indices { p.rings[i].tone = f(p.rings[i].tone) }
            return .rings(p)
        case .stripes(var p):
            for i in p.stripes.indices { p.stripes[i].tone = f(p.stripes[i].tone) }
            return .stripes(p)
        case .tiles(var p):
            p.ground = f(p.ground)
            p.stops = stops(p.stops)
            for key in p.overrides.keys.sorted(by: { ($0.row, $0.column) < ($1.row, $1.column) }) {
                if let t = p.overrides[key]?.tone { p.overrides[key]?.tone = f(t) }
            }
            // The shares follow their slots (the same slots as the stops, so they add no new tone).
            p.shares = p.shares.map { ColourSlot(tone: f($0.tone), share: $0.share) }
            return .tiles(p)
        case .dots(var p):
            p.ground = f(p.ground)
            p.stops = stops(p.stops)
            return .dots(p)
        case .flow(var p): p.stops = stops(p.stops); return .flow(p)
        }
    }

    /// Every tone slot, in `mappingTones` order.
    public var toneRefs: [ToneRef] {
        var refs: [ToneRef] = []
        _ = mappingTones { refs.append($0); return $0 }
        return refs
    }
}

enum Shuffle {
    /// 0..<360 in `step` degree steps.
    static func steppedAngle(_ step: Double, _ r: inout SplitMix64) -> Double {
        let steps = Int(360 / step)
        return Double(min(Int(Draw.unit(&r) * Double(steps)), steps - 1)) * step
    }

    /// A point inside the reference view, 0.1 of its size in from each edge.
    static func pointInView(_ r: inout SplitMix64) -> WorkingPoint {
        let w = ReferenceView.width, h = ReferenceView.height
        return WorkingPoint(x: 0.1 * w + 0.8 * w * Draw.unit(&r), y: ReferenceView.top + 0.1 * h + 0.8 * h * Draw.unit(&r))
    }

    static func inView(_ p: WorkingPoint) -> Bool {
        p.x >= 0 && p.x <= ReferenceView.width && p.y >= ReferenceView.top && p.y <= ReferenceView.bottom
    }

    /// Radial's focal point in working space: the ellipse frame is x scaled by ratio x radius, y by radius, then
    /// turned by the rotation (clockwise).
    static func focal(center: WorkingPoint, radius: Double, ratio: Double, rotation: Double, distance: Double,
                      angle: Double) -> WorkingPoint {
        let fa = angle * .pi / 180, rot = rotation * .pi / 180
        let ex = cos(fa) * distance * radius * ratio, ey = sin(fa) * distance * radius
        return WorkingPoint(x: center.x + ex * cos(rot) - ey * sin(rot), y: center.y + ex * sin(rot) + ey * cos(rot))
    }

    /// Positions jittered by up to `amount`, clamped to 0...1 and handed back in order, so the stops keep their order.
    static func jittered(_ stops: [GradientStop], by amount: Double, _ r: inout SplitMix64) -> [GradientStop] {
        let moved = stops.map { min(max($0.position + amount * (2 * Draw.unit(&r) - 1), 0), 1) }.sorted()
        return zip(stops, moved).map { s, p in var s = s; s.position = p; return s }
    }
}

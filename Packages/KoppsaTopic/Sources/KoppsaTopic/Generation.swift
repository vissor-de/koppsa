import Foundation
import KoppsaColor
import KoppsaEngine

/// Seeded candidate generation for one target (doc 03, 9.1).
enum Generation {
    static let candidateCount = 400
    static let maxAttempts = 2000
    static let jitter = 8.0
    /// Hues moved out of an excluded arc land this far past its edge, so gamut mapping cannot drift them back in.
    static let exclusionMargin = 2.0
    static let singleHue: [Double] = [0]

    struct Random {
        var rng: SplitMix64
        init(seed: UInt64) { rng = SplitMix64(seed: seed) }
        mutating func unit() -> Double { Double(rng.next() >> 11) * 0x1.0p-53 }
        mutating func uniform(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
        mutating func uuid() -> UUID {
            let a = rng.next(), b = rng.next()
            func byte(_ v: UInt64, _ i: Int) -> UInt8 { UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
            return UUID(uuid: (
                byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5), byte(a, 6), byte(a, 7),
                byte(b, 0), byte(b, 1), byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)
            ))
        }
    }

    static func candidates(for target: MoodTarget, text: String, seed: UInt64) -> [Palette] {
        var r = Random(seed: seed)
        return candidates(for: target, text: text, r: &r)
    }

    /// One batch of up to 400 candidates; a further batch continues the same SplitMix64 stream (doc 03, 9.3).
    static func candidates(for target: MoodTarget, text: String, r: inout Random) -> [Palette] {
        var out = [Palette]()
        var attempts = 0
        while out.count < candidateCount, attempts < maxAttempts {
            attempts += 1
            if let p = candidate(target, text: text, r: &r) { out.append(p) }
        }
        return out
    }

    static func offsets(for target: MoodTarget, r: inout Random) -> [Double] {
        let all = HarmonyStructure.allCases.map(\.offsets) + [singleHue]
        guard let s = target.axes[.spread]?.ideal else { return all[Int(r.unit() * Double(all.count)) % all.count] }
        let u = r.unit()
        if s < 0.25 { return u < 0.6 ? HarmonyStructure.analogous.offsets : singleHue }
        if s <= 0.6 { return u < 0.5 ? HarmonyStructure.complementary.offsets : HarmonyStructure.split.offsets }
        let three: [HarmonyStructure] = [.triad, .square, .rectangle]
        return three[min(2, Int(u * 3))].offsets
    }

    static func sample(_ t: AxisTarget?, scale: ClosedRange<Double>, fallback: ClosedRange<Double>, r: inout Random) -> Double {
        guard let t else { return r.uniform(fallback.lowerBound, fallback.upperBound) }
        let lo = max(scale.lowerBound, t.ideal - t.tolerance), hi = min(scale.upperBound, t.ideal + t.tolerance)
        return r.uniform(lo, max(lo, hi))
    }

    static func candidate(_ target: MoodTarget, text: String, r: inout Random) -> Palette? {
        let offsets = offsets(for: target, r: &r)
        let base = baseHue(target, r: &r)
        var hues = (0..<5).map { i in
            allowed(Hue.normalised(base + offsets[i % offsets.count] + r.uniform(-jitter, jitter)), excluded: target.excludedHues)
        }

        // Lightness: five levels around the key; the base slot takes the one closest to the key.
        let key = sample(target.axes[.key], scale: Axis.key.scale, fallback: 0.30...0.85, r: &r)
        let contrast = sample(target.axes[.contrast], scale: Axis.contrast.scale, fallback: 0.30...0.80, r: &r)
        let levels = (0..<5).map { min(0.97, max(0.08, key - contrast / 2 + contrast * Double($0) / 4)) }
        // Safe: levels always has five entries.
        let baseLevel = levels.indices.min { abs(levels[$0] - key) < abs(levels[$1] - key) }!
        let rest = levels.indices.filter { $0 != baseLevel }.map { levels[$0] }
        let L = [levels[baseLevel]] + rest

        // Neutrals: the tones farthest from the key.
        let share = target.axes[.neutral].map { _ in sample(target.axes[.neutral], scale: 0...1, fallback: 0...1, r: &r) } ?? 0.2
        let n = Int((share * 5).rounded())
        let farthest = L.indices.sorted { abs(L[$0] - key) > abs(L[$1] - key) }
        let neutral = Set(farthest.prefix(n))
        var C = [Double](repeating: 0, count: 5)
        for i in neutral.sorted() {
            C[i] = r.uniform(0.005, 0.025)
            hues[i] = base
        }
        let chromaIdeal = target.axes[.chroma]?.ideal ?? r.uniform(0.04, 0.16)
        for i in 0..<5 where !neutral.contains(i) { C[i] = chromaIdeal * r.uniform(0.6, 1.4) }

        // Weights: ground 0.40, accent 0.10, the rest 0.25 / 0.15 / 0.10 by closeness in L to the ground.
        let lightGround = (target.axes[.key]?.ideal ?? key) >= 0.5
        // Safe: L has five entries, so others has four.
        let ground = lightGround ? L.indices.max { L[$0] < L[$1] }! : L.indices.min { L[$0] < L[$1] }!
        let others = (0..<5).filter { $0 != ground }
        let accent = others.max { C[$0] < C[$1] }!
        var weights = [Double](repeating: 0, count: 5)
        weights[ground] = 0.40
        weights[accent] = 0.10
        for (i, w) in zip(others.filter { $0 != accent }.sorted { abs(L[$0] - L[ground]) < abs(L[$1] - L[ground]) }, [0.25, 0.15, 0.10]) {
            weights[i] = w
        }

        // Chroma scaled together so the weighted mean meets the ideal, capped at 0.95 · max chroma.
        let chromatic = (0..<5).filter { !neutral.contains($0) }
        let fixedPart = neutral.reduce(0) { $0 + weights[$1] * C[$1] }
        let scalable = chromatic.reduce(0) { $0 + weights[$1] * C[$1] }
        let factor = scalable > 0 ? max(0, chromaIdeal - fixedPart) / scalable : 0
        for i in chromatic {
            C[i] = min(C[i] * factor, 0.95 * MaxChroma.exact(L: L[i], h: hues[i], gamut: .sRGB))
        }
        if target.wantsAccent {
            C[accent] = 0.85 * MaxChroma.exact(L: L[accent], h: hues[accent], gamut: .sRGB)
        }

        let colours = (0..<5).map { OKLCH(L: L[$0], C: C[$0], h: hues[$0]).mapped(to: .sRGB) }
        let labs = colours.map(\.lab)
        for i in 0..<5 { for j in (i + 1)..<5 where labs[i].distance(to: labs[j]) < Threshold.distinct { return nil } }

        let tones = (0..<5).map { Tone(id: r.uuid(), color: colours[$0], weight: weights[$0], origin: .topic) }
        return try? Palette(id: r.uuid(), name: "", tones: tones, source: .topic(text: text))
    }

    // MARK: - Variations for "more like this" (doc 03, 9.4)

    /// How far a variation may move from the original.
    struct Reach {
        let hueShift: Double
        let toneHueShift: Double
        let lightnessShift: Double
        let chroma: ClosedRange<Double>

        static let normal = Reach(hueShift: 20, toneHueShift: 8, lightnessShift: 0.08, chroma: 0.7...1.3)
        /// Fallback a (doc 03, 9.4): double reach.
        static let wide = Reach(hueShift: 40, toneHueShift: 16, lightnessShift: 0.16, chroma: 0.5...1.5)
    }

    static let accentShare = 0.85

    /// One batch of up to 400 variations of `original`; a further batch continues the same stream.
    static func variations(of original: Palette, target: MoodTarget, text: String, reach: Reach = .normal, r: inout Random) -> [Palette] {
        let originalLabs = original.tones.map { $0.color.mapped(to: .sRGB).lab }
        let originalMax = original.tones.map { MaxChroma.exact(L: $0.color.L, h: $0.color.h, gamut: .sRGB) }
        var out = [Palette]()
        var attempts = 0
        while out.count < candidateCount, attempts < maxAttempts {
            attempts += 1
            if let p = variation(of: original, originalLabs: originalLabs, originalMax: originalMax, target: target, text: text, reach: reach, r: &r) { out.append(p) }
        }
        return out
    }

    static func variation(of original: Palette, originalLabs: [OKLab], originalMax: [Double], target: MoodTarget, text: String,
                          reach: Reach, r: inout Random) -> Palette? {
        let shared = r.uniform(-reach.hueShift, reach.hueShift)
        var colours = [OKLCH]()
        for (i, tone) in original.tones.enumerated() {
            let c = tone.color
            // Every draw is made for every tone, so the stream does not depend on which branch a tone takes.
            let toneShift = r.uniform(-reach.toneHueShift, reach.toneHueShift)
            let dL = r.uniform(-reach.lightnessShift, reach.lightnessShift)
            let factor = r.uniform(reach.chroma.lowerBound, reach.chroma.upperBound)
            let h = c.C < Proposals.chromaticMin
                ? c.h : allowed(Hue.normalised(c.h + shared + toneShift), excluded: target.excludedHues)
            let L = min(0.97, max(0.08, c.L + dL))
            let newMax = MaxChroma.exact(L: L, h: h, gamut: .sRGB)
            let C: Double
            if originalMax[i] > 0, c.C >= accentShare * originalMax[i] {
                C = c.C / originalMax[i] * newMax
            } else {
                C = min(c.C * factor, 0.95 * newMax)
            }
            colours.append(OKLCH(L: L, C: C, h: h).mapped(to: .sRGB))
        }
        let labs = colours.map(\.lab)
        for i in labs.indices { for j in labs.indices where j > i && labs[i].distance(to: labs[j]) < Threshold.distinct { return nil } }
        if Proposals.distance(labs, originalLabs) < Proposals.minDistance { return nil }

        let tones = zip(original.tones, colours).map { Tone(id: r.uuid(), color: $1, weight: $0.weight, origin: .topic) }
        return try? Palette(id: r.uuid(), name: "", tones: tones, source: .topic(text: text))
    }

    /// Sampled from preferred arcs in proportion to weight × length; uniform when there are none. Never excluded.
    static func baseHue(_ target: MoodTarget, r: inout Random) -> Double {
        let arcs = target.preferredHues.map { ($0, length($0) * $0.weight) }.filter { $0.1 > 0 }
        let total = arcs.reduce(0) { $0 + $1.1 }
        var h: Double
        if total > 0 {
            var pick = r.unit() * total
            // Safe: total > 0 means arcs is not empty.
            var chosen = arcs.last!.0
            for (arc, w) in arcs {
                if pick < w { chosen = arc; break }
                pick -= w
            }
            h = Hue.normalised(chosen.from + r.unit() * length(chosen))
        } else {
            h = r.uniform(0, 360)
        }
        return allowed(h, excluded: target.excludedHues)
    }

    static func length(_ a: HueArc) -> Double { a.from <= a.to ? a.to - a.from : 360 - a.from + a.to }

    /// The hue itself, or the nearest hue outside every excluded arc (2° past the edge).
    static func allowed(_ h: Double, excluded: [HueArc]) -> Double {
        guard excluded.contains(where: { $0.contains(h) }) else { return h }
        var best: (Double, Double)?
        for a in excluded {
            for edge in [Hue.normalised(a.from - exclusionMargin), Hue.normalised(a.to + exclusionMargin)]
            where !excluded.contains(where: { $0.contains(edge) }) {
                let d = abs(Hue.difference(from: h, to: edge))
                // Safe: best! runs only after best == nil is false.
                if best == nil || d < best!.1 { best = (edge, d) }
            }
        }
        return best?.0 ?? h
    }
}

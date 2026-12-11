import Foundation
import KoppsaColor

public struct RampStep: Sendable, Hashable, Codable {
    public let name: Int
    public let color: OKLCH
    /// The base tone or a hand-edited step (doc 02, 11.5).
    public let isAnchor: Bool

    public init(name: Int, color: OKLCH, isAnchor: Bool) {
        self.name = name
        self.color = color
        self.isAnchor = isAnchor
    }
}

/// Tonal ramps (doc 02, 11; doc 05, 3).
public enum RampBuilder {
    static let lightTaper = 0.25
    static let darkTaper = 0.55
    static let driftDegrees = 1.5
    static let minStep = 0.015
    static let neutralEndTaper = 0.4

    /// Name of the step whose target L is closest to the base's L; a tie goes to the darker step.
    public static func anchorName(for base: OKLCH, steps: RampSteps = .eleven) -> Int {
        steps.names[anchorIndex(L: base.L, targets: steps.targets)]
    }

    static func anchorIndex(L: Double, targets: [Double]) -> Int {
        var best = 0
        for i in targets.indices where abs(targets[i] - L) <= abs(targets[best] - L) { best = i }
        return best
    }

    /// A palette tone's ramp (doc 02, 11.2 to 11.5). The base keeps its exact value at its anchor step; overrides
    /// (keyed by step name) become extra anchors. Non-anchor steps are capped at 0.95 · MaxChroma.exact and mapped.
    /// `anchorStep` (a step name) places the base at that step instead of the one its lightness calls for (doc 05
    /// 3.1: a light near-neutral background at step 50).
    public static func palette(
        base: OKLCH, steps: RampSteps = .eleven, drift: Double = 0, overrides: [Int: OKLCH] = [:],
        anchorStep: Int? = nil
    ) -> [RampStep] {
        let names = steps.names, targets = steps.targets
        let n = names.count, last = n - 1
        let a = anchorStep.flatMap { names.firstIndex(of: $0) } ?? anchorIndex(L: base.L, targets: targets)
        let drift = min(max(drift, -1), 1)

        // Fixed knots: the base, then overrides in step order, each clamped to keep L decreasing by >= 0.015.
        var fixed: [Int: OKLCH] = [a: base]
        var overridden = Set<Int>()
        let edits = overrides.compactMap { name, c in names.firstIndex(of: name).map { ($0, c) } }.sorted { $0.0 < $1.0 }
        for (i, c) in edits {
            if i == a { fixed[i] = c; overridden.insert(i); continue }
            let upper = fixed.filter { $0.key < i }.map { $0.value.L - minStep * Double(i - $0.key) }.min() ?? 1
            let lower = fixed.filter { $0.key > i }.map { $0.value.L + minStep * Double($0.key - i) }.max() ?? 0
            let L = min(max(c.L, lower), upper)
            if L == c.L {
                fixed[i] = c
            } else {
                let moved = OKLCH(L: L, C: c.C, h: c.h)
                fixed[i] = moved.isInGamut(.sRGB) ? moved : moved.mapped(to: .sRGB)
            }
            overridden.insert(i)
        }

        // Knots for L: the fixed steps plus the two ends at their targets (pushed out if an anchor crowds them).
        var knots = fixed.mapValues(\.L)
        // Safe: knots always holds the anchor step a.
        let first = knots.keys.min()!, lastFixed = knots.keys.max()!
        if knots[0] == nil { knots[0] = max(targets[0], knots[first]! + minStep * Double(first)) }
        if knots[last] == nil { knots[last] = min(targets[last], knots[lastFixed]! - minStep * Double(last - lastFixed)) }
        let order = knots.keys.sorted()

        var out = [RampStep]()
        for i in 0..<n {
            if let c = fixed[i] {
                out.append(RampStep(name: names[i], color: c, isAnchor: true))
                continue
            }
            // Interpolate between the surrounding knots, keeping the relative spacing of the default targets.
            let L: Double
            if let k = knots[i] {
                L = k  // an end of the ramp
            } else {
                // Safe: knots hold both ends, so an inner step has a knot on each side, and lo and hi are knot keys.
                let lo = order.last { $0 < i }!, hi = order.first { $0 > i }!
                L = knots[lo]! + (targets[i] - targets[lo]) * (knots[hi]! - knots[lo]!) / (targets[hi] - targets[lo])
            }
            let taper = i < a
                ? lightTaper + (1 - lightTaper) * Double(i) / Double(a)
                : 1 - (1 - darkTaper) * Double(i - a) / Double(last - a)
            let h = Hue.normalised(base.h + drift * Double(a - i) * driftDegrees)
            let cap = 0.95 * MaxChroma.exact(L: L, h: h, gamut: .sRGB)
            let c = OKLCH(L: L, C: min(base.C * taper, cap), h: h).mapped(to: .sRGB)
            out.append(RampStep(name: names[i], color: c, isAnchor: false))
        }
        return out
    }

    /// Neutral ramp: the default targets, peak chroma at the middle step, tapering linearly to 0.4 × peak at both
    /// ends (doc 05, 3.4).
    public static func neutral(hue: Double, peakChroma: Double, steps: RampSteps = .eleven) -> [RampStep] {
        let names = steps.names, targets = steps.targets
        let mid = Double(names.count / 2)
        let h = Hue.normalised(hue)
        return names.indices.map { i in
            let taper = neutralEndTaper + (1 - neutralEndTaper) * (1 - abs(Double(i) - mid) / mid)
            let cap = 0.95 * MaxChroma.exact(L: targets[i], h: h, gamut: .sRGB)
            let c = OKLCH(L: targets[i], C: max(0, min(peakChroma * taper, cap)), h: h).mapped(to: .sRGB)
            return RampStep(name: names[i], color: c, isAnchor: false)
        }
    }

    /// The palette's neutral ramp (doc 02, 11.6): hue = hueCentre, peak chroma
    /// 0.012 × (0.4 + 0.6 · min(1, |temperature|)); `grey` gives C 0.
    public static func neutral(for palette: Palette, steps: RampSteps = .eleven, grey: Bool = false) -> [RampStep] {
        let sig = palette.signature
        let peak = grey ? 0 : 0.012 * (0.4 + 0.6 * min(1, abs(sig.temperature)))
        return neutral(hue: sig.hueCentre, peakChroma: peak, steps: steps)
    }
}

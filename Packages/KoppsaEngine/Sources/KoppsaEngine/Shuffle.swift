import Foundation
import KoppsaColor

public enum ShuffleMode: Sendable, Hashable, Codable {
    case keepMood
    case keepFamily
    case free
    /// The target comes from the topic engine.
    case topic(target: MoodSignature)
    /// Candidate tones from close library palettes.
    case library(tones: [OKLCH])
}

public enum ShuffleResult: Sendable, Hashable {
    case changed(Palette)
    case noCandidate
}

/// Shuffles (doc 02, 7.2, 7.3 and 7.3.1). Every operation is seeded and leaves locked tones bit-identical.
public enum Shuffle: Sendable, Hashable {
    public static let defaultStrength = 0.35
    static let toneCandidates = 64
    static let paletteCandidates = 256

    /// Sampling ranges at strength `s`; at 0.35 they are exactly those of doc 02, 7.2 and 7.3.
    struct Ranges {
        let scale: Double
        var lightnessJitter: Double { 0.12 * scale }
        var chromaSpread: Double { 0.4 * scale }
        let hueSpan: Double
        var moodL: Double { 0.03 * scale }
        var moodC: Double { 0.1 * scale }

        init(strength s: Double) {
            let s = max(0, s)
            scale = s / Shuffle.defaultStrength
            hueSpan = 180 * min(1, scale)
        }
    }

    // MARK: - One tone (7.2)

    public static func tone(_ toneID: UUID, in palette: Palette, strength: Double = defaultStrength, seed: UInt64) -> ShuffleResult {
        guard let index = palette.tones.firstIndex(where: { $0.id == toneID }), !palette.tones[index].locked else {
            return .noCandidate
        }
        var rng = SplitMix64(seed: seed)
        let ranges = Ranges(strength: strength)
        let current = palette.signature
        let others = palette.tones.indices.filter { $0 != index }.map { palette.tones[$0].color.mapped(to: .sRGB).lab }
        let t = palette.tones[index].color
        // The trial signature is built from these arrays (exactly what `Palette.signature` uses), without copying
        // the palette for every candidate.
        var trialColours = palette.tones.map(\.color)
        let weights = palette.tones.map(\.weight)

        for widen in [1.0, 2.0] {  // retry once with the sampling ranges doubled
            var best: (color: OKLCH, spread: Double)?
            for _ in 0..<toneCandidates {
                let h = Hue.normalised(t.h + (2 * rng.nextUnit() - 1) * min(180, ranges.hueSpan * widen))
                let L = t.L + (2 * rng.nextUnit() - 1) * ranges.lightnessJitter * widen
                let factor = max(0.05, 1 + (2 * rng.nextUnit() - 1) * ranges.chromaSpread * widen)
                let candidate = OKLCH(L: L, C: t.C * factor, h: h).mapped(to: .sRGB)
                let lab = candidate.lab
                let spread = others.map { lab.distance(to: $0) }.min() ?? .infinity
                guard spread >= Threshold.distinct else { continue }
                trialColours[index] = candidate
                let trial = MoodSignature(tones: trialColours, weights: weights)
                guard trial.distance(to: current) <= MoodSignature.keepsMoodLimit else { continue }
                // Safe: best! runs only after best == nil is false.
                if best == nil || spread > best!.spread { best = (candidate, spread) }
            }
            if let best {
                var result = palette
                result.tones[index].color = best.color
                return unchanged(result, palette) ? .noCandidate : .changed(result)
            }
        }
        return .noCandidate
    }

    // MARK: - Whole palette (7.3)

    public static func palette(_ palette: Palette, mode: ShuffleMode, strength: Double = defaultStrength, seed: UInt64) -> ShuffleResult {
        let unlocked = palette.tones.indices.filter { !palette.tones[$0].locked }
        guard !unlocked.isEmpty else { return .noCandidate }
        if case .library(let tones) = mode, tones.isEmpty { return .noCandidate }

        var rng = SplitMix64(seed: seed)
        let ranges = Ranges(strength: strength)
        let current = palette.signature
        var best: (palette: Palette, score: Double)?

        for _ in 0..<paletteCandidates {
            let colours = sample(mode, palette: palette, unlocked: unlocked, ranges: ranges, rng: &rng)
            var candidate = palette
            for (slot, colour) in zip(unlocked, colours) { candidate.tones[slot].color = colour.mapped(to: .sRGB) }

            let labs = candidate.tones.map { $0.color.mapped(to: .sRGB).lab }
            guard allDistinct(labs) else { continue }

            let s = score(candidate, mode: mode, current: current)
            // Safe: best! runs only after best == nil is false.
            if best == nil || s > best!.score { best = (candidate, s) }
        }
        guard let best, !unchanged(best.palette, palette) else { return .noCandidate }
        return .changed(best.palette)
    }

    /// True when the result has the same colours as the input, in the same order.
    static func unchanged(_ result: Palette, _ input: Palette) -> Bool {
        result.tones.map(\.color) == input.tones.map(\.color)
    }

    /// New colours for the unlocked slots, in slot order (before gamut mapping).
    static func sample(_ mode: ShuffleMode, palette: Palette, unlocked: [Int], ranges: Ranges, rng: inout SplitMix64) -> [OKLCH] {
        func freeHue(_ slot: Int) -> Double {
            Hue.normalised(palette.tones[slot].color.h + (2 * rng.nextUnit() - 1) * ranges.hueSpan)
        }
        func uniform(_ lo: Double, _ hi: Double) -> Double { lo + (hi - lo) * rng.nextUnit() }

        switch mode {
        case .keepMood:
            // L and C pairs of the unlocked tones, reassigned at random, each jittered.
            var pairs = unlocked.map { (palette.tones[$0].color.L, palette.tones[$0].color.C) }
            pairs.shuffle(using: &rng)
            return zip(unlocked, pairs).map { slot, pair in
                let h = freeHue(slot)
                let L = pair.0 + (2 * rng.nextUnit() - 1) * ranges.moodL
                let C = pair.1 * (1 + (2 * rng.nextUnit() - 1) * ranges.moodC)
                return OKLCH(L: L, C: max(0, C), h: h)
            }
        case .keepFamily:
            return unlocked.map { slot in
                let o = palette.tones[slot].color
                let h = Hue.normalised(o.h + uniform(-10, 10))
                let L = uniform(0.15, 0.95)
                let C = o.C * uniform(0.3, 1.2)
                return OKLCH(L: L, C: C, h: h)
            }
        case .free, .topic:
            return unlocked.map { slot in
                let h = freeHue(slot)
                let L = uniform(0.1, 0.97)
                let C = uniform(0, 0.25)
                return OKLCH(L: L, C: C, h: h)
            }
        case .library(let tones):
            return unlocked.map { _ in tones[Int(rng.next() % UInt64(tones.count))] }
        }
    }

    static func score(_ p: Palette, mode: ShuffleMode, current: MoodSignature) -> Double {
        let s = p.signature
        switch mode {
        case .keepMood: return -s.distance(to: current) + 0.2 * hueDiversity(p)
        case .keepFamily: return -0.5 * s.distance(to: current) + 0.3 * s.contrast
        case .topic(let target): return -s.distance(to: target)
        case .library: return -s.distance(to: current)
        case .free: return hueDiversity(p) + s.contrast
        }
    }

    /// Circular spread of the palette's hues, equally weighted, tones without hue excluded.
    static func hueDiversity(_ p: Palette) -> Double {
        let hues = p.tones.map(\.color).filter(\.hasHue).map(\.h)
        return Hue.circularSpread(hues, weights: hues.map { _ in 1 })
    }

    static func allDistinct(_ labs: [OKLab]) -> Bool {
        for i in labs.indices {
            for j in labs.indices where j > i && labs[i].distance(to: labs[j]) < Threshold.distinct { return false }
        }
        return true
    }
}

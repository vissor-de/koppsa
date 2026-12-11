import Foundation
import KoppsaColor
import KoppsaEngine

/// One axis of a proposal for the explain panel (doc 03, 11).
public struct AxisReading: Sendable, Hashable, Codable {
    public let axis: Axis
    public let value: Double
    public let target: AxisTarget
    /// Word and industry IDs that set this axis.
    public let setBy: [String]

    public init(axis: Axis, value: Double, target: AxisTarget, setBy: [String]) {
        self.axis = axis
        self.value = value
        self.target = target
        self.setBy = setBy
    }
}

public struct Proposal: Sendable, Hashable, Codable {
    public let palette: Palette
    public let label: String
    public let standsOut: Bool
    public let score: Double
    public let collection: String?
    public let readings: [AxisReading]
}

public struct ProposalSet: Sendable, Hashable, Codable {
    public let text: String
    public let targets: TopicTargets
    public let seed: UInt64
    public let proposals: [Proposal]
    /// Largest in-band scale used by any lens (doc 03, 9.3): 1.0 when nothing widened, 0 when the gate was dropped.
    public let bandScale: Double
    /// How many picked proposals were replaced to resolve a label clash (doc 03, 10.2).
    let replacements: Int
    /// Candidate batches of 400 generated, over all lenses (diagnostic).
    let batches: Int
    /// Which step produced each proposal, in order (doc 03, 9.4 fallback).
    let pickSources: [PickSource]
    /// "More like this": candidates skipped at pick time for having no free label.
    let labelSkips: Int
}

/// Where a pick came from (internal diagnostic).
enum PickSource: String, Sendable, Hashable, Codable {
    /// Generated candidates, or normal variations for "more like this".
    case candidate
    /// "More like this" fallback a: wide variations.
    case wideVariation
    /// "More like this" fallback b: candidates for the original set's target.
    case topicFill
}

/// Topic proposals: generate, score, pick 8, label (doc 03, 9 and 10).
public enum Proposals {
    static let setSize = 8
    static let minDistance = 0.05
    static let diversity = 0.6
    static let libraryLimit = 12
    static let libraryBonus = 0.3
    static let chromaticMin = 0.04
    static let neutralMax = 0.03
    /// moreLike tolerance (doc 03, 9.4): f × the original tolerance for axes the original target sets,
    /// u × the axis scale width for axes it does not set.
    static let moreLikeF = 1.0
    static let moreLikeU = 0.16
    /// Extra seeded batches of 400 before the band widens (doc 03, 9.3).
    static let extraBatches = 2
    static let widenedScales = [1.25, 1.5, 2.0]
    /// At most this many proposals are replaced to resolve label clashes (doc 03, 10.2).
    static let maxReplacements = 3

    public static func make(
        text: String, data: TopicData, lens: LensMode = .mixed, seed: UInt64,
        interpreter: some TopicInterpreter = KeywordInterpreter(),
        library: some LibraryCandidateSource = NoLibrary()
    ) async -> ProposalSet {
        let parse = await interpreter.interpret(text, data: data)
        let targets = TargetBuilder.build(parse, data: data, lens: lens)
        return generate(text: text, targets: targets, data: data, seed: seed, library: library)
    }

    /// Same target, new seed.
    public static func newSet(
        _ set: ProposalSet, data: TopicData, seed: UInt64, library: some LibraryCandidateSource = NoLibrary()
    ) -> ProposalSet {
        generate(text: set.text, targets: set.targets, data: data, seed: seed, library: library)
    }

    /// Doc 03, 9.4: the proposal's own signature becomes the target, with tolerances halved.
    public static func moreLike(_ proposal: Proposal, in set: ProposalSet, data: TopicData, seed: UInt64) -> ProposalSet {
        moreLike(proposal, in: set, data: data, seed: seed, f: moreLikeF, u: moreLikeU)
    }

    static func moreLike(_ proposal: Proposal, in set: ProposalSet, data: TopicData, seed: UInt64, f: Double, u: Double) -> ProposalSet {
        let original = target(for: proposal, in: set.targets)
        let values = axisValues(proposal.palette)
        var axes = [Axis: AxisTarget]()
        for axis in Axis.allCases {
            let width = axis.scale.upperBound - axis.scale.lowerBound
            let t = original.axes[axis]
            axes[axis] = AxisTarget(
                // Safe: axisValues fills every Axis case.
                ideal: values[axis]!,
                tolerance: t.map { $0.tolerance * f } ?? u * width,
                strength: t?.strength ?? 0.5
            )
        }
        let plain = MoodTarget(axes: axes, preferredHues: original.preferredHues, excludedHues: original.excludedHues,
                               wantsAccent: original.wantsAccent, sourceWords: original.sourceWords, conflicts: [],
                               matchedIDs: original.matchedIDs, lens: original.lens)
        let targets = TopicTargets(industry: nil, otherIndustries: [], lens: set.targets.lens, fitIn: nil, standOut: nil, plain: plain)
        // Fallback b: the original set's candidates for this proposal's lens, with the same seed derivation as make.
        let originalGroup = proposal.standsOut && set.targets.fitIn != nil && set.targets.standOut != nil ? 1 : 0
        let context = MoreLikeContext(original: original, seed: groupSeed(set.seed, originalGroup),
                                      chosenLabel: proposal.label, reference: values)
        return generate(text: set.text, targets: targets, data: data, seed: seed, library: NoLibrary(),
                        variationsOf: proposal.palette, moreLike: context)
    }

    // MARK: - Pipeline

    static func target(for p: Proposal, in targets: TopicTargets) -> MoodTarget {
        if p.standsOut, let s = targets.standOut { return s }
        return targets.fitIn ?? targets.plain
    }

    struct MoreLikeContext {
        /// The original set's target for the chosen proposal's lens.
        let original: MoodTarget
        /// Seed of that lens in the original set (topic fill).
        let seed: UInt64
        let chosenLabel: String
        /// The chosen proposal's own axis values (label reference).
        let reference: [Axis: Double]
    }

    /// Labels assigned at pick time for "more like this" (doc 03, 9.4 and 10.2).
    struct Labeller {
        let context: MoreLikeContext
        let naming: Naming
        var used: Set<String>
        var labels: [String] = []
        var skips = 0

        init(context: MoreLikeContext, naming: Naming) {
            self.context = context
            self.naming = naming
            used = [context.chosenLabel]
        }

        /// Takes the candidate if it has a free label; otherwise counts a skip.
        mutating func take(_ c: Scored) -> Bool {
            guard let label = Labels.moreLikeLabel(c.palette, values: c.values, reference: context.reference,
                                                   original: context.original, naming: naming, used: used) else {
                skips += 1
                return false
            }
            labels.append(label)
            used.insert(label)
            return true
        }
    }

    static func groupSeed(_ seed: UInt64, _ g: Int) -> UInt64 { seed &+ UInt64(g) &* 0x9E37_79B9_7F4A_7C15 }

    struct Scored {
        var source = PickSource.candidate
        let palette: Palette
        let score: Double
        let breach: Double
        let values: [Axis: Double]
        let collection: String?
        let labs: [OKLab]

        init(_ palette: Palette, target: MoodTarget, library: Bool, collection: String?) {
            self.palette = palette
            let e = Proposals.evaluate(palette, target: target, library: library)
            score = e.score
            breach = e.breach
            values = e.values
            self.collection = collection
            labs = Proposals.labs(palette)
        }
    }

    struct Pick {
        let scored: Scored
        let group: Int
    }

    struct Group {
        let target: MoodTarget
        let standsOut: Bool
        let count: Int
        /// Eligible candidates not picked yet, kept for label-clash replacement.
        var remaining: [Scored] = []
    }

    static func generate(
        text: String, targets: TopicTargets, data: TopicData, seed: UInt64, library: some LibraryCandidateSource,
        variationsOf original: Palette? = nil, moreLike: MoreLikeContext? = nil
    ) -> ProposalSet {
        let baseLabeller = moreLike.map { Labeller(context: $0, naming: data.naming) }
        var finalLabeller: Labeller?
        var groups: [Group]
        switch (targets.fitIn, targets.standOut) {
        case let (fit?, out?): groups = [Group(target: fit, standsOut: false, count: 4), Group(target: out, standsOut: true, count: 4)]
        case let (fit?, nil): groups = [Group(target: fit, standsOut: false, count: setSize)]
        case let (nil, out?): groups = [Group(target: out, standsOut: true, count: setSize)]
        case (nil, nil): groups = [Group(target: targets.plain, standsOut: false, count: setSize)]
        }

        var picks = [Pick]()
        var bandScale = 1.0
        var gateDropped = false
        var totalBatches = 0
        for g in groups.indices {
            let target = groups[g].target, count = groups[g].count
            var r = Generation.Random(seed: groupSeed(seed, g))
            func batch(_ reach: Generation.Reach = .normal) -> [Scored] {
                let palettes = original.map { Generation.variations(of: $0, target: target, text: text, reach: reach, r: &r) }
                    ?? Generation.candidates(for: target, text: text, r: &r)
                return palettes.map {
                    var s = Scored($0, target: target, library: false, collection: nil)
                    if reach.hueShift != Generation.Reach.normal.hueShift { s.source = .wideVariation }
                    return s
                }
            }
            var pool = batch()
            pool += library.candidates(for: target, limit: libraryLimit).map {
                Scored($0.palette, target: target, library: true, collection: $0.collection)
            }
            let already = picks.map(\.scored)

            // In-band gate, then more batches, then a wider band, then no gate (doc 03, 9.3).
            func attempt(_ scale: Double?) -> (chosen: [Scored], remaining: [Scored], labeller: Labeller?) {
                var eligible = scale.map { s in pool.filter { isEligible($0, target: target, bandScale: s) } } ?? pool
                var labeller = baseLabeller
                let chosen = pick(&eligible, count: count, alreadyPicked: already, labeller: &labeller)
                return (chosen, eligible, labeller)
            }
            var scale: Double? = 1.0
            var result = attempt(scale)
            var batches = 0
            while result.chosen.count < count, batches < extraBatches {
                pool += batch()
                batches += 1
                result = attempt(scale)
            }
            for wider in widenedScales where result.chosen.count < count {
                scale = wider
                result = attempt(scale)
            }
            if let original, result.chosen.count < count {
                // "More like this" fallback a: wide variations, gate again from 1.0 up to 2.0 (doc 03, 9.4).
                var wide = 0
                while result.chosen.count < count, wide < extraBatches {
                    pool += batch(.wide)
                    wide += 1
                    for s in [1.0] + widenedScales {
                        scale = s
                        result = attempt(scale)
                        if result.chosen.count >= count { break }
                    }
                }
                batches += wide
                // Fallback b: fill from the original set's candidates, closest signature first, keeping the 0.05 spacing.
                if result.chosen.count < count, let fill = moreLike {
                    let chosenLabs = labs(original)
                    let signature = original.signature
                    var fillRandom = Generation.Random(seed: fill.seed)
                    let extra = Generation.candidates(for: fill.original, text: text, r: &fillRandom)
                        .map { p -> Scored in
                            var s = Scored(p, target: target, library: false, collection: nil)
                            s.source = .topicFill
                            return s
                        }
                        .filter { distance($0.labs, chosenLabs) >= minDistance }
                        .map { ($0, $0.palette.signature.distance(to: signature)) }
                        .enumerated()
                        .sorted { $0.element.1 != $1.element.1 ? $0.element.1 < $1.element.1 : $0.offset < $1.offset }
                        .map(\.element.0)
                    var chosen = result.chosen
                    var labeller = result.labeller
                    for c in extra where chosen.count < count {
                        let near = (already + chosen).contains { distance(c.labs, $0.labs) < minDistance }
                        if near { continue }
                        // Safe: labeller! runs only after labeller == nil is false.
                        if labeller == nil || labeller!.take(c) { chosen.append(c) }
                    }
                    if chosen.contains(where: { $0.source == .topicFill }) { scale = nil }
                    result = (chosen, result.remaining, labeller)
                    batches += 1
                }
            } else if result.chosen.count < count {
                scale = nil
                result = attempt(nil)
            }
            totalBatches += 1 + batches
            if let scale { bandScale = max(bandScale, scale) } else { gateDropped = true }
            groups[g].remaining = result.remaining
            finalLabeller = result.labeller
            picks += result.chosen.map { Pick(scored: $0, group: g) }
        }

        // Labels in pick order; an unresolvable clash replaces that proposal with the next pick (doc 03, 10.2).
        var replacements = 0
        var labels: [String]
        while true {
            // "More like this" labels were assigned at pick time; no replacement loop (doc 03, 9.4).
            if let finalLabeller { labels = finalLabeller.labels; break }
            let result = Labels.labels(picks.map { ($0.scored.palette, $0.scored.values, groups[$0.group].target, $0.group) },
                                       naming: data.naming)
            labels = result.labels
            guard let failed = result.failed, replacements < maxReplacements else { break }
            let g = picks[failed].group
            let others = picks.enumerated().filter { $0.offset != failed }.map(\.element.scored)
            guard let next = pick(&groups[g].remaining, count: 1, alreadyPicked: others).first else { break }
            picks.remove(at: failed)
            let end = (picks.lastIndex { $0.group == g }).map { $0 + 1 } ?? picks.firstIndex { $0.group > g } ?? picks.count
            picks.insert(Pick(scored: next, group: g), at: end)
            replacements += 1
        }

        var proposals = [Proposal]()
        for (p, label) in zip(picks, labels) {
            let group = groups[p.group]
            var palette = p.scored.palette
            palette.name = label
            proposals.append(Proposal(palette: palette, label: label, standsOut: group.standsOut, score: p.scored.score,
                                      collection: p.scored.collection,
                                      readings: readings(palette, target: group.target, targets: targets, data: data)))
        }
        return ProposalSet(text: text, targets: targets, seed: seed, proposals: proposals,
                           bandScale: gateDropped ? 0 : bandScale, replacements: replacements, batches: totalBatches,
                           pickSources: picks.map(\.scored.source), labelSkips: finalLabeller?.skips ?? 0)
    }

    /// Doc 03, 9.3: every target axis within tolerance × bandScale, and no chromatic weight in an excluded arc.
    static func isEligible(_ s: Scored, target: MoodTarget, bandScale: Double) -> Bool {
        guard s.breach == 0 else { return false }
        // Safe: axisValues fills every Axis case.
        for (axis, t) in target.axes where abs(s.values[axis]! - t.ideal) > t.tolerance * bandScale { return false }
        return true
    }

    static func labs(_ p: Palette) -> [OKLab] { p.tones.map { $0.color.mapped(to: .sRGB).lab } }

    /// The OKLab values `paletteDistance` compares: every tone gamut mapped to sRGB.
    public static func distanceLabs(_ p: Palette) -> [OKLab] { labs(p) }

    /// `paletteDistance` over precomputed `distanceLabs`, for callers that compare one palette with many.
    public static func paletteDistance(labs a: [OKLab], _ b: [OKLab]) -> Double { distance(a, b) }

    // MARK: - Scoring (9.2)

    /// The value of every axis for a palette (doc 03, 3), as scoring reads it.
    public static func axisValues(of p: Palette) -> [Axis: Double] { axisValues(p) }

    static func axisValues(_ p: Palette) -> [Axis: Double] {
        let s = p.signature
        let neutral = PaletteLabel.neutralShare(p)
        return [.key: s.Lmean, .contrast: s.contrast, .chroma: s.Cmean, .temperature: s.temperature,
                .spread: s.hueSpread, .neutral: neutral]
    }

    public static func score(_ p: Palette, target: MoodTarget, library: Bool) -> Double {
        evaluate(p, target: target, library: library).score
    }

    static func evaluate(_ p: Palette, target: MoodTarget, library: Bool) -> (score: Double, breach: Double, values: [Axis: Double]) {
        let values = axisValues(p)
        var penalty = 0.0
        // Fixed axis order, so the sum is the same in every process.
        for axis in Axis.allCases {
            guard let t = target.axes[axis] else { continue }
            let tol = max(t.tolerance, 1e-9)
            // Safe: axisValues fills every Axis case.
            let d = max(0, abs(values[axis]! - t.ideal) - t.tolerance) / tol
            penalty += t.strength * d * d
        }
        let w = p.normalisedWeights().tones.filter { $0.color.C >= chromaticMin }
        let total = w.reduce(0) { $0 + $1.weight }
        var fit = 0.0, breach = 0.0
        if total > 0 {
            for t in w {
                fit += t.weight * (target.preferredHues.filter { $0.contains(t.color.h) }.map(\.weight).max() ?? 0)
                if target.excludedHues.contains(where: { $0.contains(t.color.h) }) { breach += t.weight }
            }
            fit /= total
            breach /= total
        }
        return (-penalty + fit - 5 * breach + (library ? libraryBonus : 0), breach, values)
    }

    // MARK: - Picking (9.3)

    /// Mean over A's tones of the nearest ΔE to B's tones, averaged with the same from B to A.
    public static func paletteDistance(_ a: Palette, _ b: Palette) -> Double {
        distance(labs(a), labs(b))
    }

    static func distance(_ a: [OKLab], _ b: [OKLab]) -> Double {
        func oneWay(_ x: [OKLab], _ y: [OKLab]) -> Double {
            // paletteDistance(labs:) is public: empty lists measure 0 instead of trapping.
            guard !x.isEmpty else { return 0 }
            return x.reduce(0) { sum, p in sum + (y.map { p.distance(to: $0) }.min() ?? 0) } / Double(x.count)
        }
        return (oneWay(a, b) + oneWay(b, a)) / 2
    }

    /// Greedy picking (doc 03, 9.3); picked candidates are removed from `remaining`.
    static func pick(_ remaining: inout [Scored], count: Int, alreadyPicked: [Scored]) -> [Scored] {
        var none: Labeller?
        return pick(&remaining, count: count, alreadyPicked: alreadyPicked, labeller: &none)
    }

    /// With a labeller, a candidate without a free label is skipped and taken out of `remaining`.
    static func pick(_ remaining: inout [Scored], count: Int, alreadyPicked: [Scored], labeller: inout Labeller?) -> [Scored] {
        var chosen = [Scored]()
        // Each candidate's nearest distance to everything picked so far, updated only against the newest pick.
        var nearest: [Double?] = remaining.map { c in alreadyPicked.map { distance(c.labs, $0.labs) }.min() }
        while chosen.count < count, !remaining.isEmpty {
            let first = chosen.isEmpty && alreadyPicked.isEmpty
            var best: (index: Int, value: Double)?
            for i in remaining.indices {
                let minD = nearest[i]
                if let minD, minD < minDistance { continue }
                let value = first ? remaining[i].score : remaining[i].score + diversity * (minD ?? 0)
                // Safe: best! runs only after best == nil is false.
                if best == nil || value > best!.value { best = (i, value) }
            }
            guard let b = best else { break }
            let c = remaining.remove(at: b.index)
            nearest.remove(at: b.index)
            // Safe: labeller! runs only after labeller == nil is false.
            guard labeller == nil || labeller!.take(c) else { continue }
            chosen.append(c)
            for i in remaining.indices {
                let d = distance(remaining[i].labs, c.labs)
                // Safe: nearest[i]! runs only after the nil check.
                if nearest[i] == nil || d < nearest[i]! { nearest[i] = d }
            }
        }
        return chosen
    }

    // MARK: - Explain data (11)

    static func readings(_ p: Palette, target: MoodTarget, targets: TopicTargets, data: TopicData) -> [AxisReading] {
        let values = axisValues(p)
        let isFitIn = targets.fitIn.map { $0 == target } ?? false
        return Axis.allCases.compactMap { axis in
            guard let t = target.axes[axis] else { return nil }
            var setBy = target.sourceWords.filter { m in
                m.kind == .vocabulary && (data.vocabulary.first { $0.id == m.id }?.axes[axis] != nil)
            }.map(\.id)
            if isFitIn, let ind = targets.industry, data.industries.first(where: { $0.id == ind })?.conventionalAxes[axis] != nil {
                setBy.append(ind)
            }
            // Safe: axisValues fills every Axis case.
            return AxisReading(axis: axis, value: values[axis]!, target: t, setBy: setBy)
        }
    }

    /// Hue of the dominant chromatic tone (largest weight with C >= 0.04), if any.
    public static func dominantHue(_ p: Palette) -> Double? {
        p.tones.filter { $0.color.C >= chromaticMin }.max { $0.weight < $1.weight }?.color.h
    }
}

// MARK: - Fit (11)

extension Proposals {
    /// How well the proposal sits inside the topic's ranges, weighted by each axis's strength (doc 03, 11), 0 to 100.
    /// Per axis the target sets: d = max(0, |value − ideal| − tolerance) / tolerance and the axis counts
    /// strength × max(0, 1 − d); fit = round(100 × Σ counted / Σ strength). A target that sets no axis gives 100.
    public static func fit(_ proposal: Proposal, target: MoodTarget) -> Int {
        let values = axisValues(proposal.palette)
        var total = 0.0, got = 0.0
        for axis in Axis.allCases {
            guard let t = target.axes[axis], let value = values[axis] else { continue }
            total += t.strength
            got += t.strength * fitShare(value: value, target: t)
        }
        guard total > 0 else { return 100 }
        return Int((100 * got / total).rounded())
    }

    /// 1 inside ideal ± tolerance, falling linearly to 0 one further tolerance outside.
    static func fitShare(value: Double, target t: AxisTarget) -> Double {
        let tolerance = max(t.tolerance, 1e-9)
        let d = max(0, abs(value - t.ideal) - t.tolerance) / tolerance
        return max(0, 1 - d)
    }
}

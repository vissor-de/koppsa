import Foundation
import KoppsaColor
import KoppsaEngine

/// The outcome of contrast enforcement for one token in one mode (doc 05, 5). The chosen ref is the designer's;
/// enforcement never overwrites it.
public struct EnforcedRef: Sendable, Hashable, Codable {
    public let chosen: StepRef
    public let effective: StepRef
    /// The worst ratio at the effective step; nil when the token has no target or nothing to measure against.
    public let ratio: Double?
    /// ID of the token giving the worst ratio.
    public let against: String?
    public let passes: Bool
    public let moved: Bool

    public init(chosen: StepRef, effective: StepRef, ratio: Double?, against: String?, passes: Bool, moved: Bool) {
        self.chosen = chosen
        self.effective = effective
        self.ratio = ratio
        self.against = against
        self.passes = passes
        self.moved = moved
    }
}

/// One cell of the contrast matrix (doc 05, 6). `measured` is false outside the row's measuredAgainst list (shown
/// dimmed).
public struct MatrixCell: Sendable, Hashable, Codable {
    public let row: String
    public let column: String
    public let ratio: Double
    public let passes: Bool
    public let measured: Bool

    public init(row: String, column: String, ratio: Double, passes: Bool, measured: Bool) {
        self.row = row
        self.column = column
        self.ratio = ratio
        self.passes = passes
        self.measured = measured
    }
}

/// A suggested move for a token that another token is measured against (doc 05, 5.2). Never applied automatically.
public struct PairSuggestion: Sendable, Hashable, Codable {
    /// The token to move (for example accent).
    public let tokenID: String
    public let mode: Mode
    /// The failing token the move is for (for example text.on-accent).
    public let forToken: String
    public let options: [SuggestionOption]

    public init(tokenID: String, mode: Mode, forToken: String, options: [SuggestionOption]) {
        self.tokenID = tokenID
        self.mode = mode
        self.forToken = forToken
        self.options = options
    }
}

public struct SuggestionOption: Sendable, Hashable, Codable {
    public let step: StepRef
    /// The failing token's worst ratio once it is rerun through enforcement with this step.
    public let forRatio: Double
    /// The moved token's own worst ratio at this step.
    public let ownWorstRatio: Double
    /// "AA" (reaches the failing token's target) or "AAA" (reaches 7.0).
    public let level: String

    public init(step: StepRef, forRatio: Double, ownWorstRatio: Double, level: String) {
        self.step = step
        self.forRatio = forRatio
        self.ownWorstRatio = ownWorstRatio
        self.level = level
    }
}

extension TokenSystem {
    /// WCAG 2 on colours mapped to sRGB, at full precision.
    static func contrast(_ a: OKLCH, _ b: OKLCH) -> Double { WCAG.ratio(a.mapped(to: .sRGB), b.mapped(to: .sRGB)) }

    /// The colour of a ref, nil when the ref does not resolve.
    func colour(_ ref: StepRef) -> OKLCH? {
        if let derived = derivedColour(ref) { return derived }
        guard let r = ramps.first(where: { $0.id == ref.rampID }), r.stepIndices.contains(ref.step) else { return nil }
        return r.color(at: ref.step)
    }

    /// The effective colour of a token (after enforcement).
    public func resolveEffective(tokenID: String, mode: Mode) throws -> OKLCH {
        let i = try tokenIndex(tokenID)
        let ref = enforced[tokenID]?[mode]?.effective ?? semantic[i].ref(mode)
        return try resolve(ref)
    }

    static func customNumber(_ id: String) -> Int? { id.hasPrefix("custom-") ? Int(id.dropFirst(7)) : nil }

    /// Enforcement order (doc 05, 5): tokens without a target, border tokens, text and accent tokens in table order,
    /// tokens measured against accent, then custom tokens in ID order.
    var enforcementOrder: [SemanticToken] {
        let custom = semantic.filter { Self.customNumber($0.id) != nil }
            // Safe: filtered to custom ids just above.
            .sorted { Self.customNumber($0.id)! < Self.customNumber($1.id)! }
        let defaults = semantic.filter { Self.customNumber($0.id) == nil }
        let noTarget = defaults.filter { $0.target == nil } + custom.filter { $0.target == nil }
        let targeted = defaults.filter { $0.target != nil }
        let border = targeted.filter { $0.id.hasPrefix("border") }
        let onAccent = targeted.filter { !$0.id.hasPrefix("border") && $0.measuredAgainst.contains("accent") }
        let text = targeted.filter { !$0.id.hasPrefix("border") && !$0.measuredAgainst.contains("accent") }
        return noTarget + border + text + onAccent + custom.filter { $0.target != nil }
    }

    /// N for the neutral ramp, A for the accent ramp, else the ramp's name.
    func rampLabel(_ id: String) -> String {
        if id == Self.blackRef.rampID { return "black" }
        if let base = fillBase(id) { return rampLabel(base.id) + Self.fillSuffix }
        if id == "neutral" { return "N" }
        if let a = semantic.first(where: { $0.id == "accent" })?.light.rampID, a == id { return "A" }
        return ramps.first { $0.id == id }?.name ?? id
    }

    func label(_ ref: StepRef) -> String { ref == Self.blackRef ? "black" : "\(rampLabel(ref.rampID)) \(stepName(ref))" }

    /// The written name of a ref's step (50 … 950, or 1 … N), the index when the ref does not resolve.
    func stepName(_ ref: StepRef) -> String {
        if fillBase(ref.rampID) != nil || ref == Self.blackRef { return stepLabel(ref) ?? "\(ref.step)" }
        guard let r = ramps.first(where: { $0.id == ref.rampID }), r.stepIndices.contains(ref.step) else { return "\(ref.step)" }
        return "\(r.stepNumbers[ref.step])"
    }

    static func number(_ x: Double, decimals: Int) -> String { String(format: "%.\(decimals)f", x) }

    /// A target as written in notices: one decimal, more when needed (4.5, 3.0, 7.0).
    static func targetText(_ t: Double) -> String {
        let one = number(t, decimals: 1)
        return Double(one) == t ? one : number(t, decimals: 2)
    }

    /// The worst ratio of a colour against the effective colours of the listed tokens; ties go to the earlier one.
    func worst(_ c: OKLCH, against ids: [String], effective: [String: StepRef]) -> (ratio: Double, id: String, colour: OKLCH)? {
        var best: (Double, String, OKLCH)?
        for id in ids {
            guard let ref = effective[id], let other = colour(ref) else { continue }
            let r = Self.contrast(c, other)
            // Safe: best! runs only after best == nil is false.
            if best == nil || r < best!.0 { best = (r, id, other) }
        }
        return best
    }

    /// Reruns contrast enforcement (doc 05, 5) for both modes and rebuilds the enforcement notices. Build and
    /// carry-over notices are kept, first and in order.
    func enforcement() -> (enforced: [String: [Mode: EnforcedRef]], notices: [Notice], suggestions: [PairSuggestion]) {
        var result = [String: [Mode: EnforcedRef]]()
        var out = notices.filter { !$0.kind.isEnforcement }
        var shared = [Mode: [String]]()
        var suggestions = [PairSuggestion]()
        var other = [Mode: [Notice]]()
        let order = enforcementOrder
        let names = Dictionary(semantic.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })

        for mode in Mode.allCases {
            var effective = Dictionary(semantic.map { ($0.id, $0.ref(mode)) }, uniquingKeysWith: { a, _ in a })
            var modeNotices = [Notice]()
            var sharing = [String]()
            var records = [(SemanticToken, EnforcedRef, Double, StepRef, Double)]()
            for token in order {
                let chosen = token.ref(mode)
                // The dark mode rules (doc 05 4.3) on a dark ref the designer did not set, never on a pinned token.
                let ruled = mode == .dark && !token.userSetDark && !token.pinned
                let start = ruled ? darkStart(token, effective: effective) : chosen
                effective[token.id] = start
                guard let target = token.target, let c0 = colour(start),
                      worst(c0, against: token.measuredAgainst, effective: effective) != nil else {
                    result[token.id, default: [:]][mode] = EnforcedRef(chosen: chosen, effective: start, ratio: nil, against: nil,
                                                                       passes: true, moved: false)
                    continue
                }
                let (settled, _, best) = settle(token, target: target, from: start, effective: effective)
                var step = settled
                if ruled, darkRules.matchLightContrast, let light = result[token.id]?[.light]?.ratio {
                    step = raisedStep(token, light: light, from: StepRef(rampID: start.rampID, step: settled),
                                      effective: effective)
                }
                let eff = StepRef(rampID: start.rampID, step: step)
                // Safe: every ref resolves (checked when a token system is decoded or built).
                let w = worst(colour(eff)!, against: token.measuredAgainst, effective: effective)!
                effective[token.id] = eff
                let passes = w.ratio >= target
                // Moved: by the usual enforcement, to reach the target.
                let enforcedRef = EnforcedRef(chosen: chosen, effective: eff, ratio: w.ratio, against: w.id, passes: passes,
                                              moved: settled != start.step)
                result[token.id, default: [:]][mode] = enforcedRef

                if enforcedRef.moved || !passes {
                    records.append((token, enforcedRef, target, StepRef(rampID: start.rampID, step: best.step), best.ratio))
                }
            }
            // Notices in enforcement order; shared steps are judged on the final effective refs of the mode.
            for (token, e, target, bestRef, bestRatio) in records {
                if e.moved {
                    modeNotices.append(Notice(kind: .moved, message: "\(token.name) moved from \(label(e.chosen)) to "
                                              + "\(label(e.effective)) in \(mode.rawValue) to reach \(Self.targetText(target)):1"))
                    if let o = semantic.first(where: { $0.id != token.id && effective[$0.id] == e.effective }) {
                        let message = "\(token.name) now shares \(label(e.effective)) with \(o.name)"
                        sharing.append(message)
                        modeNotices.append(Notice(kind: .sharedStep, message: message))
                    }
                }
                if !e.passes {
                    modeNotices.append(Notice(kind: .fails, message: "\(token.name) fails \(Self.targetText(target)) against "
                                              // Safe: reached only for entries that failed against a ground.
                                              + "\(names[e.against!] ?? e.against!) in \(mode.rawValue): best "
                                              + "\(Self.number(bestRatio, decimals: 2)) at \(label(bestRef))"))
                }
            }
            shared[mode] = sharing
            other[mode] = modeNotices
            suggestions += pairSuggestions(mode: mode, order: order, result: result, effective: effective)
        }
        // A shared step in both modes is reported once; one only in dark mode says so.
        // Safe: other is filled for both modes above.
        out += other[.light]!
        for n in other[.dark]! {
            guard n.kind == .sharedStep else { out.append(n); continue }
            if shared[.light]!.contains(n.message) { continue }
            out.append(Notice(kind: .sharedStep, message: n.message + " (dark)"))
        }
        return (result, out, suggestions)
    }

    /// Enforcement of one token from a ref on its own ramp (doc 05, 5 step 3): while it fails and is not pinned,
    /// one step away from the lightness of the token giving the worst ratio, until it passes or the ramp ends (or a
    /// step would repeat). Returns the final step, the worst ratio there and the best worst-ratio seen.
    func settle(_ token: SemanticToken, target: Double, from chosen: StepRef, effective: [String: StepRef])
        -> (step: Int, worst: (ratio: Double, id: String, colour: OKLCH), best: (ratio: Double, step: Int)) {
        var step = chosen.step
        // Safe: every ref resolves (checked when a token system is decoded or built).
        var c = colour(chosen)!
        var w = worst(c, against: token.measuredAgainst, effective: effective)!
        var best = (ratio: w.ratio, step: step)
        var visited: Set<Int> = [step]
        while w.ratio < target && !token.pinned {
            let next = w.colour.L > c.L ? step + 1 : step - 1
            guard colour(StepRef(rampID: chosen.rampID, step: next)) != nil, !visited.contains(next) else { break }
            step = next
            visited.insert(step)
            // Safe: step stays inside the ramp the chosen ref resolved in.
            c = colour(StepRef(rampID: chosen.rampID, step: step))!
            w = worst(c, against: token.measuredAgainst, effective: effective)!
            if w.ratio > best.ratio { best = (w.ratio, step) }
        }
        return (step, w, best)
    }

    /// Pair suggestions (doc 05, 5.2) for one mode. A token that still fails, measured worst against a token that has
    /// a target of its own (text.on-accent against accent), gets options on that token's ramp, moving away from the
    /// failing token's lightness: the nearest step where the failing token, rerun through enforcement, reaches its
    /// target (AA) and the nearest where it reaches 7.0 (AAA) if that is another step. A step counts only if the
    /// measured-against token still meets its own target there.
    func pairSuggestions(mode: Mode, order: [SemanticToken], result: [String: [Mode: EnforcedRef]],
                         effective: [String: StepRef]) -> [PairSuggestion] {
        var out = [PairSuggestion]()
        for token in order {
            guard let target = token.target, let e = result[token.id]?[mode], !e.passes, let otherID = e.against,
                  let other = semantic.first(where: { $0.id == otherID }), let otherTarget = other.target,
                  let start = effective[otherID], let own = colour(e.effective), let otherColour = colour(start) else { continue }
            let direction = own.L > otherColour.L ? 1 : -1
            var options = [SuggestionOption]()
            var step = start.step + direction
            while colour(StepRef(rampID: start.rampID, step: step)) != nil {
                let ref = StepRef(rampID: start.rampID, step: step)
                var trial = effective
                trial[otherID] = ref
                // Safe: every ref resolves (checked when a token system is decoded or built).
                let c = colour(ref)!
                if let ownWorst = worst(c, against: other.measuredAgainst, effective: trial), ownWorst.ratio >= otherTarget {
                    let r = settle(token, target: target, from: token.ref(mode), effective: trial).worst.ratio
                    if options.isEmpty, r >= target {
                        options.append(SuggestionOption(step: ref, forRatio: r, ownWorstRatio: ownWorst.ratio, level: r >= Self.aaa ? "AAA" : "AA"))
                        if r >= Self.aaa { break }
                    } else if !options.isEmpty, r >= Self.aaa {
                        options.append(SuggestionOption(step: ref, forRatio: r, ownWorstRatio: ownWorst.ratio, level: "AAA"))
                        break
                    }
                }
                step += direction
            }
            if !options.isEmpty { out.append(PairSuggestion(tokenID: otherID, mode: mode, forToken: token.id, options: options)) }
        }
        return out
    }

    static let aaa = 7.0

    /// "Apply and unpin" (design screen 20): repoints the token to the option's step in that mode, unpins it and
    /// reruns enforcement.
    public func applySuggestion(_ option: SuggestionOption, to tokenID: String, mode: Mode) throws -> TokenSystem {
        var copy = try repoint(tokenID: tokenID, mode: mode, to: option.step)
        copy = try copy.setPinned(tokenID: tokenID, false)
        return copy
    }

    // MARK: - Contrast matrix

    /// Rows: tokens with a target, in table order then custom ones; columns: bg, surface, surface.strong, accent,
    /// accent.subtle, then custom tokens without a target. All ratios use effective refs.
    public func matrix(mode: Mode) -> (rows: [String], columns: [String], cells: [MatrixCell]) {
        let custom = semantic.filter { Self.customNumber($0.id) != nil }
            // Safe: filtered to custom ids just above.
            .sorted { Self.customNumber($0.id)! < Self.customNumber($1.id)! }
        let defaults = semantic.filter { Self.customNumber($0.id) == nil }
        let rows = (defaults + custom).filter { $0.target != nil }.map(\.id)
        let columns = ["bg", "surface", "surface.strong", "accent", "accent.subtle"].filter { id in semantic.contains { $0.id == id } }
            + custom.filter { $0.target == nil }.map(\.id)
        var cells = [MatrixCell]()
        for r in rows {
            // Safe: rows are ids taken from semantic itself.
            let token = semantic.first { $0.id == r }!
            guard let rc = try? resolveEffective(tokenID: r, mode: mode) else { continue }
            for col in columns {
                guard let cc = try? resolveEffective(tokenID: col, mode: mode) else { continue }
                let ratio = Self.contrast(rc, cc)
                // Safe: only tokens with a target reach the matrix.
                cells.append(MatrixCell(row: r, column: col, ratio: ratio, passes: ratio >= token.target!,
                                        measured: token.measuredAgainst.contains(col)))
            }
        }
        return (rows, columns, cells)
    }

    /// The nearest step on the token's own ramp (by step count, from its effective step) that reaches the token's
    /// target against the column token (doc 02, 9.4 restricted to real ramp steps). On a tie, the step away from the
    /// column's lightness. nil when no step passes or the token has no target.
    public func nearestPassingStep(tokenID: String, mode: Mode, against column: String) -> StepRef? {
        guard let token = semantic.first(where: { $0.id == tokenID }), let target = token.target,
              let start = enforced[tokenID]?[mode]?.effective ?? Optional(token.ref(mode)),
              let bg = try? resolveEffective(tokenID: column, mode: mode),
              let current = colour(start) else { return nil }
        func passes(_ step: Int) -> Bool {
            guard let c = colour(StepRef(rampID: start.rampID, step: step)) else { return false }
            return Self.contrast(c, bg) >= target
        }
        if passes(start.step) { return start }
        let away = bg.L > current.L ? 1 : -1
        let count = ramps.first { $0.id == start.rampID }?.stepIndices.count ?? 0
        for d in 1..<max(count, 1) {
            let first = start.step + away * d, second = start.step - away * d
            if passes(first) { return StepRef(rampID: start.rampID, step: first) }
            if passes(second) { return StepRef(rampID: start.rampID, step: second) }
        }
        return nil
    }
}

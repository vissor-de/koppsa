import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTokens

// MARK: Models (screens 20, 38 and 67)

/// A token failing its contrast target in one mode.
struct SystemizeFailureRef: Hashable, Sendable {
    let tokenID: String
    let mode: TokenMode
}

/// Screen 20's card over the tokens: how many tokens fail in light mode, and which pinned token holds them.
struct SystemizeFailureBanner: Hashable, Sendable {
    /// The mode it counts (E48): light over the tokens, dark over screen 38's dark view.
    var mode: TokenMode = .light
    let count: Int
    /// "One token below 4.5:1 in light mode".
    let title: String
    /// "accent is pinned to fuji.600, so Koppsa will not move it. Export notes it until you choose." Nil when no
    /// pinned token is involved.
    let detail: String?
}

/// One of screen 20's fix options.
struct SystemizeFix: Hashable, Sendable {
    enum Fix: Hashable, Sendable {
        /// A pair suggestion: Apply and unpin (doc 05, 5.2).
        case suggestion(tokenID: String, mode: TokenMode, option: SuggestionOption)
        /// "Large text only": the failing token's target becomes 3.0.
        case target(tokenID: String, Double)
    }

    /// "Move to fuji.700", "Large text only".
    let title: String
    /// "One step deeper", "The palette tone itself", "Target 3.0 for this token".
    let detail: String
    /// The failing token's ratio with this fix, two decimals.
    let ratioText: String
    let fix: Fix
    /// "text.on-accent follows. neutral.50 on fuji.700 reads 5.10:1." for a suggestion.
    let follows: String?
}

/// Screen 20's inspector: the pair, its ratio and the fixes.
struct SystemizeFailureInspector: Hashable, Sendable {
    let tokenID: String
    let name: String
    let mode: TokenMode
    /// The colour the failing token is measured against (the first swatch).
    let ground: OKLCH
    /// The failing token's colour (the second swatch, the ratio written on it in the ground colour).
    let failing: OKLCH
    /// "3.55:1".
    let ratioText: String
    let options: [SystemizeFix]

    func follows(_ i: Int) -> String? { options.indices.contains(i) ? options[i].follows : nil }
}

/// Screen 20's two small previews: the pinned token as it is, and with the first fix.
struct SystemizeFailurePreview: Hashable, Sendable {
    /// "Light, as pinned", "Light, with fuji.700".
    let title: String
    let ground: OKLCH
    /// "Listen now" and the "Pre-save" fill.
    let ink: OKLCH
    /// The "Pre-save" label.
    let label: OKLCH
}

/// A row of screen 38's token table.
struct SystemizeDarkRow: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let label: String
    let colour: OKLCH
    /// "ground", "step 1.23" or the ratio.
    let status: String
    let measured: Bool
    let passes: Bool
}

/// One of screen 38's "Surfaces get lighter as they rise" swatches.
struct SystemizeDarkSurface: Hashable, Sendable {
    let title: String
    let step: String
    let colour: OKLCH
}

/// One of screen 38's rule switches, in its drawn state. `active` is false when doc 02 section 13 has no rule
/// behind it: the switch is drawn and does nothing.
struct SystemizeDarkRule: Hashable, Sendable, Identifiable {
    let id: String
    let title: String
    /// "fuji stays fuji", with the real ramp names where the design names one.
    var detail: String
    let on: Bool
    let active: Bool
}

/// Screen 38: the dark refs, the surfaces, the rule switches and how the accent changes.
struct SystemizeDarkView: Hashable, Sendable {
    let rows: [SystemizeDarkRow]
    let surfaces: [SystemizeDarkSurface]
    let rules: [SystemizeDarkRule]
    let note: String?
}

/// Screen 67's form.
struct SystemizeNewToken: Hashable, Sendable {
    /// Screen 67's Kind: what the token is, so its target and grounds (doc 05 section 4's text and border rows; a
    /// fill has no target, a custom background in the matrix's sense, doc 05 6).
    enum Kind: String, Hashable, Sendable, CaseIterable {
        case text, fill, border

        var title: String {
            switch self {
            case .text: "Text"
            case .fill: "Fill"
            case .border: "Border"
            }
        }

        var target: Double? {
            switch self {
            case .text: 4.5
            case .fill: nil
            case .border: 3.0
            }
        }

        /// The target a new token of this kind gets: text takes Settings' default target (screen 25).
        func target(text: Double) -> Double? { self == .text ? text : target }

        var measuredAgainst: [String] { self == .fill ? [] : ["bg", "surface"] }
    }

    var name: String
    var kind: Kind
    var light: StepRef
    var dark: StepRef
}

/// The form's lines: each mode's ref and its ratio on bg, and the pass note.
struct SystemizeNewTokenCheck: Hashable, Sendable {
    /// "Light · fuji.600".
    let lightLabel: String
    let darkLabel: String
    /// "3.77 on bg".
    let light: String
    let dark: String
    /// Nil without a target.
    let lightPasses: Bool?
    let darkPasses: Bool?
    /// "Borders need 3.0 against what they sit on. Both modes pass, …" when both modes pass.
    let note: String?
}

// MARK: Session

extension PaletteSession {
    /// Every failing token mode: light first, then dark, each in table order.
    var systemizeFailures: [SystemizeFailureRef] {
        guard let system = shownTokens else { return [] }
        return Mode.allCases.flatMap { mode in
            system.semantic.compactMap { t in
                system.enforced[t.id]?[mode]?.passes == false ? SystemizeFailureRef(tokenID: t.id, mode: mode) : nil
            }
        }
    }

    /// The number of failing token modes (doc 06 4.8's count).
    var failureCount: Int { systemizeFailures.count }

    nonisolated static func countWord(_ n: Int, capitalised: Bool) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        let w = n < words.count ? words[n] : "\(n)"
        return capitalised ? w.prefix(1).uppercased() + w.dropFirst() : w
    }

    /// Screen 20's card for the mode on show (E48): light over the tokens, dark over the dark view; nil when nothing
    /// fails in that mode.
    var failureBanner: SystemizeFailureBanner? { failureBanner(systemizeDark ? .dark : .light) }

    /// Screen 20's card for a mode; nil when nothing fails there.
    func failureBanner(_ mode: TokenMode) -> SystemizeFailureBanner? {
        guard let system = shownTokens else { return nil }
        let failing = systemizeFailures.filter { $0.mode == mode }
        guard !failing.isEmpty else { return nil }
        let tokens = failing.compactMap { f in system.semantic.first { $0.id == f.tokenID } }
        let targets = Set(tokens.compactMap(\.target))
        let n = tokens.count
        // Safe: first! only when count == 1.
        let below = targets.count == 1 ? "below \(Self.targetText(targets.first!)):1" : "below their targets"
        let title = "\(Self.countWord(n, capitalised: true)) token\(n == 1 ? "" : "s") \(below) in \(mode.rawValue) mode"
        var detail: String?
        for t in tokens {
            let e = system.enforced[t.id]?[mode]
            let holder = t.pinned ? t : e?.against.flatMap { a in system.semantic.first { $0.id == a && $0.pinned } }
            if let holder {
                let ref = mode == .light ? holder.light : holder.dark
                detail = "\(holder.name) is pinned to \(Self.label(ref, in: system)), so Koppsa will not move it. "
                    + "Export notes it until you choose."
                break
            }
        }
        return SystemizeFailureBanner(mode: mode, count: n, title: title, detail: detail)
    }

    /// The failing token modes a pinned token holds (E51, E91): the failing token is pinned, or is measured against
    /// a pinned one. Light first, then dark.
    var pinnedFailures: [SystemizeFailureRef] {
        guard let system = shownTokens else { return [] }
        return systemizeFailures.filter { f in
            guard let t = system.semantic.first(where: { $0.id == f.tokenID }) else { return false }
            if t.pinned { return true }
            guard let against = system.enforced[t.id]?[f.mode]?.against else { return false }
            return system.semantic.contains { $0.id == against && $0.pinned }
        }
    }

    /// The Export inspector's line over the Export button: "2 pinned pairs fail their contrast target"; nil with
    /// none. Export is not blocked and asks nothing.
    var exportPinnedFailureLine: String? {
        let n = pinnedFailures.count
        guard n > 0 else { return nil }
        return n == 1 ? "1 pinned pair fails its contrast target" : "\(n) pinned pairs fail their contrast target"
    }

    /// Review: leaves Export for Systemize with the first failing pinned pair's token selected, in its mode.
    @discardableResult func reviewPinnedFailures() -> Bool {
        guard let f = pinnedFailures.first, show(.systemize) else { return false }
        systemizeDark = f.mode == .dark
        systemizeSelection = .token(f.tokenID)
        systemizeMode = f.mode
        return true
    }

    /// "Fix all to nearest pass": a re-point to the nearest passing step (doc 05 6) for each failing token of the
    /// mode on show that is not pinned (doc 07 6.5); empty when there is nothing it can fix.
    var fixAllEdits: [TokenEdit] { fixAllEdits(systemizeDark ? .dark : .light) }

    func fixAllEdits(_ mode: TokenMode) -> [TokenEdit] {
        guard let system = shownTokens else { return [] }
        return systemizeFailures.filter { $0.mode == mode }.compactMap { f in
            guard let t = system.semantic.first(where: { $0.id == f.tokenID }), !t.pinned,
                  let e = system.enforced[t.id]?[mode], let against = e.against,
                  let step = system.nearestPassingStep(tokenID: t.id, mode: mode, against: against),
                  step != e.effective else { return nil }
            return .repoint(tokenID: t.id, mode: mode, to: step)
        }
    }

    /// Why Fix all is off, for its tooltip (E49): every failing token is pinned or has no passing step; nil when it
    /// can run.
    func fixAllUnavailableReason(_ mode: TokenMode) -> String? {
        guard fixAllEdits(mode).isEmpty else { return nil }
        let pinned = pinnedFailures.contains { $0.mode == mode }
        return pinned ? "Only pinned tokens fail here, and Koppsa never moves a pinned token. Choose a fix in the inspector."
            : "No step on these ramps passes. Choose a fix in the inspector."
    }

    /// Each re-point is one change.
    @discardableResult func fixAll(_ mode: TokenMode? = nil) -> Bool {
        var any = false
        for edit in fixAllEdits(mode ?? (systemizeDark ? .dark : .light)) {
            any = ((try? applyTokenEdit(edit)) ?? false) || any
        }
        return any
    }

    /// The fix inspector when the token fails, or is the token a failing one is measured against, in the mode read
    /// (then the other mode); nil when it has no fix to offer.
    func failureInspector(_ id: String) -> SystemizeFailureInspector? {
        guard let system = shownTokens, let token = system.semantic.first(where: { $0.id == id }) else { return nil }
        let other: TokenMode = systemizeMode == .light ? .dark : .light
        for mode in [systemizeMode, other] {
            let suggestion = system.suggestions.first { $0.mode == mode && ($0.tokenID == id || $0.forToken == id) }
            let failingID = suggestion?.forToken ?? (system.enforced[id]?[mode]?.passes == false ? id : nil)
            guard let failingID, let failing = system.semantic.first(where: { $0.id == failingID }),
                  let e = system.enforced[failingID]?[mode], let ratio = e.ratio, let againstID = e.against,
                  let target = failing.target,
                  let ground = try? system.resolveEffective(tokenID: againstID, mode: mode),
                  let own = try? system.resolveEffective(tokenID: failingID, mode: mode) else { continue }
            var options = [SystemizeFix]()
            if let s = suggestion, let start = system.enforced[s.tokenID]?[mode]?.effective,
               let ramp = system.ramps.first(where: { $0.id == start.rampID }) {
                for o in s.options {
                    let d = o.step.step - start.step
                    let detail = ramp.anchors[o.step.step] != nil ? "The palette tone itself"
                        : "\(Self.countWord(abs(d), capitalised: true)) step\(abs(d) == 1 ? "" : "s") \(d > 0 ? "deeper" : "lighter")"
                    var follows: String?
                    if let after = try? system.applySuggestion(o, to: s.tokenID, mode: mode),
                       let ref = after.enforced[s.forToken]?[mode]?.effective {
                        follows = "\(failing.name) follows. \(Self.label(ref, in: after)) on \(Self.label(o.step, in: system)) "
                            + "reads \(Self.ratioText(o.forRatio)):1."
                    }
                    options.append(SystemizeFix(title: "Move to \(Self.label(o.step, in: system))", detail: detail,
                                                ratioText: Self.ratioText(o.forRatio),
                                                fix: .suggestion(tokenID: s.tokenID, mode: mode, option: o), follows: follows))
                }
            }
            if ratio >= Self.largeTextTarget, ratio < target, target > Self.largeTextTarget {
                options.append(SystemizeFix(title: "Large text only",
                                            detail: "Target \(Self.targetText(Self.largeTextTarget)) for this token",
                                            ratioText: Self.ratioText(ratio),
                                            fix: .target(tokenID: failingID, Self.largeTextTarget), follows: nil))
            }
            guard !options.isEmpty else { continue }
            return SystemizeFailureInspector(tokenID: id, name: token.name, mode: mode, ground: ground, failing: own,
                                             ratioText: "\(Self.ratioText(ratio)):1", options: options)
        }
        return nil
    }

    /// WCAG's large-text level, screen 20's "Large text only".
    nonisolated static let largeTextTarget = 3.0

    /// Apply and unpin: the chosen fix as one change.
    @discardableResult func applyFix(_ fix: SystemizeFix) -> Bool {
        switch fix.fix {
        case let .suggestion(tokenID, mode, option):
            return (try? applyTokenEdit(.applySuggestion(tokenID: tokenID, mode: mode, option: option))) ?? false
        case let .target(tokenID, target):
            return setTarget(tokenID, target)
        }
    }

    /// Screen 20's previews: the first light pair suggestion on a pinned token, as it is and with its first option.
    var failurePreviews: (before: SystemizeFailurePreview, after: SystemizeFailurePreview)? {
        guard let system = shownTokens,
              let s = system.suggestions.first(where: { $0.mode == .light }), let option = s.options.first,
              let token = system.semantic.first(where: { $0.id == s.tokenID }), token.pinned,
              let bg = try? system.resolveEffective(tokenID: "bg", mode: .light),
              let ink = try? system.resolveEffective(tokenID: s.tokenID, mode: .light),
              let label = try? system.resolveEffective(tokenID: s.forToken, mode: .light),
              let after = try? system.applySuggestion(option, to: s.tokenID, mode: .light),
              let afterInk = try? after.resolveEffective(tokenID: s.tokenID, mode: .light),
              let afterLabel = try? after.resolveEffective(tokenID: s.forToken, mode: .light),
              let afterBg = try? after.resolveEffective(tokenID: "bg", mode: .light) else { return nil }
        return (SystemizeFailurePreview(title: "Light, as pinned", ground: bg, ink: ink, label: label),
                SystemizeFailurePreview(title: "Light, with \(Self.label(option.step, in: system))", ground: afterBg,
                                        ink: afterInk, label: afterLabel))
    }

    /// F (doc 07 7.3): the next failing token mode after the one shown, wrapping round.
    func selectNextFailure() {
        let list = systemizeFailures
        guard !list.isEmpty else { return }
        var next = 0
        if case .token(let id) = systemizeSelection,
           let i = list.firstIndex(of: SystemizeFailureRef(tokenID: id, mode: systemizeMode)) {
            next = (i + 1) % list.count
        }
        let f = list[next]
        systemizeSelection = .token(f.tokenID)
        systemizeMode = f.mode
        systemizeDark = f.mode == .dark
    }

    /// Screen 38's Light and Dark, and D: dark shows the dark view and reads the inspector in dark.
    /// Screen 38's three views (E55): Light, Dark, Side by side (over the dark view).
    enum SystemizeView: Hashable, Sendable { case light, dark, sideBySide }

    var systemizeView: SystemizeView {
        get { !systemizeDark ? .light : systemizeSideBySide ? .sideBySide : .dark }
        set {
            setSystemizeDark(newValue != .light)
            systemizeSideBySide = newValue == .sideBySide
        }
    }

    func setSystemizeDark(_ dark: Bool) {
        if !dark { systemizeSideBySide = false }
        guard dark != systemizeDark else { return }
        systemizeDark = dark
        systemizeMode = dark ? .dark : .light
        if dark { systemizeSelection = nil }
    }

    // MARK: Targets (doc 05 4.1)

    @discardableResult func setTarget(_ tokenID: String, _ target: Double?) -> Bool {
        (try? applyTokenEdit(.setTarget(tokenID: tokenID, target))) ?? false
    }

    @discardableResult func setMeasuredAgainst(_ tokenID: String, _ ids: [String]) -> Bool {
        (try? applyTokenEdit(.setMeasuredAgainst(tokenID: tokenID, ids))) ?? false
    }

    // MARK: Dark view (screen 38)

    var systemizeDarkView: SystemizeDarkView? {
        guard let system = shownTokens, let bg = try? system.resolveEffective(tokenID: "bg", mode: .dark) else { return nil }
        let rows = system.semantic.map { t -> SystemizeDarkRow in
            let e = system.enforced[t.id]?[.dark]
            let ref = e?.effective ?? t.dark
            let colour = (try? system.resolve(ref)) ?? bg
            let status: String
            if t.target != nil {
                status = e?.ratio.map(Self.ratioText) ?? ""
            } else if t.id == "bg" {
                status = "ground"
            } else {
                status = "step \(Self.ratioText(Self.contrast(colour, bg)))"
            }
            return SystemizeDarkRow(id: t.id, name: t.name, label: Self.label(ref, in: system), colour: colour, status: status,
                                    measured: t.target != nil, passes: e?.passes ?? true)
        }
        let surfaces = [("bg", "bg"), ("surface", "surface"), ("surface.strong", "raised")].compactMap { id, title -> SystemizeDarkSurface? in
            guard let t = system.semantic.first(where: { $0.id == id }),
                  let ref = system.enforced[id]?[.dark]?.effective ?? Optional(t.dark),
                  let step = system.stepLabel(ref), let c = try? system.resolve(ref) else { return nil }
            return SystemizeDarkSurface(title: title, step: step, colour: c)
        }
        var note: String?
        if let light = system.enforced["accent"]?[.light]?.effective, let dark = system.enforced["accent"]?[.dark]?.effective,
           light != dark, let accent = try? system.resolve(dark) {
            note = "accent moves from \(Self.label(light, in: system)) to \(Self.label(dark, in: system)) in dark. "
                + "It reaches \(Self.ratioText(Self.contrast(accent, bg))):1 on bg"
            if let onL = try? system.resolveEffective(tokenID: "text.on-accent", mode: .light),
               let onD = try? system.resolveEffective(tokenID: "text.on-accent", mode: .dark),
               let onRef = system.enforced["text.on-accent"]?[.dark]?.effective, (onL.L > 0.5) != (onD.L > 0.5) {
                // Safe: note is set just above on this path.
                note! += ", so the button text flips to \(Self.label(onRef, in: system))."
            } else {
                note! += "."
            }
        }
        return SystemizeDarkView(rows: rows, surfaces: surfaces, rules: Self.darkRuleSwitches(system), note: note)
    }

    /// Screen 38's four switches with the system's rules (doc 05 4.3). The detail lines are drawn for the defaults
    /// ("fuji stays fuji", "Large fills drop 15%", "Off keeps neutral.950", "Pairs aim for the same ratio") and say
    /// what the rule does now.
    nonisolated static func darkRuleSwitches(_ system: TokenSystem) -> [SystemizeDarkRule] {
        let rules = system.darkRules
        let accent = system.semantic.first { $0.id == "accent" }.flatMap { a in system.ramps.first { $0.id == a.dark.rampID } }
        let name = accent?.name ?? "accent"
        let bg = system.semantic.first { $0.id == "bg" }.map { label($0.dark, in: system) } ?? "neutral.950"
        return DarkRule.allCases.map { rule in
            let on = rules[rule]
            switch rule {
            case .keepAccentHue:
                return SystemizeDarkRule(id: rule.rawValue, title: "Keep accent hue",
                                         detail: on ? "\(name) stays \(name)" : "\(name) can borrow other hues", on: on, active: true)
            case .calmLargeFills:
                return SystemizeDarkRule(id: rule.rawValue, title: "Lower chroma on big areas",
                                         detail: on ? "Large fills drop 15%" : "Large fills keep their chroma", on: on, active: true)
            case .pureBlackGround:
                return SystemizeDarkRule(id: rule.rawValue, title: "Pure black ground",
                                         detail: on ? "bg is black" : "Off keeps \(bg)", on: on, active: true)
            case .matchLightContrast:
                return SystemizeDarkRule(id: rule.rawValue, title: "Match light contrast",
                                         detail: on ? "Pairs aim for the same ratio" : "Pairs only meet their target", on: on,
                                         active: true)
            }
        }
    }

    /// A switch's change: one token edit (one history change), the dark table and preview follow at once. False
    /// for an unknown switch or the state it already has.
    @discardableResult func setDarkRule(_ id: String, _ on: Bool) -> Bool {
        guard let rule = DarkRule(rawValue: id) else { return false }
        return (try? applyTokenEdit(.setDarkRule(rule, on))) ?? false
    }

    // MARK: New token (screen 67)

    /// The form as it opens: Border (as drawn), on the accent's chosen steps.
    func newTokenDraft() -> SystemizeNewToken? {
        guard let system = shownTokens else { return nil }
        let accent = system.semantic.first { $0.id == "accent" }
        let fallback = StepRef(rampID: "neutral", step: 0)
        return SystemizeNewToken(name: "", kind: .border, light: accent?.light ?? fallback, dark: accent?.dark ?? fallback)
    }

    func openNewToken() {
        // X2: no new token while an earlier state is previewed.
        guard !refusesEditWhilePreviewingHistory() else { return }
        newTokenShown = newTokenDraft()
    }

    func newTokenTarget(_ kind: SystemizeNewToken.Kind) -> Double? { kind.target(text: settings.defaultTarget) }

    func newTokenCheck(_ draft: SystemizeNewToken) -> SystemizeNewTokenCheck {
        let system = shownTokens
        func line(_ ref: StepRef, _ mode: TokenMode) -> (String, Bool?) {
            guard let system, let c = try? system.resolve(ref),
                  let bg = try? system.resolveEffective(tokenID: "bg", mode: mode) else { return ("", nil) }
            let r = Self.contrast(c, bg)
            return ("\(Self.ratioText(r)) on bg", newTokenTarget(draft.kind).map { r >= $0 })
        }
        let (l, lp) = line(draft.light, .light), (d, dp) = line(draft.dark, .dark)
        var note: String?
        if let target = newTokenTarget(draft.kind), lp == true, dp == true {
            let need = draft.kind == .text ? "Text needs \(Self.targetText(target)) against what it sits on."
                : "Borders need \(Self.targetText(target)) against what they sit on."
            note = need + " Both modes pass, so Koppsa will keep this pair when ramps change."
        }
        let label = { (ref: StepRef) in system.map { Self.label(ref, in: $0) } ?? "" }
        return SystemizeNewTokenCheck(lightLabel: "Light · \(label(draft.light))", darkLabel: "Dark · \(label(draft.dark))",
                                      light: l, dark: d, lightPasses: lp, darkPasses: dp, note: note)
    }

    /// Add token: one change. Nil when added, else the sentence the name field shows.
    @discardableResult func addToken(_ draft: SystemizeNewToken) -> String? {
        do {
            let added = try applyTokenEdit(.addToken(name: draft.name, light: draft.light, dark: draft.dark,
                                                     target: newTokenTarget(draft.kind),
                                                     measuredAgainst: draft.kind.measuredAgainst))
            if added {
                newTokenShown = nil
                if let id = document?.tokens.semantic.last?.id { systemizeSelection = .token(id) }
            }
            return nil
        } catch let e as TokenError {
            return e.message
        } catch {
            return String(describing: error)
        }
    }
}


// MARK: Contrast matrix and notices (doc 06 4.8, E64)

/// Doc 06 4.8's contrast matrix for one mode: every token with a target against the grounds; a failing cell it is
/// measured against offers the nearest passing step.
struct SystemizeMatrix: Hashable, Sendable {
    struct Cell: Hashable, Sendable, Identifiable {
        let row: String
        let column: String
        /// "3.55".
        let ratio: String
        let passes: Bool
        /// The token is measured against this column (the cells enforcement keeps).
        let measured: Bool
        /// A failing measured cell's fix: the nearest passing step on the token's ramp; nil when it passes, is not
        /// measured, no step passes, or the token is pinned.
        let fix: StepRef?
        /// "Move to fuji.700" or why there is no fix ("Pinned: choose a fix in the inspector").
        let help: String
        var id: String { row + "|" + column }
    }

    let mode: TokenMode
    let rows: [String]
    let columns: [String]
    let cells: [Cell]

    func cell(_ row: String, _ column: String) -> Cell? { cells.first { $0.row == row && $0.column == column } }
}

extension PaletteSession {
    func systemizeMatrix(_ mode: TokenMode) -> SystemizeMatrix? {
        guard let system = shownTokens else { return nil }
        let m = system.matrix(mode: mode)
        let cells = m.cells.map { c -> SystemizeMatrix.Cell in
            let token = system.semantic.first { $0.id == c.row }
            var fix: StepRef?
            var help = "\(c.row) on \(c.column): \(Self.ratioText(c.ratio)):1"
            if !c.passes, c.measured {
                if token?.pinned == true {
                    help += ". Pinned: choose a fix in the inspector"
                } else if let step = system.nearestPassingStep(tokenID: c.row, mode: mode, against: c.column),
                          step != system.enforced[c.row]?[mode]?.effective {
                    fix = step
                    help = "Move \(c.row) to \(Self.label(step, in: system))"
                } else {
                    help += ". No step on its ramp passes"
                }
            }
            return SystemizeMatrix.Cell(row: c.row, column: c.column, ratio: Self.ratioText(c.ratio), passes: c.passes,
                                        measured: c.measured, fix: fix, help: help)
        }
        return SystemizeMatrix(mode: mode, rows: m.rows, columns: m.columns, cells: cells)
    }

    /// A failing cell's fix: one re-point, the token selected.
    @discardableResult func applyMatrixFix(_ cell: SystemizeMatrix.Cell, mode: TokenMode) -> Bool {
        guard let step = cell.fix else { selectToken(cell.row, mode: mode); return false }
        selectToken(cell.row, mode: mode)
        return repoint(cell.row, mode: mode, to: step)
    }

    nonisolated static let allTargetsMet = "All contrast targets met."

    /// Doc 06 4.8's notices: failures first ("text.on-accent is 3.55:1 on accent in light, below 4.5"), then the
    /// enforcement notices; "All contrast targets met." first when nothing fails.
    var systemizeNotices: [String] {
        guard let system = shownTokens else { return [] }
        let failures = systemizeFailures.compactMap { f -> String? in
            guard let t = system.semantic.first(where: { $0.id == f.tokenID }), let e = system.enforced[t.id]?[f.mode],
                  let ratio = e.ratio, let against = e.against, let target = t.target else { return nil }
            return "\(t.name) is \(Self.ratioText(ratio)):1 on \(against) in \(f.mode.rawValue), below \(Self.targetText(target))"
        }
        let notices = system.notices.map(\.message)
        return (failures.isEmpty ? [Self.allTargetsMet] : failures) + notices
    }
}

import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens

/// The token system's light or dark (the module also has an enum named KoppsaTokens, so the type is named here).
typealias TokenMode = Mode

// MARK: Models (screens 19 and 66)

/// What the Systemize inspector shows: a ramp step, a semantic token, or a ramp's settings (screen 66).
enum SystemizeSelection: Hashable, Sendable {
    case step(StepRef)
    case token(String)
    case ramp(String)
}

/// One swatch of a ramp row: the step's colour as the ramp resolves it (a hand edit wins), and the anchor dot.
struct SystemizeStep: Hashable, Sendable, Identifiable {
    let ref: StepRef
    /// "50" to "950".
    let label: String
    let colour: OKLCH
    /// A palette tone sits on this step (screen 19's dot).
    let anchor: Bool
    let overridden: Bool
    var id: Int { ref.step }
}

/// One ramp row, in system order (palette ramps, then neutral).
struct SystemizeRamp: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let kind: RampKind
    let steps: [SystemizeStep]
}

/// A token's Light or Dark cell: the effective ref after enforcement, as "ramp.step", with its colour.
struct SystemizeCell: Hashable, Sendable {
    let ref: StepRef
    let label: String
    let colour: OKLCH
}

/// One row of the semantic tokens table.
struct SystemizeTokenRow: Hashable, Sendable, Identifiable {
    /// The WCAG column: "ground" for a token others are measured against, "none" for one with no target that no
    /// token reads against (doc 05 4's "none"), else the ratios.
    enum Status: Hashable, Sendable { case ground, none, measured }

    let id: String
    let name: String
    let pinned: Bool
    let light: SystemizeCell
    let dark: SystemizeCell
    let status: Status
    let lightRatio: Double?
    let darkRatio: Double?
    let lightPasses: Bool
    let darkPasses: Bool

    func cell(_ mode: TokenMode) -> SystemizeCell { mode == .light ? light : dark }
    func ratio(_ mode: TokenMode) -> Double? { mode == .light ? lightRatio : darkRatio }
    func passes(_ mode: TokenMode) -> Bool { mode == .light ? lightPasses : darkPasses }
    var allPass: Bool { lightPasses && darkPasses }
}

struct SystemizeModel: Hashable, Sendable {
    let ramps: [SystemizeRamp]
    let tokens: [SystemizeTokenRow]

    /// Every step as a re-point choice, ramp by ramp.
    func step(_ ref: StepRef) -> SystemizeStep? {
        ramps.first { $0.id == ref.rampID }?.steps.first { $0.ref.step == ref.step }
    }
}

/// A token pointing at a step, in the modes it does.
struct SystemizeUse: Hashable, Sendable, Identifiable {
    let tokenID: String
    let name: String
    let modes: [TokenMode]
    var id: String { tokenID }

    /// "text.muted · light", "bg · light, dark".
    var title: String { "\(name) · \(modes.map(\.rawValue).joined(separator: ", "))" }
}

/// A step's contrast against a ground token in both modes.
struct SystemizeAgainst: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let light: Double
    let dark: Double
}

/// The inspector for a ramp step: values, contrast against bg and surface, the tokens on it, and its hand edit.
struct SystemizeStepInspector: Hashable, Sendable {
    let ref: StepRef
    /// "fuji.800".
    let title: String
    let colour: OKLCH
    let hex: String
    let lch: String
    let anchor: Bool
    let overridden: Bool
    let against: [SystemizeAgainst]
    let usedBy: [SystemizeUse]
}

/// A measured-against token with the inspected token's ratio on it.
struct SystemizeRatio: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let ratio: Double
    let passes: Bool
}

/// "Moved for contrast" (screen 19), one per mode the token was moved in.
struct SystemizeMoved: Hashable, Sendable {
    let mode: TokenMode
    let text: String
}

/// The inspector for a semantic token (screen 19).
struct SystemizeTokenInspector: Hashable, Sendable {
    let id: String
    let name: String
    let target: Double?
    let pinned: Bool
    /// The mode the ratios, the moved card and the pin control read.
    let mode: TokenMode
    let refs: [TokenMode: EnforcedRef]
    let labels: [StepRef: String]
    /// Per mode: the token's colour, the card's fill and the card's title colour.
    let colour: [TokenMode: OKLCH]
    let fill: [TokenMode: OKLCH]
    let ink: [TokenMode: OKLCH]
    let against: [SystemizeRatio]
    let moved: [SystemizeMoved]
    /// Carry-over notices about this token (doc 05 4.2).
    let notices: [String]

    // Safe: refs holds every TokenMode case.
    func chosen(_ mode: TokenMode) -> StepRef { refs[mode]!.chosen }
    func effective(_ mode: TokenMode) -> StepRef { refs[mode]!.effective }
    func chosenLabel(_ mode: TokenMode) -> String { labels[chosen(mode)] ?? "" }
    func effectiveLabel(_ mode: TokenMode) -> String { labels[effective(mode)] ?? "" }

    /// Screen 19 draws "Pin to neutral.700" with P. Pinning keeps the chosen ref (enforcement then never moves it),
    /// so the label names the chosen step of the inspected mode.
    var pinLabel: String { pinned ? "Unpin" : "Pin to \(chosenLabel(mode))" }

    /// The Light and Dark cards' sample line (screen 19).
    static let sample = "Saved 2 min ago"

    /// The Target segments: 3.0, 4.5 and 7.0 as drawn, plus the token's own target when it is another value.
    var targetOptions: [Double] { Array(Set([3.0, 4.5, 7.0] + (target.map { [$0] } ?? []))).sorted() }
}

/// The ramp settings inspector (screen 66): the name, and lightness per step.
struct SystemizeRampInspector: Hashable, Sendable {
    struct Point: Hashable, Sendable {
        let L: Double
        let colour: OKLCH
        let anchor: Bool
        /// The ramp step it draws (E47: the point drags that step's lightness).
        var step = 0
    }
    let id: String
    let name: String
    let kind: RampKind
    let points: [Point]
    /// "palette tone at 800", nil for a ramp without a palette tone.
    let anchorCaption: String?
    let notices: [String]
    /// Screen 66's settings: Steps (9, 11, 13), Names, Chroma in the lights (0...1), Warm the darks.
    let steps: RampSteps
    let names: StepNames
    /// The Names segments for this step count: "50 to 950" (hundreds) and "1 to 11" (ordinal).
    let nameOptions: [(value: StepNames, title: String)]
    let chromaInLights: Double
    let warmDarks: Bool
    /// "Hue drifts 6° in 800 to 950": the drift the switch gives, from the reference step to the darkest.
    let warmCaption: String

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.name == b.name && a.kind == b.kind && a.points == b.points && a.anchorCaption == b.anchorCaption
            && a.notices == b.notices && a.steps == b.steps && a.names == b.names
            && a.nameOptions.map(\.title) == b.nameOptions.map(\.title) && a.chromaInLights == b.chromaInLights
            && a.warmDarks == b.warmDarks && a.warmCaption == b.warmCaption
    }

    func hash(into h: inout Hasher) {
        h.combine(id)
        h.combine(steps)
        h.combine(names)
        h.combine(chromaInLights)
        h.combine(warmDarks)
        h.combine(points)
    }
}

/// Systemize keys (doc 06 6.5, doc 07 7.3): P pins, the arrows move through the steps, esc closes ramp settings.
enum SystemizeKey {
    enum Direction: Hashable, Sendable { case left, right, up, down }
    enum Action: Hashable, Sendable {
        case pin
        case move(Direction)
        case close
        /// D: the light or dark view.
        case toggleMode
        /// F: the next failing token.
        case nextFailure
    }

    /// The command an action is in the shortcut table (moving and closing are not in it).
    static func command(_ action: Action) -> CommandID? {
        switch action {
        case .pin: .pin
        case .toggleMode: .lightPreview
        case .nextFailure: .nextFailure
        case .move, .close: nil
        }
    }

    /// The table's keys for Systemize. D is on the menu bar (View > Light preview); the view handles P and F.
    static func action(characters: String, modifiers: NSEvent.ModifierFlags) -> Action? {
        [Action.pin, .toggleMode, .nextFailure].first {
            command($0).flatMap(Shortcuts.keys)?.matches(characters: characters, modifiers: modifiers) == true
        }
    }
}

// MARK: Session

extension PaletteSession {
    /// The token system shown: a step drag's preview, else the document's.
    var shownTokens: TokenSystem? { tokenPreview ?? document?.tokens }

    nonisolated static func label(_ ref: StepRef, in system: TokenSystem) -> String {
        // A fill ramp's step or black (the dark mode rules, doc 05 4.3).
        if !system.ramps.contains(where: { $0.id == ref.rampID }), let name = system.primitiveReference(ref) { return name }
        guard let ramp = system.ramps.first(where: { $0.id == ref.rampID }), ramp.stepIndices.contains(ref.step) else {
            return "\(ref.rampID).\(ref.step)"
        }
        return "\(ramp.name).\(ramp.stepNumbers[ref.step])"
    }

    var systemize: SystemizeModel? {
        guard let system = shownTokens else { return nil }
        let ramps = system.ramps.map { r in
            SystemizeRamp(id: r.id, name: r.name, kind: r.kind, steps: r.stepIndices.map { i in
                SystemizeStep(ref: StepRef(rampID: r.id, step: i), label: "\(r.stepNumbers[i])", colour: r.color(at: i),
                              anchor: r.anchors[i] != nil, overridden: r.overrides[i] != nil)
            })
        }
        let grounds = Set(system.semantic.flatMap(\.measuredAgainst))
        let tokens = system.semantic.map { t -> SystemizeTokenRow in
            func cell(_ mode: TokenMode) -> SystemizeCell {
                let ref = system.enforced[t.id]?[mode]?.effective ?? t.ref(mode)
                return SystemizeCell(ref: ref, label: Self.label(ref, in: system),
                                     colour: (try? system.resolve(ref)) ?? OKLCH(L: 0, C: 0, h: 0))
            }
            let l = system.enforced[t.id]?[.light], d = system.enforced[t.id]?[.dark]
            let status: SystemizeTokenRow.Status = t.target != nil ? .measured : grounds.contains(t.id) ? .ground : .none
            return SystemizeTokenRow(id: t.id, name: t.name, pinned: t.pinned, light: cell(.light), dark: cell(.dark),
                                     status: status, lightRatio: l?.ratio, darkRatio: d?.ratio,
                                     lightPasses: l?.passes ?? true, darkPasses: d?.passes ?? true)
        }
        return SystemizeModel(ramps: ramps, tokens: tokens)
    }

    // MARK: Selection

    /// The selection when it still exists; else the first failing token, in the mode read first (screen 20 shows it,
    /// E53); else the first token enforcement moved (screen 19 shows one); else the first token.
    var systemizeShown: SystemizeSelection? {
        guard let system = shownTokens else { return nil }
        if let s = systemizeSelection {
            switch s {
            case .step(let ref): if system.ramps.contains(where: { $0.id == ref.rampID }) { return s }
            case .token(let id): if system.semantic.contains(where: { $0.id == id }) { return s }
            case .ramp(let id): if system.ramps.contains(where: { $0.id == id }) { return s }
            }
        }
        let failures = systemizeFailures
        if let f = failures.first(where: { $0.mode == systemizeMode }) ?? failures.first { return .token(f.tokenID) }
        let moved = system.semantic.first { t in Mode.allCases.contains { system.enforced[t.id]?[$0]?.moved == true } }
        return (moved ?? system.semantic.first).map { .token($0.id) }
    }

    /// Audit 2, I63: the token shown before a step or a ramp was chosen, for Esc to go back to.
    private func noteTokenBefore() {
        if case .token(let id) = systemizeShown { systemizeTokenBefore = id }
    }

    func selectStep(_ ref: StepRef) { noteTokenBefore(); systemizeSelection = .step(ref) }
    func selectToken(_ id: String, mode: TokenMode? = nil) {
        systemizeSelection = .token(id)
        if let mode { systemizeMode = mode }
    }
    func selectRamp(_ id: String) { noteTokenBefore(); systemizeSelection = .ramp(id) }
    /// Back to the dark view's "How dark is built" inspector (E57).
    func showHowDarkIsBuilt() { systemizeSelection = nil }

    func perform(_ action: SystemizeKey.Action) {
        switch action {
        case .pin:
            if case .token(let id) = systemizeShown { togglePin(id) }
        case .close:
            systemizeSelection = nil
        case .toggleMode:
            setSystemizeDark(!systemizeDark)
        case .nextFailure:
            selectNextFailure()
        case .move(let direction):
            guard let system = shownTokens, !system.ramps.isEmpty else { return }
            // Audit 2, I8: with a token selected, up and down move through the table's rows (its order is the
            // semantic tokens'); left and right have nowhere to go. A ramp goes to its own first step.
            switch systemizeShown {
            case .token(let id):
                guard let i = system.semantic.firstIndex(where: { $0.id == id }) else { return }
                switch direction {
                case .up: selectToken(system.semantic[max(0, i - 1)].id)
                case .down: selectToken(system.semantic[min(system.semantic.count - 1, i + 1)].id)
                case .left, .right: break
                }
                return
            case .ramp(let id):
                if system.ramps.contains(where: { $0.id == id }) { selectStep(StepRef(rampID: id, step: 0)) }
                return
            default: break
            }
            guard case .step(let ref) = systemizeShown,
                  let r = system.ramps.firstIndex(where: { $0.id == ref.rampID }) else {
                selectStep(StepRef(rampID: system.ramps[0].id, step: 0))
                return
            }
            let last = system.ramps[r].stepIndices.count - 1
            // Up and down keep the column, at most the other ramp's last step.
            func onRamp(_ k: Int) -> StepRef {
                StepRef(rampID: system.ramps[k].id, step: min(ref.step, system.ramps[k].stepIndices.count - 1))
            }
            switch direction {
            case .left: selectStep(StepRef(rampID: ref.rampID, step: max(0, ref.step - 1)))
            case .right: selectStep(StepRef(rampID: ref.rampID, step: min(last, ref.step + 1)))
            case .up: selectStep(onRamp(max(0, r - 1)))
            case .down: selectStep(onRamp(min(system.ramps.count - 1, r + 1)))
            }
        }
    }

    // MARK: Inspectors

    func stepInspector(_ ref: StepRef) -> SystemizeStepInspector? {
        guard let system = shownTokens, let ramp = system.ramps.first(where: { $0.id == ref.rampID }),
              ramp.stepIndices.contains(ref.step) else { return nil }
        let c = ramp.color(at: ref.step)
        let against = ["bg", "surface"].compactMap { id -> SystemizeAgainst? in
            guard let t = system.semantic.first(where: { $0.id == id }),
                  let l = try? system.resolveEffective(tokenID: id, mode: .light),
                  let d = try? system.resolveEffective(tokenID: id, mode: .dark) else { return nil }
            return SystemizeAgainst(id: id, name: t.name, light: Self.contrast(c, l), dark: Self.contrast(c, d))
        }
        let used = system.semantic.compactMap { t -> SystemizeUse? in
            let modes = Mode.allCases.filter { system.enforced[t.id]?[$0]?.effective == ref }
            return modes.isEmpty ? nil : SystemizeUse(tokenID: t.id, name: t.name, modes: modes)
        }
        return SystemizeStepInspector(ref: ref, title: Self.label(ref, in: system), colour: c, hex: displayHex(c),
                                      lch: ToneCopy.lch(c), anchor: ramp.anchors[ref.step] != nil,
                                      overridden: ramp.overrides[ref.step] != nil, against: against, usedBy: used)
    }

    func tokenInspector(_ id: String) -> SystemizeTokenInspector? {
        guard let system = shownTokens, let t = system.semantic.first(where: { $0.id == id }),
              let refs = system.enforced[id], refs[.light] != nil, refs[.dark] != nil else { return nil }
        let mode = systemizeMode
        var labels = [StepRef: String]()
        for e in refs.values { for r in [e.chosen, e.effective] { labels[r] = Self.label(r, in: system) } }
        var colour = [TokenMode: OKLCH](), fill = colour, ink = colour
        for m in Mode.allCases {
            let own = (try? system.resolveEffective(tokenID: id, mode: m)) ?? OKLCH(L: 0, C: 0, h: 0)
            let text = (try? system.resolveEffective(tokenID: "text.primary", mode: m)) ?? own
            colour[m] = own
            // A token read against a ground shows on that ground; a ground shows itself under the text colour.
            if let g = t.measuredAgainst.first, let ground = try? system.resolveEffective(tokenID: g, mode: m) {
                fill[m] = ground
                ink[m] = text
            } else {
                fill[m] = own
                ink[m] = text
            }
        }
        let names = Dictionary(system.semantic.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        // Safe: colour holds every TokenMode case.
        let own = colour[mode]!
        let against = t.measuredAgainst.compactMap { g -> SystemizeRatio? in
            guard let ground = try? system.resolveEffective(tokenID: g, mode: mode) else { return nil }
            let r = Self.contrast(own, ground)
            return SystemizeRatio(id: g, name: names[g] ?? g, ratio: r, passes: t.target.map { r >= $0 } ?? true)
        }
        var moved = [SystemizeMoved]()
        for m in Mode.allCases {
            guard let e = refs[m], e.moved, let ratio = e.ratio, let g = e.against,
                  let chosen = try? system.resolve(e.chosen), let ground = try? system.resolveEffective(tokenID: g, mode: m)
            else { continue }
            let steps = abs(e.effective.step - e.chosen.step)
            // Safe: labels covers every step of every ramp; refs are validated on decode.
            var text = "\(labels[e.chosen]!) reached \(Self.ratioText(Self.contrast(chosen, ground))):1 on "
                + "\(names[g] ?? g). Koppsa moved it \(Self.stepsText(steps)) to \(labels[e.effective]!), "
                + "\(Self.ratioText(ratio)):1."
            if let other = system.semantic.first(where: { $0.id != id && system.enforced[$0.id]?[m]?.effective == e.effective }) {
                text += " It now shares a step with \(other.name)."
            }
            moved.append(SystemizeMoved(mode: m, text: text))
        }
        let notices = system.notices.filter { $0.kind == .tokenReset && $0.message.hasPrefix("\(t.name) ") }.map(\.message)
        return SystemizeTokenInspector(id: id, name: t.name, target: t.target, pinned: t.pinned, mode: mode, refs: refs,
                                       labels: labels, colour: colour, fill: fill, ink: ink, against: against,
                                       moved: moved, notices: notices)
    }

    func rampInspector(_ id: String) -> SystemizeRampInspector? {
        guard let system = shownTokens, let r = system.ramps.first(where: { $0.id == id }) else { return nil }
        let points = r.stepIndices.map { i in
            SystemizeRampInspector.Point(L: r.color(at: i).L, colour: r.color(at: i), anchor: r.anchors[i] != nil, step: i)
        }
        let first = r.anchors.keys.min()
        let notices = system.notices.filter { n in
            switch n.kind {
            case .rampRenamed: n.message.hasSuffix(" renamed to \(r.name)")
            case .overrideDropped: n.message.hasPrefix("\(r.name) ")
            case .stepsChanged: n.message.hasSuffix(" because \(r.name) now has \(r.settings.steps.rawValue) steps")
            case .accentOnNeutral: r.kind == .neutral
            default: false
            }
        }.map(\.message)
        let set = r.settings
        let hundreds = set.steps.names
        let nameOptions: [(value: StepNames, title: String)] = [
            // Safe: a step set always has at least two steps.
            (.hundreds, "\(hundreds.first!) to \(hundreds.last!)"), (.ordinal, "1 to \(set.steps.rawValue)"),
        ]
        let drift = KValueFormat(decimals: 0).string(RampSettings.warmOn * RampSettings.warmDegrees)
        let numbers = r.stepNumbers
        return SystemizeRampInspector(id: r.id, name: r.name, kind: r.kind, points: points,
                                      anchorCaption: first.map { "palette tone at \(numbers[$0])" },
                                      notices: notices, steps: set.steps, names: set.names, nameOptions: nameOptions,
                                      chromaInLights: set.chromaInLights, warmDarks: set.warmDarks > 0,
                                      // Safe: a step set always has at least two steps.
                                      warmCaption: "Hue drifts \(drift)° in \(numbers[r.referenceStep]) to \(numbers.last!)")
    }

    /// WCAG 2 on the sRGB colours, as enforcement measures.
    nonisolated static func contrast(_ a: OKLCH, _ b: OKLCH) -> Double { WCAG.ratio(a.mapped(to: .sRGB), b.mapped(to: .sRGB)) }

    /// A target as screen 19's segments write it: 3.0, 4.5, 7.0.
    nonisolated static func targetText(_ t: Double) -> String {
        let one = String(format: "%.1f", t)
        return Double(one) == t ? one : String(format: "%.2f", t)
    }

    /// Two decimals, as screen 19 writes ratios.
    nonisolated static func ratioText(_ r: Double) -> String { String(format: "%.2f", r) }

    /// "one step", "two steps".
    nonisolated static func stepsText(_ n: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        let w = n < words.count ? words[n] : "\(n)"
        return "\(w) step\(n == 1 ? "" : "s")"
    }

    // MARK: Edits (doc 05 4.1)

    /// A token edit as one change (HistoryChange.tokens): enforcement rerun by the edit, document updated, history
    /// and autosave handed the change. False when nothing changes; throws what the edit refuses.
    @discardableResult func applyTokenEdit(_ edit: TokenEdit) throws -> Bool {
        guard var doc = document else { return false }
        // X2: while an earlier state is previewed, nothing changes until it is restored (D114).
        if refusesEditWhilePreviewingHistory() { tokenPreview = nil; return false }
        let next = try doc.tokens.applying(edit)
        tokenPreview = nil
        guard next != doc.tokens else { return false }
        previewPalette = nil
        historyPreviewID = nil
        doc.tokens = next
        document = doc
        changeCount += 1
        saveState = .unsaved
        pendingRecords = true
        cursorMovePending = false
        note(doc, [HistoryChangeInput(change: .tokens(edit), parent: nextParent)])
        nextParent = nil
        return true
    }

    /// Re-point: the cell's menu sets the token's ref for that column's mode.
    @discardableResult func repoint(_ tokenID: String, mode: TokenMode, to ref: StepRef) -> Bool {
        (try? applyTokenEdit(.repoint(tokenID: tokenID, mode: mode, to: ref))) ?? false
    }

    /// P and the inspector's pin control.
    @discardableResult func togglePin(_ tokenID: String) -> Bool {
        guard let t = document?.tokens.semantic.first(where: { $0.id == tokenID }) else { return false }
        return (try? applyTokenEdit(.setPinned(tokenID: tokenID, !t.pinned))) ?? false
    }

    /// Nil when renamed (or unchanged), else the sentence the name field shows under it.
    func renameRamp(_ rampID: String, to name: String) -> String? {
        guard let r = document?.tokens.ramps.first(where: { $0.id == rampID }) else { return nil }
        guard name != r.name else { return nil }
        return refusal { try applyTokenEdit(.renameRamp(rampID: rampID, to: name)) }
    }

    func renameToken(_ tokenID: String, to name: String) -> String? {
        guard let t = document?.tokens.semantic.first(where: { $0.id == tokenID }) else { return nil }
        guard name != t.name else { return nil }
        return refusal { try applyTokenEdit(.renameToken(tokenID: tokenID, to: name)) }
    }

    private func refusal(_ edit: () throws -> Bool) -> String? {
        do {
            _ = try edit()
            return nil
        } catch let e as TokenError {
            return e.message
        } catch {
            return String(describing: error)
        }
    }

    /// The step's colour with one value changed, from the document's ramp (not a preview).
    func overrideColour(_ ref: StepRef, _ value: ToneValue, _ v: Double) -> OKLCH? {
        guard let r = document?.tokens.ramps.first(where: { $0.id == ref.rampID }), r.stepIndices.contains(ref.step)
        else { return nil }
        var c = r.color(at: ref.step)
        switch value {
        case .lightness: c.L = v
        case .chroma: c.C = v
        case .hue: c.h = v
        }
        return c
    }

    /// A step's ruler being dragged: shown, not recorded.
    func previewOverride(_ ref: StepRef, _ value: ToneValue, _ v: Double) {
        guard let doc = document, let c = overrideColour(ref, value, v), !refusesEditWhilePreviewingHistory() else { return }
        tokenPreview = try? doc.tokens.setOverride(rampID: ref.rampID, step: ref.step, c)
    }

    /// The end of the drag: one setOverride (mapped to sRGB by the token system).
    @discardableResult func commitOverride(_ ref: StepRef, _ value: ToneValue, _ v: Double) -> Bool {
        tokenPreview = nil
        guard let c = overrideColour(ref, value, v) else { return false }
        return (try? applyTokenEdit(.setOverride(rampID: ref.rampID, step: ref.step, c))) ?? false
    }

    @discardableResult func clearOverride(_ ref: StepRef) -> Bool {
        (try? applyTokenEdit(.clearOverride(rampID: ref.rampID, step: ref.step))) ?? false
    }

    // MARK: Ramp settings (screen 66)

    /// Steps 9, 11 or 13: one change; refs on the ramp move to the nearest lightness (doc 05, 3.3).
    @discardableResult func setRampSteps(_ rampID: String, _ steps: RampSteps) -> Bool {
        tokenPreview = nil
        let done = (try? applyTokenEdit(.setRampSteps(rampID: rampID, steps))) ?? false
        // A selected step past the new end follows to the last step.
        if case .step(let ref) = systemizeSelection, ref.rampID == rampID, ref.step >= steps.rawValue {
            systemizeSelection = .step(StepRef(rampID: rampID, step: steps.rawValue - 1))
        }
        return done
    }

    @discardableResult func setRampStepNames(_ rampID: String, _ names: StepNames) -> Bool {
        tokenPreview = nil
        return (try? applyTokenEdit(.setRampStepNames(rampID: rampID, names))) ?? false
    }

    /// The Chroma in the lights ruler being dragged: shown, not recorded.
    func previewRampChroma(_ rampID: String, _ amount: Double) {
        guard let doc = document, !refusesEditWhilePreviewingHistory() else { return }
        tokenPreview = try? doc.tokens.setRampChromaInLights(rampID: rampID, amount)
    }

    /// The end of the drag (or a stepper press): one change.
    @discardableResult func commitRampChroma(_ rampID: String, _ amount: Double) -> Bool {
        tokenPreview = nil
        return (try? applyTokenEdit(.setRampChromaInLights(rampID: rampID, amount))) ?? false
    }

    /// Warm the darks: on is `RampSettings.warmOn`, off is 0; one change.
    @discardableResult func setRampWarm(_ rampID: String, _ on: Bool) -> Bool {
        tokenPreview = nil
        return (try? applyTokenEdit(.setRampWarmDarks(rampID: rampID, on ? RampSettings.warmOn : 0))) ?? false
    }
}

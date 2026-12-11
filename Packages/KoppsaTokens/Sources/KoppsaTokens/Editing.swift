import Foundation
import KoppsaColor
import KoppsaEngine

extension TokenSystem {
    /// Never allowed as ramp names (doc 05, 3.2).
    public static let reservedRampNames: Set<String> = [
        "neutral", "bg", "page", "surface", "border", "line", "text", "fg", "accent", "focus", "ring",
        "success", "warning", "danger", "info", "white", "black",
    ]
    public static let rampNameLength = 2...24
    public static let tokenNameLength = 2...48

    // MARK: - Name rules

    /// Lowercase letters, digits and single hyphens, starting with a letter, not ending with a hyphen.
    static func partProblem(_ s: String, first: Bool) -> String? {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
        if s.isEmpty { return "a dot needs a name part on both sides" }
        if !s.allSatisfy(allowed.contains) { return "use only lowercase letters, digits and hyphens" }
        // Safe: s is checked not empty above.
        if first, !(s.first!.isLetter) { return "start with a letter" }
        if s.first == "-" { return "a hyphen can’t start a name part" }
        if s.last == "-" { return "don’t end with a hyphen" }
        if s.contains("--") { return "use single hyphens only" }
        return nil
    }

    /// Why a ramp name breaks the rules (not checking uniqueness), nil when it is fine.
    static func rampNameProblem(_ name: String) -> TokenError? {
        if let p = partProblem(name, first: true) { return .invalidName(name, reason: p) }
        if !rampNameLength.contains(name.count) { return .invalidName(name, reason: "use 2 to 24 characters") }
        if reservedRampNames.contains(name) { return .reservedName(name) }
        if name.hasSuffix(fillSuffix) { return .fillName(name) }
        return nil
    }

    /// Why a token name breaks the rules (not checking uniqueness): the ramp characters plus dots for grouping.
    static func tokenNameProblem(_ name: String) -> TokenError? {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        for (k, part) in parts.enumerated() {
            if let p = partProblem(part, first: k == 0) { return .invalidName(name, reason: p) }
        }
        if !tokenNameLength.contains(name.count) { return .invalidName(name, reason: "use 2 to 48 characters") }
        return nil
    }

    // MARK: - Lookup

    func rampIndex(_ id: String) throws -> Int {
        guard let i = ramps.firstIndex(where: { $0.id == id }) else { throw TokenError.unknownRamp(id) }
        return i
    }

    func tokenIndex(_ id: String) throws -> Int {
        guard let i = semantic.firstIndex(where: { $0.id == id }) else { throw TokenError.unknownToken(id) }
        return i
    }

    func check(_ ref: StepRef) throws {
        let i = try rampIndex(ref.rampID)
        guard ramps[i].stepIndices.contains(ref.step) else { throw TokenError.stepOutOfRange(ref.step) }
    }

    // MARK: - Resolving

    /// The colour a step reference stands for; an override wins over the computed step.
    public func resolve(_ ref: StepRef) throws -> OKLCH {
        if let derived = derivedColour(ref) { return derived }
        try check(ref)
        return ramps[try rampIndex(ref.rampID)].color(at: ref.step)
    }

    public func resolve(tokenID: String, mode: Mode) throws -> OKLCH {
        try resolve(semantic[try tokenIndex(tokenID)].ref(mode))
    }

    // MARK: - Ramps

    public func rename(rampID: String, to name: String) throws -> TokenSystem {
        let i = try rampIndex(rampID)
        guard ramps[i].kind != .neutral else { throw TokenError.neutralRename }
        if let problem = Self.rampNameProblem(name) { throw problem }
        guard !ramps.contains(where: { $0.id != rampID && $0.name == name }) else { throw TokenError.duplicateName(name) }
        var copy = self
        copy.ramps[i].name = name
        copy.ramps[i].userNamed = true
        copy.enforce()
        return copy
    }

    /// Hand-edits a step (doc 02, 11.5). The colour is mapped to sRGB, the ramp is recomputed with the step as an
    /// extra anchor, and the stored override is the step as placed (clamped when it broke the lightness order).
    public func setOverride(rampID: String, step: Int, _ color: OKLCH) throws -> TokenSystem {
        let i = try rampIndex(rampID)
        guard ramps[i].stepIndices.contains(step) else { throw TokenError.stepOutOfRange(step) }
        var ramp = ramps[i]
        ramp.overrides[step] = color.isInGamut(.sRGB) ? color : color.mapped(to: .sRGB)
        ramp.steps = ramp.computedSteps()
        ramp.overrides[step] = ramp.steps[step]
        var copy = self
        copy.ramps[i] = ramp
        copy.enforce()
        return copy
    }

    public func clearOverride(rampID: String, step: Int) throws -> TokenSystem {
        let i = try rampIndex(rampID)
        guard ramps[i].stepIndices.contains(step) else { throw TokenError.stepOutOfRange(step) }
        guard ramps[i].overrides[step] != nil else { throw TokenError.noOverride(rampID: rampID, step: step) }
        var ramp = ramps[i]
        ramp.overrides[step] = nil
        ramp.steps = ramp.computedSteps()
        var copy = self
        copy.ramps[i] = ramp
        copy.enforce()
        return copy
    }

    // MARK: - Ramp settings (doc 05 3.3, doc 02 11.8, doc 07 screen 66)

    /// The ramp with new settings, its steps recomputed and enforcement rerun.
    func withSettings(rampID: String, _ change: (inout RampSettings) -> Void) throws -> TokenSystem {
        let i = try rampIndex(rampID)
        var copy = self
        change(&copy.ramps[i].settings)
        copy.ramps[i].steps = copy.ramps[i].computedSteps()
        copy.enforce()
        return copy
    }

    public func setRampStepNames(rampID: String, _ names: StepNames) throws -> TokenSystem {
        try withSettings(rampID: rampID) { $0.names = names }
    }

    /// Chroma in the lights, clamped to 0...1.
    public func setRampChromaInLights(rampID: String, _ amount: Double) throws -> TokenSystem {
        try withSettings(rampID: rampID) { $0.chromaInLights = min(max(amount, 0), 1) }
    }

    /// Warm the darks, clamped to 0...1 (the switch uses 0 and `RampSettings.warmOn`).
    public func setRampWarmDarks(rampID: String, _ amount: Double) throws -> TokenSystem {
        try withSettings(rampID: rampID) { $0.warmDarks = min(max(amount, 0), 1) }
    }

    /// The index in `to` for an index in `from`: the step of the same engine name, else the step whose target
    /// lightness is closest (a tie goes to the darker step).
    static func remap(_ index: Int, from: RampSteps, to: RampSteps) -> Int {
        guard from != to else { return index }
        if let same = to.names.firstIndex(of: from.names[index]) { return same }
        let L = from.targets[index]
        var best = 0
        for j in to.targets.indices where abs(to.targets[j] - L) <= abs(to.targets[best] - L) { best = j }
        return best
    }

    /// A default ref's step (an 11-step index from the doc 05 section 4 table) on a ramp of `count` steps, by rank:
    /// light mode counts from the lightest step, dark mode mirrors from the darkest. The proportional position is
    /// rounded toward the 11-step index, so the steps next to the counting end stay distinct (bg, surface,
    /// surface.strong on 9 steps are the first three).
    public static func rankStep(_ index: Int, mode: Mode, count: Int) -> Int {
        let last = count - 1
        func toward(_ k: Int) -> Int {
            let p = Double(k) * Double(last) / 10
            let r = Double(k) < p ? p.rounded(.down) : p.rounded(.up)
            return min(max(Int(r), 0), last)
        }
        return mode == .light ? toward(index) : last - toward(10 - index)
    }

    /// The index of the step closest in lightness to L; a tie goes to the darker step.
    static func nearestStep(L: Double, in steps: [OKLCH]) -> Int {
        var best = 0
        for j in steps.indices where abs(steps[j].L - L) <= abs(steps[best].L - L) { best = j }
        return best
    }

    /// The ramp at another step count: anchors and overrides keep their engine step name, else take the step of
    /// nearest target lightness; an override that lands on an anchor or another edit is dropped (reported by name).
    static func restepped(_ ramp: Ramp, to steps: RampSteps) -> (ramp: Ramp, dropped: [Int]) {
        let from = ramp.settings.steps
        var settings = ramp.settings
        settings.steps = steps
        var anchors = [Int: Tone]()
        let baseStep: Int?
        if case .anchor(let s) = ramp.base { baseStep = s } else { baseStep = nil }
        let order = (baseStep.map { [$0] } ?? []) + ramp.anchors.keys.filter { $0 != baseStep }.sorted()
        for i in order {
            let j = remap(i, from: from, to: steps)
            if anchors[j] == nil { anchors[j] = ramp.anchors[i] }
        }
        var overrides = [Int: OKLCH](), dropped = [Int]()
        for i in ramp.overrides.keys.sorted() {
            let j = remap(i, from: from, to: steps)
            if anchors[j] == nil && overrides[j] == nil { overrides[j] = ramp.overrides[i] } else { dropped.append(i) }
        }
        let base: RampBase
        switch ramp.base {
        case .anchor(let s): base = .anchor(step: remap(s, from: from, to: steps))
        case .neutral: base = ramp.base
        }
        var out = Ramp(id: ramp.id, name: ramp.name, kind: ramp.kind, anchors: anchors, overrides: overrides, base: base,
                       userNamed: ramp.userNamed, settings: settings)
        // Overrides are stored as placed (setOverride).
        for i in out.overrides.keys { out.overrides[i] = out.steps[i] }
        return (out, dropped)
    }

    /// Changes a ramp's step count. A mode the designer set (pinned tokens included) moves to the new step whose
    /// lightness is closest to its old step's (a tie goes to the darker step), with a notice when the step's name
    /// changes; a default mode takes its section 4 default by rank (`rankStep`) (doc 05, 3.3).
    public func setRampSteps(rampID: String, _ steps: RampSteps) throws -> TokenSystem {
        let i = try rampIndex(rampID)
        let old = ramps[i]
        guard old.settings.steps != steps else { return self }
        let (ramp, dropped) = Self.restepped(old, to: steps)
        var copy = self
        copy.ramps[i] = ramp
        var notices = [Notice]()
        for s in dropped {
            notices.append(Notice(kind: .overrideDropped,
                                  message: "\(ramp.name) \(old.stepNumbers[s]) override dropped because \(ramp.name) now has \(steps.rawValue) steps"))
        }
        // Safe: the default token list is a constant with unique IDs.
        let defaults = Dictionary(uniqueKeysWithValues: Self.defaultTokens(accent: "").map { ($0.id, $0) })
        for k in copy.semantic.indices {
            for mode in Mode.allCases {
                let ref = copy.semantic[k].ref(mode)
                guard ref.rampID == rampID, old.stepIndices.contains(ref.step) else { continue }
                let token = copy.semantic[k]
                if !token.userSet(mode), Self.customNumber(token.id) == nil, let d = defaults[token.id] {
                    let j = Self.rankStep(d.ref(mode).step, mode: mode, count: steps.rawValue)
                    switch mode {
                    case .light: copy.semantic[k].light = StepRef(rampID: rampID, step: j)
                    case .dark: copy.semantic[k].dark = StepRef(rampID: rampID, step: j)
                    }
                    continue
                }
                let j = Self.nearestStep(L: old.color(at: ref.step).L, in: ramp.stepIndices.map { ramp.color(at: $0) })
                let moved = StepRef(rampID: rampID, step: j)
                switch mode {
                case .light: copy.semantic[k].light = moved
                case .dark: copy.semantic[k].dark = moved
                }
                let from = old.stepNumbers[ref.step], to = ramp.stepNumbers[j]
                guard from != to else { continue }
                let message = "\(copy.semantic[k].name) moved from \(from) to \(to) because \(ramp.name) now has \(steps.rawValue) steps"
                if !notices.contains(where: { $0.message == message }) { notices.append(Notice(kind: .stepsChanged, message: message)) }
            }
        }
        copy.notices = copy.notices.filter { !$0.kind.isEnforcement } + notices
        copy.enforce()
        return copy
    }

    // MARK: - Semantic tokens

    /// Points the token at another step in one mode and marks that mode as user-set.
    public func repoint(tokenID: String, mode: Mode, to ref: StepRef) throws -> TokenSystem {
        let i = try tokenIndex(tokenID)
        try check(ref)
        var copy = self
        switch mode {
        case .light: copy.semantic[i].light = ref; copy.semantic[i].userSetLight = true
        case .dark: copy.semantic[i].dark = ref; copy.semantic[i].userSetDark = true
        }
        copy.enforce()
        return copy
    }

    /// The token's contrast target (nil for none), then enforcement again (doc 05, 4.1).
    public func setTarget(tokenID: String, _ target: Double?) throws -> TokenSystem {
        let i = try tokenIndex(tokenID)
        var copy = self
        copy.semantic[i].target = target
        copy.enforce()
        return copy
    }

    /// The tokens it is measured against (each must exist), then enforcement again (doc 05, 4.1).
    public func setMeasuredAgainst(tokenID: String, _ ids: [String]) throws -> TokenSystem {
        let i = try tokenIndex(tokenID)
        for id in ids where !semantic.contains(where: { $0.id == id }) { throw TokenError.unknownMeasuredAgainst(id) }
        var copy = self
        copy.semantic[i].measuredAgainst = ids
        copy.enforce()
        return copy
    }

    public func setPinned(tokenID: String, _ pinned: Bool) throws -> TokenSystem {
        let i = try tokenIndex(tokenID)
        var copy = self
        copy.semantic[i].pinned = pinned
        copy.enforce()
        return copy
    }

    public func renameToken(tokenID: String, to name: String) throws -> TokenSystem {
        let i = try tokenIndex(tokenID)
        if let problem = Self.tokenNameProblem(name) { throw problem }
        guard !semantic.contains(where: { $0.id != tokenID && $0.name == name }) else { throw TokenError.duplicateName(name) }
        var copy = self
        copy.semantic[i].name = name
        copy.enforce()
        return copy
    }

    /// Adds a custom token with the ID "custom-N" (N one more than the highest so far); it is appended last.
    public func addToken(name: String, light: StepRef, dark: StepRef, target: Double?, measuredAgainst: [String]) throws -> TokenSystem {
        if let problem = Self.tokenNameProblem(name) { throw problem }
        guard !semantic.contains(where: { $0.name == name }) else { throw TokenError.duplicateName(name) }
        try check(light)
        try check(dark)
        for id in measuredAgainst where !semantic.contains(where: { $0.id == id }) {
            throw TokenError.unknownMeasuredAgainst(id)
        }
        let n = semantic.compactMap { $0.id.hasPrefix("custom-") ? Int($0.id.dropFirst(7)) : nil }.max() ?? 0
        var copy = self
        copy.semantic.append(SemanticToken(id: "custom-\(n + 1)", name: name, light: light, dark: dark, target: target,
                                           measuredAgainst: measuredAgainst, userSetLight: true, userSetDark: true))
        copy.enforce()
        return copy
    }
}

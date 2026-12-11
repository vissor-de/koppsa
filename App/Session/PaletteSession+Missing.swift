import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import KoppsaTopic

/// One suggestion on the What's missing card (screen 15).
struct MissingSuggestionModel: Hashable, Sendable, Identifiable {
    let index: Int
    let suggestion: Suggestion
    /// "Signal" for the signal rule; otherwise the tone's name from the naming data.
    let name: String
    /// The engine's rule in plain words.
    let reason: String
    /// The tone as it would show under the dials.
    let colour: OKLCH
    /// "#0d2272".
    let hex: String
    /// "L 0.30".
    let lightness: String
    /// The displayed palette with the tone added, in the order the addition puts it.
    let strip: [OKLCH]
    /// The hex and lightness ink on the swatch (D83): the palette's tone with the highest contrast against it, as
    /// the tone cards choose their text colour.
    var ink: OKLCH = OKLCH(L: 1, C: 0, h: 0)

    /// The tone card rule (IterateCard.cards): the colour among `others` with the highest WCAG ratio to `colour`.
    static func ink(for colour: OKLCH, among others: [OKLCH]) -> OKLCH {
        others.max { WCAG.ratio($0, colour) < WCAG.ratio($1, colour) } ?? colour
    }
    var id: Int { index }
}

/// The What's missing card: its count line and up to three suggestions.
struct WhatsMissingModel: Hashable, Sendable {
    /// "3 gaps found in Fuji dawn".
    let subtitle: String
    let suggestions: [MissingSuggestionModel]
}

/// Split (screen 57): what the inspector shows while a split previews.
struct SplitState: Hashable, Sendable {
    let toneID: UUID
    var mode: SplitMode
    /// Screen 57's Distance ruler (KoppsaEngine's `Palette.splitDistance` by default).
    var distance = Palette.splitDistance

    /// The operation as recorded: the default distance is left out, as before H10.
    var operation: OperationKind {
        .split(toneID: toneID, mode: mode, distance: distance == Palette.splitDistance ? nil : distance)
    }
}

/// The bracket over the two new tones while a split previews (screen 57: "Split from Fuji").
struct SplitBracket: Hashable, Sendable {
    let title: String
    /// Index of the first new tone among the cards.
    let first: Int
    let count: Int
}

struct SplitModel: Hashable, Sendable {
    /// "Fuji into two".
    let title: String
    let mode: SplitMode
    /// The two resulting tones, displayed, the lighter first as screen 57 draws them (display order only).
    let results: [OKLCH]
    /// The displayed palette before and after.
    let before: [OKLCH]
    let after: [OKLCH]
    let distance: Double
    /// The two results in palette order, for the Distance ruler's bar.
    let bar: [OKLCH]
    /// The card under the ruler, built from the split (screen 57's sentences).
    let explanation: String
}

extension SplitMode {
    /// The segment titles (screen 57).
    var title: String {
        switch self {
        case .lightness: "Lightness"
        case .hue: "Hue"
        case .chroma: "Chroma"
        }
    }
}

extension PaletteSession {
    // MARK: What's missing (doc 02, 7.8; screen 15)

    private var missingSuggestions: [Suggestion] {
        guard let base = document?.palette else { return [] }
        return WhatsMissing.suggestions(for: base)
    }

    /// The header button and W work only when the engine has something to suggest.
    var canShowWhatsMissing: Bool { !missingSuggestions.isEmpty }

    var whatsMissing: WhatsMissingModel? {
        guard whatsMissingOpen, let doc = document else { return nil }
        let base = doc.palette
        let shownBase = base.displayed
        let list = WhatsMissing.suggestions(for: base)
        let models = list.enumerated().compactMap { i, s -> MissingSuggestionModel? in
            guard let added = try? base.adding(s) else { return nil }
            let shown = added.displayed
            let newID = added.tones.first { t in !base.tones.contains { $0.id == t.id } }?.id
            let colour = shown.tones.first { $0.id == newID }?.color ?? s.color
            let name: String
            if case .signal = s.kind { name = "Signal" } else { name = toneName(Tone(color: s.color, weight: 0)) }
            return MissingSuggestionModel(index: i, suggestion: s, name: name, reason: reason(s, base: base, shown: shownBase),
                                          colour: colour, hex: displayHex(colour), lightness: "L \(NumberFormat.fixed(colour.L, 2))",
                                          strip: shown.tones.map(\.color),
                                          ink: MissingSuggestionModel.ink(
                                              for: colour, among: shown.tones.filter { $0.id != newID }.map(\.color)))
        }
        let n = models.count
        return WhatsMissingModel(subtitle: "\(n) \(n == 1 ? "gap" : "gaps") found in \(doc.name)", suggestions: models)
    }

    /// The rule behind a suggestion, in plain words. Lightness gap and signal follow screen 15's sentences; the
    /// other rules of doc 02 7.8 get a sentence of the same kind.
    private func reason(_ s: Suggestion, base: Palette, shown: Palette) -> String {
        func tone(_ id: UUID) -> (name: String, L: Double)? {
            guard let i = base.tones.firstIndex(where: { $0.id == id }) else { return nil }
            return (toneName(base.tones[i]), shown.tones[i].color.L)
        }
        switch s.kind {
        case .lightnessGap(let lighter, let darker):
            guard let a = tone(lighter), let b = tone(darker) else { break }
            return "Nothing sits between \(a.name) and \(b.name). Lightness jumps from \(NumberFormat.fixed(a.L, 2)) to \(NumberFormat.fixed(b.L, 2))."
        case .signal(let near):
            guard let a = tone(near) else { break }
            return "\(a.name) is close to red, so errors would look like part of the palette. A cleaner red keeps them apart."
        case .darkAnchor:
            return "Nothing is dark enough to hold text and edges. A deep tone anchors the palette."
        case .lightGround:
            return "Nothing is light enough to sit behind text. A light ground gives the palette room."
        case .neutral:
            return "Every tone carries colour. A quiet neutral lets the others stand out."
        case .accent:
            return "No tone stands out against the background. An accent from the other side of the wheel gives it a focus."
        case .narrowRange:
            return "The tones sit close together in lightness. A tone further out widens the range."
        case .manual:
            break
        }
        return ""
    }

    /// W and the header button: open when there is something to suggest, close when open.
    func toggleWhatsMissing() {
        if whatsMissingOpen { closeWhatsMissing() } else if canShowWhatsMissing { whatsMissingOpen = true }
    }

    /// Close: any suggestion tried in place goes too.
    func closeWhatsMissing() {
        cancelMissingTry()
        whatsMissingOpen = false
    }

    /// Try in place: the palette with the suggestion added, not recorded. Trying it again takes it back.
    func tryMissing(_ index: Int) {
        let list = missingSuggestions
        guard list.indices.contains(index) else { return }
        if missingTryIndex == index { cancelMissingTry(); return }
        preview(.addSuggestion(list[index]))
        missingTryIndex = index
    }

    func cancelMissingTry() {
        guard missingTryIndex != nil else { return }
        missingTryIndex = nil
        previewPalette = nil
    }

    /// Add: the suggestion as one change; the card closes.
    @discardableResult func addMissing(_ index: Int) -> Bool {
        let list = missingSuggestions
        guard list.indices.contains(index) else { return false }
        let done = commit(.addSuggestion(list[index]))
        if done { whatsMissingOpen = false }
        return done
    }

    // MARK: Add tone (⌘=; Group 7B)

    /// Add tone stops at seven: the most the drawn layout (screen 56) holds.
    nonisolated static let addToneLimit = 7
    static let addToneLimitReason = "7 tones is the most"

    /// The tone Add tone adds: What's missing's top suggestion, else a tone in the middle of the widest lightness
    /// gap (or past the ends, whichever is wider), so there is always one while there is room.
    var addToneSuggestion: Suggestion? {
        guard let base = document?.palette, base.tones.count < Self.addToneLimit else { return nil }
        return WhatsMissing.suggestions(for: base).first ?? Self.gapFiller(for: base)
    }

    /// The middle of the widest gap in lightness between neighbouring tones, counting the room above the lightest
    /// (to 0.97) and below the darkest (to 0.15); chroma and hue from the tone nearest the gap.
    nonisolated static func gapFiller(for palette: Palette) -> Suggestion {
        let sorted = palette.tones.sorted { $0.color.L < $1.color.L }
        // Safe: a Palette always has at least one tone.
        var best = (width: sorted[0].color.L - 0.15, L: (sorted[0].color.L + 0.15) / 2, near: sorted[0])
        for (a, b) in zip(sorted, sorted.dropFirst()) where b.color.L - a.color.L > best.width {
            best = (b.color.L - a.color.L, (a.color.L + b.color.L) / 2, a)
        }
        let top = sorted[sorted.count - 1]
        if 0.97 - top.color.L > best.width { best = (0.97 - top.color.L, (top.color.L + 0.97) / 2, top) }
        let c = OKLCH(L: best.L, C: best.near.color.C, h: best.near.color.h)
        return Suggestion(kind: .manual, color: c.isInGamut(.sRGB) ? c : c.mapped(to: .sRGB))
    }

    var canAddTone: Bool { addToneUnavailableReason == nil }

    /// Why Add tone can't run now, for its tooltip; nil when it can.
    var addToneUnavailableReason: String? {
        guard let base = document?.palette else { return "Open a palette to add a tone" }
        return base.tones.count >= Self.addToneLimit ? Self.addToneLimitReason : nil
    }

    /// The + tile, ⌘=, Palette > Add tone and the ⌘K row: the suggested tone as one change, unnamed (the namer names
    /// it), unlocked, and selected.
    @discardableResult func addBestTone() -> Bool {
        guard canAddTone, let before = document?.palette, let s = addToneSuggestion else { return false }
        closeWhatsMissing()
        guard commit(.addSuggestion(s)), let added = document?.palette.tones.first(where: { t in
            !before.tones.contains { $0.id == t.id }
        }) else { return false }
        select(added.id)
        return true
    }

    // MARK: Split (doc 02, 7.5; screen 57)

    /// One unlocked tone selected, and room for one more tone.
    var canSplit: Bool { splitUnavailableReason(singleSelection) == nil }

    /// Why a tone cannot be split (D52), for the menus' tooltips; nil when it can.
    func splitUnavailableReason(_ id: UUID?) -> String? {
        guard let id, let base = document?.palette, let t = base.tones.first(where: { $0.id == id }) else {
            return "Select one tone to split it"
        }
        if t.locked { return "Unlock the tone to split it" }
        if base.tones.count >= Palette.toneRange.upperBound {
            return "\(Palette.toneRange.upperBound) tones is the most"
        }
        return nil
    }

    /// The tone menu's Split into two: that tone alone, whatever else was selected (D52).
    func splitTone(_ id: UUID) {
        guard splitUnavailableReason(id) == nil else { return }
        select(id)
        beginSplit()
    }

    /// Starts a split of the selected tone by lightness (the engine's default), previewing it.
    func beginSplit() {
        guard canSplit, let id = singleSelection else { return }
        showSplit(SplitState(toneID: id, mode: .lightness))
    }

    func setSplitMode(_ mode: SplitMode) {
        guard var state = splitState else { return }
        state.mode = mode
        showSplit(state)
    }

    /// The Distance ruler: rounded to its step, kept in its range, previewed live; Keep split records it.
    func setSplitDistance(_ distance: Double) {
        guard var state = splitState else { return }
        let range = Palette.splitDistanceRange, step = Palette.splitDistanceStep
        let stepped = ((min(max(distance, range.lowerBound), range.upperBound)) / step).rounded() * step
        state.distance = (stepped * 100).rounded() / 100
        guard state != splitState else { return }
        showSplit(state)
    }

    private func showSplit(_ state: SplitState) {
        // A new mode or distance replaces the split's own preview: not an edit that ends it (D77).
        splitState = nil
        preview(state.operation)
        splitState = previewPalette == nil ? nil : state
    }

    /// Screen 57's bracket over the two new tones.
    var splitBracket: SplitBracket? {
        guard let state = splitState, let base = document?.palette, let shown = previewPalette,
              let tone = base.tones.first(where: { $0.id == state.toneID }),
              let first = shown.tones.firstIndex(where: { $0.id == state.toneID }) else { return nil }
        return SplitBracket(title: "Split from \(toneName(tone))", first: first, count: 2)
    }

    /// Fewer tones on screen 57 takes the split back (Merge back); More tones is drawn inactive there.
    var canFewerTones: Bool { splitState != nil }
    var canMoreTones: Bool { false }

    func fewerTones() { cancelSplit() }

    /// Keep split: one change, and the first new tone selected (Audit 2, I5, decided: the tone inspector shows it).
    @discardableResult func keepSplit() -> Bool {
        guard let state = splitState, let before = document?.palette else { return false }
        guard commit(state.operation), let after = document?.palette else { return false }
        let ids = after.tones.map(\.id).filter { $0 == state.toneID || !before.tones.map(\.id).contains($0) }
        selection = Array(ids.prefix(1))
        selectionBefore = nil
        return true
    }

    /// Merge back, Close and esc: the palette exactly as before.
    func cancelSplit() {
        guard splitState != nil else { return }
        splitState = nil
        previewPalette = nil
    }

    var splitModel: SplitModel? {
        guard let state = splitState, let base = document?.palette, let preview = previewPalette,
              let tone = base.tones.first(where: { $0.id == state.toneID }) else { return nil }
        let ids = Set(base.tones.map(\.id))
        let shown = preview.displayed
        let pair = shown.tones.filter { $0.id == state.toneID || !ids.contains($0.id) }
        let results = pair.map(\.color)
        let total = base.tones.reduce(0) { $0 + $1.weight }
        let share = total > 0 ? tone.weight / total : 0
        let explanation = Self.splitExplanation(name: toneName(tone), share: share, source: base.source, mode: state.mode,
                                                pair: results, others: shown.tones.filter { t in !pair.contains { $0.id == t.id } }
                                                    .map { t in (toneName(base.tones.first { $0.id == t.id } ?? t), t.color) })
        return SplitModel(title: "\(toneName(tone)) into two", mode: state.mode, results: results.sorted { $0.L > $1.L },
                          before: base.displayed.tones.map(\.color), after: shown.tones.map(\.color),
                          distance: state.distance, bar: results, explanation: explanation)
    }

    /// Screen 57's card in its own pattern ("Fuji covered almost half the photo, so one tone was doing two jobs.
    /// The light half suits accents, the deep half fills the gap above Night."), with the real numbers.
    static func splitExplanation(name: String, share: Double, source: Source, mode: SplitMode, pair: [OKLCH],
                                 others: [(String, OKLCH)]) -> String {
        let whole: String = if case .image = source { "photo" } else { "palette" }
        let first = "\(name) covered \(Int((share * 100).rounded()))% of the \(whole), so one tone was doing two jobs."
        guard pair.count == 2 else { return first }
        let f2 = { (v: Double) in String(format: "%.2f", v) }
        let f3 = { (v: Double) in String(format: "%.3f", v) }
        switch mode {
        // Safe (all three cases): pair.count == 2 is checked above.
        case .lightness:
            let light = pair.max { $0.L < $1.L }!, deep = pair.min { $0.L < $1.L }!
            // The tone just below the deep half, if any.
            let below = others.filter { $0.1.L < deep.L }.max { $0.1.L < $1.1.L }
            let deepPart = below.map { "the deep half (L \(f2(deep.L))) fills the gap above \($0.0)" }
                ?? "the deep half (L \(f2(deep.L))) becomes the darkest tone"
            return first + " The light half (L \(f2(light.L))) suits accents, \(deepPart); they sit \(f2(light.L - deep.L)) apart."
        case .hue:
            let warmer = pair.min { abs(Hue.difference(from: $0.h, to: Alternatives.warmPole)) < abs(Hue.difference(from: $1.h, to: Alternatives.warmPole)) }!
            let cooler = pair.first { $0 != warmer } ?? pair[1]
            let gap = abs(Hue.difference(from: warmer.h, to: cooler.h))
            return first + " The warmer half (\(String(format: "%.0f", warmer.h))°) and the cooler half (\(String(format: "%.0f", cooler.h))°) sit \(String(format: "%.0f", gap))° apart."
        case .chroma:
            let vivid = pair.max { $0.C < $1.C }!, muted = pair.min { $0.C < $1.C }!
            return first + " The vivid half (C \(f3(vivid.C))) and the muted half (C \(f3(muted.C))) sit \(f3(vivid.C - muted.C)) apart."
        }
    }
}

import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import KoppsaTopic

// MARK: Inspector models

/// The tone inspector (screen 14): place, name, values in the design's format, contrast against the others, lock.
struct ToneInspectorModel: Hashable, Sendable {
    enum Grade: Hashable, Sendable {
        /// 4.5:1 and up.
        case aa
        /// 3:1 and up: large text only.
        case aaLarge
        case no

        var title: String {
            switch self {
            case .aa: "AA"
            case .aaLarge: "AA18"
            case .no: "no"
            }
        }

        init(_ ratio: Double) { self = ratio >= 4.5 ? .aa : (ratio >= 3 ? .aaLarge : .no) }
    }

    struct Against: Hashable, Sendable, Identifiable {
        let id: UUID
        let name: String
        let colour: OKLCH
        /// "7.44".
        let ratio: String
        let grade: Grade
    }

    let id: UUID
    /// "Tone 4 of 5".
    let position: String
    let name: String
    let colour: OKLCH
    let before: OKLCH
    /// "#1f40b6".
    let hex: String
    /// "0.431", "0.1898", "266.0°".
    let lightness: String
    let chroma: String
    let hue: String
    /// "43.1% 0.190 266.0".
    let lch: String
    /// "0.195 0.291 0.361".
    let p3: String
    let against: [Against]
    let locked: Bool
    /// The gamut flag (doc 02 5.4, doc 06 4.6): "in sRGB", "P3 only" or "Out of gamut", for the tone as stored;
    /// the swatch shows the colour mapped to sRGB.
    var gamut: String = "in sRGB"

    static func gamutFlag(_ c: OKLCH) -> String {
        switch c.gamutStatus {
        case .sRGB: "in sRGB"
        case .p3Only: "P3 only"
        case .outOfGamut: "Out of gamut"
        }
    }
}

/// The palette inspector (screen 13): name, origin, mood signature and the WCAG contrast grid.
struct PaletteInspectorModel: Hashable, Sendable {
    struct Bar: Hashable, Sendable {
        let name: String
        let value: String
        let fraction: Double
    }

    struct Cell: Hashable, Sendable {
        let background: OKLCH
        let text: OKLCH
        /// One decimal; nil on the diagonal.
        let ratio: String?
        /// Below 3:1 the design draws the number at 0.35.
        let dimmed: Bool
    }

    let name: String
    /// The image's file name when the palette came from an image (the only origin screen 13 draws).
    let imageFile: String?
    let imageID: UUID?
    let signature: [Bar]
    let tones: [OKLCH]
    /// Row on column: the row's tone behind, the column's tone as text.
    let grid: [[Cell]]
    let changes: Int
    /// The tones that know where they sit in the image (H9b), at those places, in their displayed colours.
    let pins: [ImagePin]
    /// Audit 4, A24: the tones' names, for the grid's VoiceOver labels (by index, as `tones`).
    var toneNames: [String] = []

    /// Audit 4, A24: a cell as VoiceOver hears it, "Dusk on Sand, 4.5 to 1", and "below 3 to 1" when faded.
    static func spoken(_ cell: Cell, row: String, column: String) -> String {
        guard let ratio = cell.ratio else { return "\(row) on itself" }
        return "\(column) on \(row), \(ratio) to 1" + (cell.dimmed ? ", below 3 to 1" : "")
    }

    func toneName(_ i: Int) -> String { toneNames.indices.contains(i) ? toneNames[i] : "Tone \(i + 1)" }
}

/// One alternative on the strip.
struct AlternativeSwatch: Hashable, Sendable, Identifiable {
    /// Its place in `alternativeList`.
    let index: Int
    /// The colour the tone gets.
    let base: OKLCH
    /// How it shows under the dials.
    let shown: OKLCH
    var id: Int { index }
}

/// One row of the strip (screen 14): its name, the candidates left of the current tone, the tone, those right of it.
struct AlternativeRow: Hashable, Sendable, Identifiable {
    let title: String
    let left: [AlternativeSwatch]
    let current: OKLCH
    let right: [AlternativeSwatch]
    var id: String { title }
}

struct AlternativesCache {
    let palette: Palette
    let toneID: UUID
    let rows: [AlternativeRow]
}

/// The Copied toast (screen 58).
/// Audit 2, I66 (decided): the one Copied toast, "Copied ‹thing›", with a swatch only when a colour was copied.
struct CopiedNote: Hashable, Sendable {
    let text: String
    var colour: OKLCH? = nil
}

/// Copy formats (screen 58's menu and screen 14's value rows). Nothing here names the colour maths.
enum ToneCopy {
    enum Format: Hashable, Sendable, CaseIterable {
        case hex, lch, cssVariable, swiftUI, p3
    }

    /// The design's LCH: "43.1% 0.190 266.0".
    static func lch(_ c: OKLCH) -> String {
        "\(NumberFormat.fixed(c.L * 100, 1))% \(NumberFormat.fixed(c.C, 3)) \(NumberFormat.fixed(c.h, 1))"
    }

    /// The inspector's p3 row: "0.195 0.291 0.361".
    static func p3Values(_ c: OKLCH) -> String {
        let e = c.mapped(to: .displayP3).encoded(in: .displayP3)
        return [e.r, e.g, e.b].map { NumberFormat.fixed(min(max($0, 0), 1), 3) }.joined(separator: " ")
    }

    /// "fuji dawn" -> "fuji-dawn".
    static func slug(_ name: String) -> String {
        let parts = name.lowercased().split { !($0.isLetter || $0.isNumber) }
        return parts.isEmpty ? "tone" : parts.joined(separator: "-")
    }

    static func text(_ format: Format, colour c: OKLCH, name: String, uppercaseHex: Bool = false) -> String {
        switch format {
        case .hex: return uppercaseHex ? NumberFormat.hex(c).uppercased() : NumberFormat.hex(c)
        case .lch: return lch(c)
        case .p3: return NumberFormat.displayP3(c)
        case .cssVariable: return "--color-\(slug(name)): \(NumberFormat.hex(c));"
        case .swiftUI:
            let e = c.mapped(to: .sRGB).encoded(in: .sRGB)
            let v = [e.r, e.g, e.b].map { NumberFormat.fixed(min(max($0, 0), 1), 4) }
            return "Color(red: \(v[0]), green: \(v[1]), blue: \(v[2]))"
        }
    }
}

/// Screen 58's right-click menu on a tone card, as drawn.
enum ToneMenu {
    enum Action: Hashable, Sendable {
        case copy(ToneCopy.Format)
        case lock
        case split
        case findSimilar
        case remove
        case toneByTone
    }

    struct Item: Hashable, Sendable {
        let title: String
        let action: Action
        /// A divider is drawn above it.
        var dividerAbove = false
    }

    static let items: [Item] = [
        Item(title: "Tone by tone", action: .toneByTone),
        Item(title: "Copy hex", action: .copy(.hex), dividerAbove: true),
        Item(title: "Copy as LCH", action: .copy(.lch)),
        Item(title: "Copy as CSS variable", action: .copy(.cssVariable)),
        Item(title: "Copy as SwiftUI Color", action: .copy(.swiftUI)),
        Item(title: "Lock tone", action: .lock, dividerAbove: true),
        Item(title: "Split into two", action: .split),
        Item(title: "Find similar in library", action: .findSimilar),
        Item(title: "Remove tone", action: .remove, dividerAbove: true),
    ]
}

extension PaletteSession {
    // MARK: Names

    /// A tone's name: the one the user gave it, else the name its colour gives, told apart from the palette's
    /// other tones (no two share a name).
    func toneName(_ t: Tone) -> String {
        if let name = t.name { return name }
        guard let naming = environment?.naming else { return t.hex.lowercased() }
        return Self.autoToneNames(palette?.displayed.tones ?? [], naming: naming)[t.id]
            ?? PaletteLabel.toneName(t.color, naming: naming)
    }

    /// The names the colours give a palette's unnamed tones, none twice and none a name the user gave another tone.
    nonisolated static func autoToneNames(_ tones: [Tone], naming: Naming) -> [UUID: String] {
        let unnamed = tones.filter { $0.name == nil }
        let names = PaletteLabel.toneNames(unnamed.map(\.color), naming: naming, taken: Set(tones.compactMap(\.name)))
        return Dictionary(zip(unnamed.map(\.id), names), uniquingKeysWith: { a, _ in a })
    }

    /// The one selected tone, if exactly one is selected.
    var singleSelection: UUID? { selection.count == 1 ? selection[0] : nil }

    /// The single selected tone is locked (tone by tone shows its alternatives but cannot swap it; D62).
    var selectedToneLocked: Bool {
        guard let id = singleSelection else { return false }
        return document?.palette.tones.first { $0.id == id }?.locked ?? false
    }

    /// Iterate shows the tone-by-tone layout (screen 14): opened on purpose, with one tone selected.
    var showsToneAlternatives: Bool { toneByTone && singleSelection != nil }

    /// Opens tone by tone for the selected tone (double-click a card, Return, the card's menu, View > Tone by
    /// tone, the command palette). Nothing without exactly one tone selected.
    func openToneByTone() {
        guard singleSelection != nil else { return }
        toneByTone = true
    }

    /// Back to the default layout (cards, ruler, colour map, dials); the selection stays.
    func closeToneByTone() {
        guard toneByTone else { return }
        cancelAlternative()
        toneByTone = false
    }

    func toggleToneByTone() {
        if showsToneAlternatives { closeToneByTone() } else { openToneByTone() }
    }

    /// A click on a tone card (`clickCount` from the event): a double-click opens tone by tone on that tone; a
    /// single click selects it (⌘ adds) and keeps the layout; clicking the tone already shown tone by tone goes
    /// back to the default layout.
    func clickCard(_ id: UUID, adding: Bool = false, clickCount: Int = 1) {
        if clickCount >= 2, !adding {
            select(id)
            openToneByTone()
        } else if !adding, showsToneAlternatives, singleSelection == id {
            closeToneByTone()
        } else {
            select(id, adding: adding)
        }
    }

    /// A click on empty space in Iterate's main panel: no selection, the inspector shows the palette.
    func clickEmptySpace() {
        closeToneByTone()
        clearSelection()
    }

    // MARK: Inspector

    var toneInspector: ToneInspectorModel? {
        guard let id = singleSelection else { return nil }
        let tones = (palette?.displayed.tones ?? [])
        guard let i = tones.firstIndex(where: { $0.id == id }) else { return nil }
        let t = tones[i], c = t.color
        let against = tones.filter { $0.id != id }.map { o in
            let r = WCAG.ratio(o.color, c)
            return ToneInspectorModel.Against(id: o.id, name: toneName(o), colour: o.color,
                                              ratio: NumberFormat.fixed(r, 2), grade: .init(r))
        }
        return ToneInspectorModel(id: id, position: "Tone \(i + 1) of \(tones.count)", name: toneName(t), colour: c,
                                  before: selectionBefore ?? c, hex: displayHex(t.hex),
                                  lightness: NumberFormat.fixed(c.L, 3), chroma: NumberFormat.fixed(c.C, 4),
                                  hue: NumberFormat.fixed(c.h, 1) + "°", lch: ToneCopy.lch(c), p3: ToneCopy.p3Values(c),
                                  against: against, locked: t.locked,
                                  gamut: ToneInspectorModel.gamutFlag(
                                      document?.palette.tones.first { $0.id == id }?.color ?? c))
    }

    var paletteInspector: PaletteInspectorModel? {
        // Audit 2, I5 (decided): the palette inspector whenever the selection is not exactly one tone.
        guard let doc = document, let palette, singleSelection == nil else { return nil }
        let shown = palette.displayed
        let s = shown.signature
        let bars = [
            PaletteInspectorModel.Bar(name: "Lightness", value: NumberFormat.fixed(s.Lmean, 2), fraction: s.Lmean),
            .init(name: "Contrast", value: NumberFormat.fixed(s.contrast, 2), fraction: s.contrast),
            .init(name: "Chroma", value: NumberFormat.fixed(s.Cmean, 3), fraction: s.Cmean / KMetrics.Inspector.signatureChromaMax),
            .init(name: "Temperature", value: KValueFormat(decimals: 2, signed: true).string(s.temperature),
                  fraction: (s.temperature + 1) / 2),
            .init(name: "Hue spread", value: NumberFormat.fixed(s.hueSpread, 2), fraction: s.hueSpread),
        ].map { PaletteInspectorModel.Bar(name: $0.name, value: $0.value, fraction: min(max($0.fraction, 0), 1)) }
        let colours = shown.tones.map(\.color)
        let grid = colours.enumerated().map { r, row in
            colours.enumerated().map { c, col -> PaletteInspectorModel.Cell in
                guard r != c else { return .init(background: row, text: col, ratio: nil, dimmed: false) }
                let ratio = WCAG.ratio(row, col)
                return .init(background: row, text: col, ratio: NumberFormat.fixed(ratio, 1), dimmed: ratio < 3)
            }
        }
        var file: String?, imageID: UUID?
        if case .image(let id, let name) = doc.palette.source { file = name; imageID = id }
        let pins = zip(palette.tones, shown.tones).compactMap { base, t -> ImagePin? in
            guard case .image(_, let p?) = base.origin else { return nil }
            return ImagePin(id: t.id, position: CGPoint(x: p.x, y: p.y), colour: t.color)
        }
        return PaletteInspectorModel(name: doc.name, imageFile: file, imageID: imageID, signature: bars, tones: colours,
                                     grid: grid, changes: history?.plainCount ?? 0, pins: pins,
                                     toneNames: shown.tones.map(toneName))
    }

    /// The inspector's rulers show and set the displayed values: each goes through the dials to the base value
    /// that shows it (H9a for lightness, H9b for chroma and hue).
    enum ToneValue: Hashable, Sendable { case lightness, chroma, hue }

    func toneValueOperation(_ id: UUID, _ value: ToneValue, _ v: Double) -> OperationKind? {
        guard let base = document?.palette, let t = base.tones.first(where: { $0.id == id }), !t.locked else { return nil }
        var c = t.color
        switch value {
        case .lightness:
            guard let L = DialInverse.baseLightness(for: v, tone: id, in: base) else { return nil }
            c.L = L
        case .chroma:
            guard let C = DialInverse.baseChroma(for: v, tone: id, in: base) else { return nil }
            c.C = C
        case .hue:
            guard let h = DialInverse.baseHue(for: v, tone: id, in: base) else { return nil }
            c.h = h
        }
        return .setColor(toneID: id, color: c)
    }

    /// The colour map's drag in either view: `value.r` is chroma (Chroma view) or lightness (Light view).
    func mapOperation(_ id: UUID, _ value: (r: Double, h: Double), view: ColourMapGeometry.View) -> OperationKind? {
        switch view {
        case .chroma: mapOperation(id, chroma: value.r, hue: value.h)
        case .light: mapLightOperation(id, lightness: value.r, hue: value.h)
        }
    }

    func previewMap(_ id: UUID, _ value: (r: Double, h: Double), view: ColourMapGeometry.View) {
        if let op = mapOperation(id, value, view: view) { preview(op) }
    }

    func commitMap(_ id: UUID, _ value: (r: Double, h: Double), view: ColourMapGeometry.View) {
        if let op = mapOperation(id, value, view: view) { commit(op) } else if historyPreviewID == nil { previewPalette = nil }
    }

    /// Light view: a dot dragged to a displayed lightness and hue, its chroma kept, or brought down to the most
    /// sRGB holds at the new lightness and hue. Hue first through the dials, then lightness at that hue; a locked
    /// tone does not move.
    func mapLightOperation(_ id: UUID, lightness: Double, hue: Double) -> OperationKind? {
        guard let base = document?.palette, let i = base.tones.firstIndex(where: { $0.id == id }), !base.tones[i].locked,
              let h = DialInverse.baseHue(for: Hue.normalised(hue), tone: id, in: base) else { return nil }
        var turned = base
        turned.tones[i].color.h = h
        guard let L = DialInverse.baseLightness(for: min(max(lightness, 0), 1), tone: id, in: turned) else { return nil }
        var c = base.tones[i].color
        c.h = h
        c.L = L
        c.C = min(c.C, MaxChroma.exact(L: L, h: h, gamut: .sRGB))
        return .setColor(toneID: id, color: c)
    }

    /// The colour map: a dot dragged to a displayed chroma and hue. Each goes through the dials to the base value
    /// that shows it (hue first, then chroma at that hue); a locked tone does not move.
    func mapOperation(_ id: UUID, chroma: Double, hue: Double) -> OperationKind? {
        guard let base = document?.palette, let i = base.tones.firstIndex(where: { $0.id == id }), !base.tones[i].locked,
              let h = DialInverse.baseHue(for: Hue.normalised(hue), tone: id, in: base) else { return nil }
        var turned = base
        turned.tones[i].color.h = h
        guard let C = DialInverse.baseChroma(for: max(chroma, 0), tone: id, in: turned) else { return nil }
        var c = base.tones[i].color
        c.h = h
        c.C = C
        return .setColor(toneID: id, color: c)
    }

    func previewMapValue(_ id: UUID, chroma: Double, hue: Double) {
        if let op = mapOperation(id, chroma: chroma, hue: hue) { preview(op) }
    }

    func commitMapValue(_ id: UUID, chroma: Double, hue: Double) {
        if let op = mapOperation(id, chroma: chroma, hue: hue) { commit(op) } else if historyPreviewID == nil { previewPalette = nil }
    }

    func previewToneValue(_ id: UUID, _ value: ToneValue, _ v: Double) {
        if let op = toneValueOperation(id, value, v) { preview(op) }
    }

    func commitToneValue(_ id: UUID, _ value: ToneValue, _ v: Double) {
        if let op = toneValueOperation(id, value, v) { commit(op) } else if historyPreviewID == nil { previewPalette = nil }
    }

    // MARK: Alternatives (doc 02, 7.1; screen 14)

    /// The engine's alternatives for the selected tone, in screen 14's rows and order: Hue, Chroma, Lightness,
    /// Warmer and cooler, each with the candidates below the tone to its left and those above to its right.
    var alternativeRows: [AlternativeRow] {
        guard let id = singleSelection, let base = document?.palette else { return [] }
        if let cache = alternativesCache, cache.toneID == id, cache.palette == base { return cache.rows }
        let rows = Self.alternativeRows(for: id, in: base)
        alternativesCache = AlternativesCache(palette: base, toneID: id, rows: rows)
        return rows
    }

    /// Every candidate, row by row and left to right: what ← and → step through.
    var alternativeList: [OKLCH] { alternativeRows.flatMap { ($0.left + $0.right).map(\.base) } }

    /// The engine's rows as they are (build step H9b): five candidates left of the tone, the tone, five right.
    static func alternativeRows(for id: UUID, in base: Palette) -> [AlternativeRow] {
        guard let strip = Alternatives.strip(for: id, in: base),
              let i = base.tones.firstIndex(where: { $0.id == id }) else { return [] }
        func shown(_ colour: OKLCH) -> OKLCH {
            var p = base
            p.tones[i].color = colour
            return p.displayed.tones[i].color
        }
        let current = base.displayed.tones[i].color
        let mid = Alternatives.currentIndex
        let rows: [(String, [AlternativeCandidate])] = [
            ("Hue", strip.hue), ("Chroma", strip.chroma), ("Lightness", strip.lightness), ("Warmer, cooler", strip.temperature),
        ]
        var index = 0
        func swatches(_ candidates: ArraySlice<AlternativeCandidate>) -> [AlternativeSwatch] {
            candidates.map { c in
                defer { index += 1 }
                return AlternativeSwatch(index: index, base: c.color, shown: shown(c.color))
            }
        }
        return rows.map { title, row in
            let l = swatches(row[..<mid])
            let r = swatches(row[(mid + 1)...])
            return AlternativeRow(title: title, left: l, current: current, right: r)
        }
    }

    private var alternativeTone: Tone? {
        guard let id = singleSelection, let t = document?.palette.tones.first(where: { $0.id == id }), !t.locked else { return nil }
        return t
    }

    /// Shows the candidate at `index` without recording it.
    func previewAlternative(_ index: Int) {
        let list = alternativeList
        guard let t = alternativeTone, list.indices.contains(index) else { return }
        preview(.setColor(toneID: t.id, color: list[index]))
        alternativeIndex = index
    }

    /// ← and →: the next or previous candidate, from the first (→) or last (←) when none is shown; stops at the ends.
    func stepAlternative(_ by: Int) {
        let count = alternativeList.count
        guard alternativeTone != nil, count > 0 else { return }
        let next = alternativeIndex.map { min(max($0 + by, 0), count - 1) } ?? (by > 0 ? 0 : count - 1)
        previewAlternative(next)
    }

    /// A click previews a candidate; a click on the one already shown takes it.
    func clickAlternative(_ index: Int) {
        if alternativeIndex == index, previewPalette != nil { acceptAlternative() } else { previewAlternative(index) }
    }

    /// Return: the shown candidate becomes the tone, as one change.
    @discardableResult func acceptAlternative() -> Bool {
        let list = alternativeList
        guard let i = alternativeIndex, let t = alternativeTone, list.indices.contains(i) else { return false }
        return commit(.setColor(toneID: t.id, color: list[i]))
    }

    func cancelAlternative() {
        alternativeIndex = nil
        previewPalette = nil
    }

    /// Esc on Iterate (and the parts of it other stages share), one level per press: a split, a history preview,
    /// Compare, Role shuffle, a suggestion being tried, What's missing, tone by tone (closed in one press, with
    /// any alternative shown, as Done does), an alternative or preview, then the selection. False when there was
    /// nothing to close.
    @discardableResult func escape() -> Bool {
        let hadToast = copied != nil
        copied = nil
        if splitState != nil { cancelSplit(); return true }
        if historyPreviewID != nil { cancelHistoryPreview(); return true }
        if compareOpen { closeCompare(); return true }
        if roleShuffleOpen { closeRoleShuffle(); return true }
        if missingTryIndex != nil { cancelMissingTry(); return true }
        if whatsMissingOpen, previewPalette == nil { closeWhatsMissing(); return true }
        if toneByTone { closeToneByTone(); return true }
        if alternativeIndex != nil || previewPalette != nil { cancelAlternative(); return true }
        if !selection.isEmpty { clearSelection(); return true }
        return hadToast
    }

    /// Esc on an open palette's stage: a history preview on any stage; then Iterate's levels, Role shuffle on
    /// Apply, a ramp's settings on Systemize.
    @discardableResult func escapeStage() -> Bool {
        if historyPreviewID != nil { cancelHistoryPreview(); return true }
        switch stage {
        case .iterate: return escape()
        case .apply:
            guard roleShuffleOpen else { return false }
            closeRoleShuffle()
            return true
        case .systemize:
            // On the dark view Esc brings back "How dark is built" (E57; its button shows esc).
            if systemizeDark {
                guard systemizeSelection != nil else { return false }
                systemizeSelection = nil
                return true
            }
            // Audit 2, I63 (decided): on a step or a ramp, back to the token selected before; on a token, nothing,
            // and the key is not consumed.
            switch systemizeShown {
            case .step, .ramp:
                systemizeSelection = systemizeTokenBefore.map { .token($0) }
                return true
            case .token, nil:
                return false
            }
        case .export: return false
        }
    }

    // MARK: Hex as Settings asks (A99)

    /// A99: a hex the palette's pages show, in Settings, Colour's case (screen 25).
    func displayHex(_ hex: String) -> String { settings.hexCase == .uppercase ? hex.uppercased() : hex.lowercased() }
    func displayHex(_ c: OKLCH) -> String { displayHex(NumberFormat.hex(c)) }

    // MARK: Copy (screen 58)

    /// Copies the selected tones (displayed colours, in palette order), one per line.
    func copy(_ format: ToneCopy.Format) {
        // Audit 2, I60: in the Image door, ⌘C copies its selected tone, as the inspector's values do.
        if destination == .image, let d = imageModel?.detail {
            let text = ToneCopy.text(format, colour: d.colour, name: d.name, uppercaseHex: settings.hexCase == .uppercase)
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            copied = CopiedNote(text: text, colour: d.colour)
            return
        }
        let tones = (palette?.displayed.tones ?? []).filter { selection.contains($0.id) }
        guard let first = tones.first else { return }
        let upper = settings.hexCase == .uppercase
        let text = tones.map { ToneCopy.text(format, colour: $0.color, name: toneName($0), uppercaseHex: upper) }
            .joined(separator: "\n")
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        copied = CopiedNote(text: text, colour: first.color)
    }

    /// The tone menu's Find similar in library (screen 58): the Library's colour search for this tone (the
    /// command palette's Find in library with a hex), so palettes holding a colour close to it come first.
    func findSimilarTone(_ id: UUID) {
        guard let t = (palette?.displayed.tones ?? []).first(where: { $0.id == id }) else { return }
        pendingLibraryQuery = t.hex.lowercased()
        destination = .library
    }

    /// ⌘C: Settings' copy format.
    func copyCommand() { copy(settings.copyFormat.toneCopy) }

    /// One value row of the tone inspector.
    func copyText(_ text: String, colour: OKLCH) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        copied = CopiedNote(text: text, colour: colour)
    }

    // MARK: Remove

    /// ⌫ and Remove: the selected tones go, one change each.
    @discardableResult func removeSelected() -> Bool {
        let ids = (palette?.tones ?? []).map(\.id).filter { selection.contains($0) }
        var done = false
        for id in ids where apply(.remove(toneID: id)) { done = true }
        if done { clearSelection() }
        return done
    }

    func perform(_ action: ToneMenu.Action, on id: UUID) {
        if !selection.contains(id) { select(id) }
        switch action {
        case .copy(let format): copy(format)
        case .lock: toggleLockOnSelection()
        case .remove: removeSelected()
        case .split: splitTone(id)
        case .findSimilar: findSimilarTone(id)
        case .toneByTone:
            select(id)
            openToneByTone()
        }
    }
}

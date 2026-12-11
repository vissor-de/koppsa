import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import SwiftUI

// MARK: Alternatives (screen 14)

/// "Tone by tone": the engine's alternatives for the selected tone in four rows, the tone itself outlined in the
/// middle of each. A click previews a candidate, a second click on it (or Return) takes it, esc puts the tone back.
struct AlternativesCard: View {
    typealias M = KMetrics.Iterate
    let session: PaletteSession
    let name: String

    private var title: some View {
        Text("Tone by tone, \(name)").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary).lineLimit(1)
    }

    /// The selected tone is locked: its alternatives show, but it cannot be swapped (D62).
    private var locked: Bool { session.selectedToneLocked }

    private var hintText: some View {
        Text(Self.hint(locked: locked)).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1).fixedSize()
    }

    /// esc is the window's cancel action, so it works whichever control has focus.
    private var doneButton: some View {
        Button { Self.done(session) } label: {
            Text("Done")
            ButtonShortcut(text: "esc")
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
        .keyboardShortcut(.cancelAction)
        .fixedSize()
        .focusEffectDisabled()
        .accessibilityHint("Back to the tone cards and Mood dials")
    }

    static let hint = "Click to swap, arrows to step"
    /// A locked tone keeps its colour: the hint says so, and the swatches are off (D62).
    static let lockedHint = "Locked: unlock the tone to swap it"

    static func hint(locked: Bool) -> String { locked ? lockedHint : hint }

    /// Done, and esc anywhere in the window: back to the default layout (cards, ruler, colour map, Mood dials),
    /// the tone still selected; a previewed alternative is put back.
    static func done(_ session: PaletteSession) { session.closeToneByTone() }

    var body: some View {
        VStack(alignment: .leading, spacing: M.stripGap) {
            // The hint sits left of Done; when the row is too narrow for both, under the header.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: KMetrics.Space.x12) {
                    title
                    Spacer(minLength: KMetrics.Space.x8)
                    hintText
                    doneButton
                }
                VStack(alignment: .leading, spacing: KMetrics.Space.x4) {
                    HStack {
                        title
                        Spacer(minLength: KMetrics.Space.x8)
                        doneButton
                    }
                    hintText
                }
            }
            ForEach(session.alternativeRows) { row in
                HStack(spacing: M.stripLabelGap) {
                    Text(row.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        .frame(width: M.stripLabelWidth, alignment: .leading)
                    HStack(spacing: M.swatchGap) {
                        ForEach(row.left) { swatch($0, row: row.title) }
                        current(row.current, row: row.title)
                        ForEach(row.right) { swatch($0, row: row.title) }
                    }
                }
            }
        }
        .padding(M.panelPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(radius: M.panelRadius)
    }

    private func swatch(_ s: AlternativeSwatch, row: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.swatchRadius, style: .continuous)
        let shown = session.alternativeIndex == s.index
        return Button { session.clickAlternative(s.index) } label: {
            shape.fill(KTrackGradient.colour(s.shown))
                .frame(maxWidth: .infinity)
                .frame(height: M.swatchHeight)
                .overlay { if shown { outline } }
                .kRingHover(shape)
                .contentShape(shape)
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.swatchRadius)))
        .disabled(locked)
        .opacity(KMetrics.Control.opacity(enabled: !locked))
        .focusEffectDisabled()
        .accessibilityLabel("\(row) \(NumberFormat.hex(s.shown))")
        .accessibilityAddTraits(shown ? .isSelected : [])
    }

    private func current(_ c: OKLCH, row: String) -> some View {
        RoundedRectangle(cornerRadius: M.swatchRadius, style: .continuous)
            .fill(KTrackGradient.colour(c))
            .frame(maxWidth: .infinity)
            .frame(height: M.swatchHeight)
            .overlay { if session.alternativeIndex == nil { outline } }
            .contentShape(Rectangle())
            .onTapGesture { session.cancelAlternative() }
            .accessibilityLabel("\(row) \(NumberFormat.hex(c)), current")
    }

    /// 2 px, 2 outside: the outline's outer radius is the swatch's plus 4.
    private var outline: some View {
        let o = M.swatchOutlineOffset + M.selectedOutline
        return RoundedRectangle(cornerRadius: M.swatchRadius + o, style: .continuous)
            .strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline)
            .padding(-o)
            .allowsHitTesting(false)
    }
}

// MARK: In use (screen 14)

/// "<tone> in use": the tone as a button, a link and a ground on the background role, and as an accent on the
/// surface role, each with its WCAG ratio.
struct InUseCard: View {
    typealias M = KMetrics.Iterate
    let session: PaletteSession
    let tone: Tone

    var body: some View {
        // Drawn only with a palette open; with none, white and black stand in, as with no roles.
        let p = session.palette
        let c = tone.color
        let roles = session.document?.roles
        let bg = p.flatMap { p in roles.map { Roles.color($0.background, in: p) } } ?? OKLCH(L: 1, C: 0, h: 0)
        let surface = p.flatMap { p in roles.map { Roles.color($0.surface, in: p) } } ?? OKLCH(L: 0, C: 0, h: 0)
        let bgName = roles.map { roleName($0.background, fallback: "Background") } ?? "Background"
        let surfaceName = roles.map { roleName($0.surface, fallback: "Surface") } ?? "Surface"
        let onBg = WCAG.ratio(c, bg)
        VStack(alignment: .leading, spacing: M.inUseGap) {
            HStack {
                Text("\(session.toneName(tone)) in use").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                Spacer(minLength: KMetrics.Space.x8)
                Text("Updates as you move the sliders").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
            HStack(alignment: .top, spacing: M.inUseSampleGap) {
                sample(fill: bg, label: "Button on \(bgName)", ratio: onBg) {
                    Text("Pre-save").textStyle(KType.segmentSelected).foregroundStyle(KTrackGradient.colour(bg))
                        .padding(M.inUseButtonPadding)
                        .background(Capsule().fill(KTrackGradient.colour(c)))
                }
                sample(fill: bg, label: "Link on \(bgName)", ratio: onBg) {
                    Text("Listen to Reed bank").textStyle(KType.buttonPrimary).foregroundStyle(KTrackGradient.colour(c))
                }
                sample(fill: c, label: "Ground for \(bgName)", ratio: onBg) {
                    Text("Still Water").textStyle(KType.inUseGround).foregroundStyle(KTrackGradient.colour(bg))
                }
                sample(fill: surface, label: "Accent on \(surfaceName)", ratio: WCAG.ratio(c, surface)) {
                    HStack(spacing: M.inUseDotGap) {
                        Circle().fill(KTrackGradient.colour(c)).frame(width: M.inUseDot, height: M.inUseDot)
                        Text("Live tonight").textStyle(KType.callout).foregroundStyle(KTrackGradient.colour(bg))
                    }
                }
            }
        }
        .padding(M.panelPadding)
        // As tall as its samples (D67): at a large window the card does not stretch into empty space.
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .kCard(radius: M.panelRadius)
    }

    private func roleName(_ source: RoleSource, fallback: String) -> String {
        if case .tone(let id) = source, let t = (session.palette?.tones ?? []).first(where: { $0.id == id }) {
            return session.toneName(t)
        }
        return fallback
    }

    private func sample<Content: View>(fill: OKLCH, label: String, ratio: Double,
                                       @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.inUseSampleRadius, style: .continuous)
        return VStack(spacing: M.inUseLabelGap) {
            content()
                .lineLimit(1)
                .padding(.horizontal, M.inUseSamplePaddingX)
                .frame(maxWidth: .infinity)
                .frame(height: M.inUseSampleHeight)
                .background(shape.fill(KTrackGradient.colour(fill)))
                .overlay(shape.strokeBorder(KColor.iterateSampleRing, lineWidth: KMetrics.Stroke.hairline))
            HStack {
                Text(label).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                Spacer(minLength: KMetrics.Space.x4)
                // Audit 4, A23: a failing ratio carries the mark, not the colour alone.
                HStack(spacing: KMetrics.Contrast.failGap) {
                    if ratio < 4.5 { FailMark() }
                    Text(NumberFormat.fixed(ratio, 2)).textStyle(KType.monoKey)
                        .foregroundStyle(ratio >= 4.5 ? KColor.statusOkText : KColor.statusWarn)
                }
            }
            .padding(.horizontal, M.inUseLabelInset)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(ContrastVerdict.spoken(NumberFormat.fixed(ratio, 2), passes: ratio >= 4.5))")
    }
}

// MARK: The Copied toast (screen 58)

struct CopiedToast: View {
    typealias M = KMetrics.Iterate
    let note: CopiedNote

    var body: some View {
        HStack(spacing: M.toastGap) {
            // Audit 2, I66: the swatch only for a colour; a file or a path has none.
            if let colour = note.colour {
                Circle().fill(KTrackGradient.colour(colour)).frame(width: M.toastSwatch, height: M.toastSwatch)
            }
            Text("Copied").textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
            Text(note.text.split(separator: "\n").first.map(String.init) ?? note.text)
                .textStyle(KType.mono13).foregroundStyle(KColor.textPrimary).lineLimit(1)
        }
        .padding(M.toastPadding)
        .background(Capsule().fill(KColor.bgCard))
        .overlay(KGlowBorder(shape: Capsule()))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: Tone inspector (screen 14)

struct ToneInspectorView: View {
    typealias M = KMetrics.Inspector
    let session: PaletteSession
    let model: ToneInspectorModel

    var body: some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: M.titleGap) {
                    Text(model.position).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Text(model.name).textStyle(KType.heading).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: KMetrics.Space.x8)
                // The gamut flag (doc 02 5.4): screen 14 draws "in sRGB"; P3 only and Out of gamut use the same badge.
                Text(model.gamut).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                    .padding(M.badgePadding)
                    .background(Capsule().fill(KColor.iterateTagFill))
                    .overlay(Capsule().strokeBorder(KColor.iterateTagBorder, lineWidth: KMetrics.Stroke.hairline))
            }
            swatches
            rulers
            values
            against
            Spacer(minLength: 0)
            actions
        }
    }

    private var swatches: some View {
        let shape = RoundedRectangle(cornerRadius: M.swatchRadius, style: .continuous)
        return HStack(spacing: M.swatchGap) {
            shape.fill(KTrackGradient.colour(model.colour))
                .overlay(shape.strokeBorder(KColor.iterateCardRing, lineWidth: KMetrics.Stroke.hairline))
                .frame(height: M.swatchHeight)
                .accessibilityLabel("\(model.name) \(model.hex)")
            VStack(spacing: M.beforeGap) {
                RoundedRectangle(cornerRadius: M.beforeRadius, style: .continuous)
                    .fill(KTrackGradient.colour(model.before))
                Text("before").textStyle(KType.micro).foregroundStyle(KColor.textSecondary)
            }
            .frame(width: M.beforeWidth, height: M.swatchHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Before \(NumberFormat.hex(model.before))")
        }
    }

    private var rulers: some View {
        let c = model.colour
        let id = model.id
        let maxC = max(MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB), 0.001)
        func spec(_ name: String, _ range: ClosedRange<Double>, _ decimals: Int, _ suffix: String = "") -> KDialSpec {
            KDialSpec(name: name, range: range, zero: range.lowerBound, step: KDialSpec.defaultStep(range),
                      format: KValueFormat(decimals: decimals, suffix: suffix))
        }
        func stops(_ make: (Double) -> OKLCH, _ n: Int) -> Gradient {
            Gradient(colors: (0..<n).map { KTrackGradient.colour(make(Double($0) / Double(n - 1)).mapped(to: .sRGB)) })
        }
        func binding(_ v: PaletteSession.ToneValue, _ get: @escaping () -> Double) -> Binding<Double> {
            Binding(get: get, set: { session.previewToneValue(id, v, $0) })
        }
        return VStack(spacing: M.sectionGap) {
            KRuler(spec("Lightness", 0...1, 3), value: binding(.lightness) { model.colour.L },
                   bar: stops({ OKLCH(L: $0, C: c.C, h: c.h) }, 9),
                   onCommit: { session.commitToneValue(id, .lightness, $0) })
            KRuler(spec("Chroma", 0...maxC, 4), value: binding(.chroma) { model.colour.C },
                   bar: stops({ OKLCH(L: c.L, C: $0 * maxC, h: c.h) }, 9),
                   onCommit: { session.commitToneValue(id, .chroma, $0) })
                .id("\(id)-\(maxC)")
            KRuler(spec("Hue", 0...360, 1, "°"), value: binding(.hue) { model.colour.h },
                   bar: stops({ OKLCH(L: c.L, C: c.C, h: $0 * 360) }, 13),
                   onCommit: { session.commitToneValue(id, .hue, $0) })
        }
        .disabled(model.locked)
        .id(id)
    }

    private var values: some View {
        VStack(spacing: M.valueGap) {
            // A99: the hex in Settings' case (and copied so); the LCH line only with Show LCH next to hex.
            valueRow("hex", model.hex, copy: session.displayHex(model.colour))
            if session.settings.showLCH { valueRow("lch", model.lch, copy: model.lch) }
            valueRow("p3", model.p3, copy: NumberFormat.displayP3(model.colour))
        }
    }

    private func valueRow(_ label: String, _ value: String, copy: String) -> some View {
        Button { session.copyText(copy, colour: model.colour) } label: {
            HStack {
                Text(label).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                HStack(spacing: M.copyGap) {
                    Text(value).foregroundStyle(KColor.textPrimary)
                    Icon(.copy, size: M.copyIcon).foregroundStyle(KColor.textHint)
                }
            }
            .textStyle(KType.mono12)
            .padding(.horizontal, M.valuePaddingX)
            .frame(height: M.valueHeight)
            .kWell(radius: M.valueRadius)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Copy \(label) \(value)")
    }

    private var against: some View {
        VStack(alignment: .leading, spacing: M.againstGap) {
            Text("Against the others").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            ForEach(model.against) { row in
                HStack(spacing: M.againstPartGap) {
                    RoundedRectangle(cornerRadius: M.againstSwatchRadius, style: .continuous)
                        .fill(KTrackGradient.colour(row.colour))
                        .frame(width: M.againstSwatch, height: M.againstSwatch)
                        .overlay(RoundedRectangle(cornerRadius: M.againstSwatchRadius + 1, style: .continuous)
                            .strokeBorder(KColor.seedSwatchRing, lineWidth: KMetrics.Stroke.hairline).padding(-1))
                    Text(row.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
                    Text(row.ratio).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                    Text(row.grade.title).textStyle(KType.footnote)
                        .foregroundStyle(row.grade == .aa ? KColor.statusOkText : KColor.textSecondary)
                        .frame(width: M.gradeWidth, alignment: .trailing)
                }
                .frame(height: M.againstRow)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var actions: some View {
        KActionRow(actions: Self.actions(session: session, locked: model.locked), spacing: M.actionGap)
    }

    /// Lock (or Unlock), Split and Remove.
    static func actions(session: PaletteSession, locked: Bool) -> [KAction] {
        [KAction(locked ? "Unlock" : "Lock", icon: locked ? .lockOpen : .lock) { session.toggleLockOnSelection() },
         KAction("Split", icon: .arrowsSplit2, disabled: !session.canSplit) { session.beginSplit() },
         KAction("Remove", icon: .trash) { session.removeSelected() }]
    }
}

// MARK: Palette inspector (screen 13)

struct PaletteInspectorView: View {
    typealias M = KMetrics.Inspector
    let session: PaletteSession
    let model: PaletteInspectorModel

    /// Rename (D34): screen 61's inline field and pill, as Your library renames a palette.
    @State private var renaming = false
    @State private var draft = ""
    @State private var renameError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: M.titleGap) {
                    Text("Palette").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    if renaming {
                        YourLibraryRenameField(text: $draft, style: KType.heading, commit: commitRename,
                                               cancel: cancelRename, end: commitRename)
                        YourLibraryHintPill(error: renameError)
                    } else {
                        Text(model.name).textStyle(KType.heading).foregroundStyle(KColor.textPrimary).lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                Spacer(minLength: KMetrics.Space.x8)
                Button(action: beginRename) {
                    Icon(.pencil, size: M.renameIcon).foregroundStyle(KColor.textSecondary)
                        .frame(width: M.renameSize, height: M.renameSize)
                        .background { KGradient.ghostFill.clipShape(Circle().inset(by: 1)) }
                        .kGradientStroke(Circle(), .card)
                }
                .buttonStyle(.plain)
                .disabled(renaming)
                .help("Rename")
                .accessibilityLabel("Rename")
                // Doc 10 2: the palette's own actions in Iterate: a new wallpaper from this palette.
                Button { session.newWallpaperFromThisPalette() } label: {
                    Icon(.wallpaper, size: M.renameIcon).foregroundStyle(KColor.textSecondary)
                        .frame(width: M.renameSize, height: M.renameSize)
                        .background { KGradient.ghostFill.clipShape(Circle().inset(by: 1)) }
                        .kGradientStroke(Circle(), .card)
                }
                .buttonStyle(.plain)
                .disabled(renaming)
                .help(MakeWallpaperButton.title)
                .accessibilityLabel(MakeWallpaperButton.label(model.name))
            }
            if let file = model.imageFile { originCard(file) }
            signature
            grid
            Spacer(minLength: 0)
            HStack {
                Text(model.changes == 1 ? "1 change" : "\(model.changes) changes")
                Spacer(minLength: KMetrics.Space.x8)
                // Audit 2, I78: read again every 30 s, so "Saved just now" turns into the time since (Topic's
                // thinking line uses the same periodic timeline).
                TimelineView(.periodic(from: .now, by: Self.savedRefresh)) { context in
                    if let saved = savedText(now: context.date) { Text(saved) }
                }
            }
            .textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
    }

    /// "Saved just now" (the state drawn) for a minute, then the time since in words.
    static let savedRefresh: TimeInterval = 30

    private func savedText(now: Date) -> String? {
        guard session.saveState == .saved, let date = session.lastSaved else { return nil }
        return Self.savedText(saved: date, now: now)
    }

    /// Audit 4, A41: in the app's language (English), whatever the Mac's, as every other date in the app.
    static func savedText(saved date: Date, now: Date) -> String {
        if now.timeIntervalSince(date) < 60 { return "Saved just now" }
        return "Saved " + AppLocale.relative(date, now: now)
    }

    private func beginRename() {
        draft = model.name
        renameError = nil
        renaming = true
    }

    private func cancelRename() {
        renaming = false
        renameError = nil
    }

    /// Return or a click away: the store's name rule; a refused name keeps the field open with its sentence.
    private func commitRename() {
        guard renaming else { return }
        let name = draft
        Task {
            if let error = await session.renamePalette(to: name) {
                renameError = error
            } else {
                renaming = false
                renameError = nil
            }
        }
    }

    private func originCard(_ file: String) -> some View {
        VStack(spacing: M.originGap) {
            ZStack {
                KColor.well
                // Audit 2, I32: decoded when the palette opened; no read here.
                if let origin = session.openOriginPhoto {
                    Image(nsImage: origin).resizable().scaledToFill()
                    OriginPins(pins: model.pins, imageSize: origin.size)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: M.originImageHeight)
            .clipShape(RoundedRectangle(cornerRadius: M.originImageRadius, style: .continuous))
            .accessibilityHidden(true)
            HStack {
                Text("From image").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                Text(file).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary).lineLimit(1).truncationMode(.middle)
            }
            .padding(M.originLinePadding)
        }
        .padding(M.originPadding)
        .kCard(radius: M.originRadius)
    }

    private var signature: some View {
        VStack(alignment: .leading, spacing: M.signatureGap) {
            Text("Mood signature").textStyle(KType.caption).foregroundStyle(KColor.textHint)
            ForEach(model.signature, id: \.name) { bar in
                VStack(spacing: M.barGap) {
                    HStack {
                        Text(bar.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        Spacer(minLength: KMetrics.Space.x8)
                        Text(bar.value).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                    }
                    GeometryReader { geo in
                        let size = CGSize(width: geo.size.width * bar.fraction, height: M.barHeight)
                        Capsule().fill(KGradient.glow.linear(in: size)).frame(width: size.width)
                    }
                    .frame(height: M.barHeight)
                    .background(Capsule().fill(KColor.well))
                    .overlay(Capsule().strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var grid: some View {
        VStack(alignment: .leading, spacing: M.gridSectionGap) {
            HStack {
                Text("Contrast, WCAG 2").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                Text("row on column").textStyle(KType.footnote).foregroundStyle(KColor.textHint)
            }
            VStack(spacing: M.gridGap) {
                // Audit 4, A24: the header dots are the cells' key, read through each cell's label instead.
                HStack(spacing: M.gridGap) {
                    Color.clear.frame(width: M.gridHead, height: M.gridDot)
                    ForEach(Array(model.tones.enumerated()), id: \.offset) { _, c in dot(c).frame(maxWidth: .infinity) }
                }
                .accessibilityHidden(true)
                ForEach(Array(model.grid.enumerated()), id: \.offset) { r, row in
                    HStack(spacing: M.gridGap) {
                        dot(model.tones[r]).frame(width: M.gridHead).accessibilityHidden(true)
                        ForEach(Array(row.enumerated()), id: \.offset) { c, cell in
                            self.cell(cell)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(PaletteInspectorModel.spoken(cell, row: model.toneName(r),
                                                                                 column: model.toneName(c)))
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(model.toneName(r))
                }
            }
        }
    }

    private func dot(_ c: OKLCH) -> some View {
        Circle().fill(KTrackGradient.colour(c))
            .frame(width: M.gridDot, height: M.gridDot)
            .overlay(Circle().strokeBorder(KColor.seedSwatchRing, lineWidth: KMetrics.Stroke.hairline).padding(-1))
    }

    /// A grid cell's opacity: the whole cell at 0.35 below 3:1.
    nonisolated static func cellOpacity(dimmed: Bool) -> Double { dimmed ? M.gridDimmed : 1 }

    private func cell(_ cell: PaletteInspectorModel.Cell) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.gridCellRadius, style: .continuous)
        return ZStack {
            if let ratio = cell.ratio {
                // Audit 3, D41 (screen 13): a pair below 3:1 fades as a whole cell, fill and number.
                ZStack {
                    shape.fill(KTrackGradient.colour(cell.background))
                    Text(ratio).textStyle(KType.mono10).foregroundStyle(KTrackGradient.colour(cell.text))
                }
                .opacity(Self.cellOpacity(dimmed: cell.dimmed))
            } else {
                shape.fill(KColor.well)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: M.gridCell)
    }
}

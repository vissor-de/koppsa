import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import SwiftUI

// MARK: Contrast failures (screen 20)

/// Screen 20's card over the tokens: the count, the title, who holds it, and Fix all to nearest pass.
struct SystemizeFailureCard: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let banner: SystemizeFailureBanner

    var body: some View {
        HStack(spacing: M.failGap) {
            Text("\(banner.count)").textStyle(KType.mono14Strong).foregroundStyle(KColor.statusWarn)
                .frame(width: M.failDisc, height: M.failDisc)
                .background(Circle().fill(KColor.systemizeFailDisc))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.failLineGap) {
                Text(banner.title).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                if let detail = banner.detail {
                    Text(detail).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: KMetrics.Space.x8)
            let reason = session.fixAllUnavailableReason(banner.mode)
            Button { session.fixAll(banner.mode) } label: { Text("Fix all to nearest pass") }
                .buttonStyle(KButtonStyle(kind: .primary, size: .action))
                .focusEffectDisabled()
                .disabled(reason != nil)
                .help(reason ?? "Move each failing token that is not pinned to its nearest passing step")
        }
        .padding(M.failPadding)
        .kCard(radius: M.failRadius)
    }
}

/// Screen 20's two previews: the pinned pair as it is, and with the first fix.
struct SystemizeFailurePreviews: View {
    typealias M = KMetrics.Systemize
    let before: SystemizeFailurePreview
    let after: SystemizeFailurePreview

    var body: some View {
        HStack(spacing: M.previewGap) {
            card(before)
            card(after)
        }
    }

    private func card(_ p: SystemizeFailurePreview) -> some View {
        VStack(alignment: .leading, spacing: M.previewLabelGap) {
            Text(p.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            HStack {
                Text("Listen now").textStyle(KType.buttonPrimary).foregroundStyle(KTrackGradient.colour(p.ink))
                Spacer(minLength: KMetrics.Space.x8)
                Text("Pre-save").textStyle(KType.cardTitleSmall).foregroundStyle(KTrackGradient.colour(p.label))
                    .padding(M.previewPillPadding)
                    .background(Capsule().fill(KTrackGradient.colour(p.ink)))
            }
            .padding(M.previewSamplePadding)
            .background(RoundedRectangle(cornerRadius: M.previewSampleRadius, style: .continuous)
                .fill(KTrackGradient.colour(p.ground)))
        }
        .padding(M.previewPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(radius: M.previewRadius)
        .accessibilityElement(children: .combine)
    }
}

/// Screen 20's inspector: the pair with its ratio, the fixes as radio cards, who follows, Apply and unpin.
struct SystemizeFailureInspectorView: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeFailureInspector
    @State private var chosen = 0

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("Semantic token").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                Text(model.name).textStyle(KType.mono18Medium).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            // Audit 3, D55 (screen 20): the failing colour first, then the ground with the ratio in the failing colour.
            HStack(spacing: M.fixListGap) {
                pair(KTrackGradient.colour(model.failing), text: nil)
                pair(KTrackGradient.colour(model.ground), text: model.ratioText)
            }
            Labelled(label: "Fix") {
                VStack(spacing: M.fixListGap) {
                    ForEach(Array(model.options.enumerated()), id: \.offset) { i, option in
                        optionCard(option, selected: i == chosen) { chosen = i }
                    }
                }
            }
            if let follows = model.follows(chosen) { NoticeCard(text: follows) }
            Spacer(minLength: 0)
            Button {
                if model.options.indices.contains(chosen) { session.applyFix(model.options[chosen]) }
            } label: { Text("Apply and unpin").frame(maxWidth: .infinity) }
                .buttonStyle(KButtonStyle(kind: .primary, size: .large))
                .frame(width: M.applyWidth)
                .focusEffectDisabled()
        }
        .onChange(of: model) { chosen = min(chosen, max(0, model.options.count - 1)) }
    }

    private func pair(_ colour: Color, text: String?) -> some View {
        RoundedRectangle(cornerRadius: M.pairRadius, style: .continuous).fill(colour)
            .frame(height: M.pairHeight)
            .overlay {
                if let text {
                    Text(text).textStyle(KType.mono13).foregroundStyle(KTrackGradient.colour(model.failing))
                }
            }
            .accessibilityLabel(text.map { "Ground, \(model.name) on it \($0)" } ?? model.name)
    }

    private func optionCard(_ option: SystemizeFix, selected: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.fixRadius, style: .continuous)
        return Button(action: action) {
            HStack(spacing: M.fixGap) {
                Circle()
                    .strokeBorder(selected ? KColor.systemizeRadioOn : KColor.systemizeRadioOff,
                                  lineWidth: selected ? M.fixRadioOn : M.fixRadioOff)
                    .frame(width: M.fixRadio, height: M.fixRadio)
                VStack(alignment: .leading, spacing: M.failLineGap) {
                    Text(option.title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                    Text(option.detail).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                }
                Spacer(minLength: KMetrics.Space.x8)
                Text(option.ratioText).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            }
            .padding(M.fixPadding)
            // Audit 2, I57: the option steps on hover as a row on the card does; the chosen one keeps its fill.
            // Audit 3, D56 (screen 20): the chosen option in button.ghost.top, the others in panel.top.
            .kRowHover(selected: selected, radius: M.fixRadius, surface: KColor.panelTopToken)
            .background(shape.fill(selected ? KColor.ghostTop : KColor.panelTop))
            .overlay(shape.strokeBorder(selected ? KColor.systemizeFixSelected : KColor.line, lineWidth: KMetrics.Stroke.hairline))
            .contentShape(shape)
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.fixRadius)))
        .focusEffectDisabled()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Dark mode (screen 38)

/// Screen 38: the page preview in the dark refs beside the dark token table.
struct SystemizeDarkScreen: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeDarkView

    var body: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            // E48: dark failures get screen 20's card too, over the dark view.
            if let banner = session.failureBanner(.dark) { SystemizeFailureCard(session: session, banner: banner) }
            HStack(alignment: .center, spacing: M.darkHeadingGap) {
                // Audit 3, D60 (screen 38): the title and its note on one baseline, 12 apart.
                HStack(alignment: .firstTextBaseline, spacing: M.darkHeadingGap) {
                    Text("Dark mode").textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Built from the same ramps, every pair checked again").textStyle(KType.callout)
                        .foregroundStyle(KColor.textSecondary)
                }
                Spacer(minLength: KMetrics.Space.x8)
                KSegmented("Mode", selection: Binding(get: { session.systemizeView }, set: { session.systemizeView = $0 }),
                           options: [(PaletteSession.SystemizeView.light, "Light"), (.dark, "Dark"),
                                     (.sideBySide, "Side by side")], size: .compact)
                    .fixedSize()
            }
            HStack(alignment: .top, spacing: M.darkHeadingGap) {
                // E55: Side by side puts the light page beside the dark one, each with its caption; the table stays.
                if session.systemizeSideBySide, let light = session.applyColours(dark: false) {
                    captioned("Light") { preview(light) }
                    if let dark = session.applyColours(dark: true) { captioned("Dark") { preview(dark) } }
                } else if let colours = session.applyColours(dark: true) {
                    preview(colours)
                }
                table.frame(width: M.darkTableWidth)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func preview(_ colours: ApplyColours) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.darkPreviewRadius, style: .continuous)
        return ScaledPreview(kind: ApplyPreviewKind.page.rawValue) { PagePreview(colours: colours) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(KColor.applyPreviewRing, lineWidth: KMetrics.Stroke.hairline))
    }

    private func captioned<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: M.labelGap) {
            Text(title).textStyle(KType.caption).foregroundStyle(KColor.textHint)
            content()
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            FractionColumns(fractions: M.darkColumns) {
                header("Token")
                header("Dark")
                header("WCAG")
            }
            .padding(M.headerPadding)
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, row in
                FractionColumns(fractions: M.darkColumns) {
                    Button { session.selectToken(row.id, mode: .dark) } label: {
                        Text(row.name).textStyle(KType.mono12half).foregroundStyle(KColor.textPrimary).lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.rowRadius)))
                    .focusEffectDisabled()
                    HStack(spacing: M.cellGap) {
                        RoundedRectangle(cornerRadius: M.refSwatchRadius, style: .continuous)
                            .fill(KTrackGradient.colour(row.colour))
                            .frame(width: M.refSwatch, height: M.refSwatch)
                        Text(row.label).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Audit 3, D61 (screen 38): a measured cell leads with its 14 px check or warning, 8 before the ratio.
                    HStack(spacing: M.cellGap) {
                        if row.measured {
                            Icon(row.passes ? .check : .alertTriangle, size: M.statusIcon)
                                .foregroundStyle(row.passes ? KColor.statusOk : KColor.statusWarn)
                        }
                        Text(row.status).textStyle(row.measured ? KType.mono12 : KType.caption)
                            .foregroundStyle(row.measured ? (row.passes ? KColor.textPrimary : KColor.statusWarn) : KColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: M.darkRowHeight)
                .padding(.horizontal, M.rowPaddingX)
                // Audit 2, I57: as Systemize's token rows.
                .kRowHover(selected: session.systemizeSelection == .token(row.id), radius: M.rowRadius,
                           surface: KColor.bgCardToken)
                .background {
                    if session.systemizeSelection == .token(row.id) {
                        RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous).fill(KColor.bgControl)
                    }
                }
                .overlay(alignment: .bottom) {
                    if i < model.rows.count - 1 { Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        // Audit 3, D62 (screen 38): 6 round the dark table.
        .padding(M.darkTablePadding)
        .kCard(radius: M.cardRadius)
    }

    private func header(_ text: String) -> some View {
        Text(text).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Screen 38's inspector with nothing selected: how dark is built, the surfaces, the rule switches and the accent
/// note.
struct SystemizeDarkRulesView: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeDarkView

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("How dark is built").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                Text("Rules").textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Labelled(label: "Surfaces get lighter as they rise") {
                HStack(spacing: M.fixListGap) {
                    ForEach(model.surfaces, id: \.title) { s in
                        let shape = RoundedRectangle(cornerRadius: M.surfaceRadius, style: .continuous)
                        VStack(alignment: .leading, spacing: M.surfaceLineGap) {
                            shape.fill(KTrackGradient.colour(s.colour))
                                .overlay(shape.strokeBorder(KColor.iterateSampleRing, lineWidth: KMetrics.Stroke.hairline))
                                .frame(height: M.surfaceHeight)
                            Text(s.title).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                            Text(s.step).textStyle(KType.mono10half).foregroundStyle(KColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(model.rules.enumerated()), id: \.element.id) { i, rule in
                    RuleRow(session: session, rule: rule)
                        .overlay(alignment: .bottom) {
                            if i < model.rules.count - 1 {
                                Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
                            }
                        }
                }
            }
            .kCard(radius: M.rulesRadius)
            if let note = model.note { NoticeCard(text: note) }
            Spacer(minLength: 0)
        }
    }
}

/// One rule: its title and what it does now, and its switch (doc 05 4.3).
private struct RuleRow: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let rule: SystemizeDarkRule

    var body: some View {
        HStack(spacing: M.ruleGap) {
            VStack(alignment: .leading, spacing: M.ruleLineGap) {
                Text(rule.title).textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                Text(rule.detail).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
            }
            Spacer(minLength: 0)
            Toggle(isOn: Binding(get: { rule.on }, set: { session.setDarkRule(rule.id, $0) })) { EmptyView() }
                .toggleStyle(KToggleStyle(gap: 0))
                .accessibilityLabel(rule.title)
        }
        .padding(M.rulePadding)
    }
}

// MARK: New token (screen 67)

/// Screen 67's dialog: the name, the kind, a step for each mode, their ratios on bg, and Add token.
struct SystemizeNewTokenDialog: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    @State var draft: SystemizeNewToken
    @State private var problem: String?
    @FocusState private var nameFocused: Bool

    var body: some View {
        let check = session.newTokenCheck(draft)
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture { session.newTokenShown = nil }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.dialogGap) {
                Text("New token").textStyle(KType.heading).foregroundStyle(KColor.textPrimary).accessibilityAddTraits(.isHeader)
                HStack(alignment: .top, spacing: M.nameKindGap) {
                    Labelled(label: "Name") { nameField }
                    Labelled(label: "Kind") {
                        KSegmented("Kind", selection: $draft.kind,
                                   options: SystemizeNewToken.Kind.allCases.map { ($0, $0.title) }, size: .field)
                            .fixedSize()
                    }
                }
                picker(.light, check.lightLabel, check.light, check.lightPasses)
                picker(.dark, check.darkLabel, check.dark, check.darkPasses)
                if let note = check.note {
                    // Audit 3, D67 (screen 67): 12 px at 1.5, centred on the icon.
                    HStack(alignment: .center, spacing: M.noteGap) {
                        Icon(.check, size: M.noteIcon).foregroundStyle(KColor.statusOk)
                        Text(note).textStyle(KType.captionReason).foregroundStyle(KColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(M.notePadding)
                    .kWell(radius: M.noteRadius)
                    .accessibilityElement(children: .combine)
                }
                // Audit 3, D64 (screen 67): the buttons 8 apart, Add token with its plus.
                HStack(spacing: KMetrics.Button.gap) {
                    Spacer(minLength: 0)
                    Button { session.newTokenShown = nil } label: { Text("Cancel"); ButtonShortcut(text: "esc") }
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                        .keyboardShortcut(.cancelAction)
                    Button { add() } label: {
                        Icon(.plus, size: KMetrics.Button.iconSize)
                        Text("Add token")
                        ButtonShortcut(text: "↵")
                    }
                        .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(M.dialogPadding)
            .frame(width: M.dialogWidth)
            // Audit 3, D63 (screen 67): the panel surface, as the Your library dialogs.
            .kPanel(radius: M.dialogRadius, wash: .none)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { nameFocused = true }
        // Audit 2, I83: the name field has the keys; Tab stays in the dialog.
        .kDialogFocus(takesFocus: false)
        .onExitCommand { session.newTokenShown = nil }
    }

    private func add() { problem = session.addToken(draft) }

    static func ratioColour(_ passes: Bool?) -> Color {
        switch passes {
        case true?: KColor.statusOkText
        case false?: KColor.statusWarn
        case nil: KColor.textPrimary
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: M.failLineGap) {
            // Audit 3, D66 (screen 67): Geist Mono 14.
            TextField("", text: $draft.name)
                .textFieldStyle(.plain)
                .textStyle(KType.mono14)
                .foregroundStyle(KColor.textPrimary)
                .focused($nameFocused)
                .onSubmit(add)
                .onChange(of: draft.name) { problem = nil }
                .padding(.horizontal, M.namePaddingX)
                .frame(height: M.nameHeight)
                .kWell(radius: M.nameRadius)
                .overlay {
                    if nameFocused {
                        RoundedRectangle(cornerRadius: M.nameRadius, style: .continuous)
                            .strokeBorder(KColor.glowTo, lineWidth: M.focusRing)
                    }
                }
                .accessibilityLabel("Name")
            if let problem {
                Text(problem).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A mode's steps on the token's ramp (the ramp switch is the row's menu), and its ratio on bg.
    private func picker(_ mode: TokenMode, _ label: String, _ ratio: String, _ passes: Bool?) -> some View {
        let ref = mode == .light ? draft.light : draft.dark
        let ramps = session.systemize?.ramps ?? []
        let ramp = ramps.first { $0.id == ref.rampID }
        return VStack(alignment: .leading, spacing: M.labelGap) {
            HStack {
                // E61: "Light · fuji.600" opens the ramp switch on a click (the row's right-click keeps it too).
                Menu { rampMenu(mode, ref, ramps) } label: {
                    HStack(spacing: KMetrics.Space.x4) {
                        Text(label).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        Icon(.chevronDown, size: M.pickChevron).foregroundStyle(KColor.textHint)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .fixedSize()
                .help("Switch the ramp")
                .accessibilityLabel("\(label), switch the ramp")
                Spacer(minLength: KMetrics.Space.x8)
                // Audit 3, D68 (screen 67): green when it passes, warn when it fails, primary when unmeasured.
                Text(ratio).textStyle(KType.mono12)
                    .foregroundStyle(Self.ratioColour(passes))
            }
            HStack(spacing: M.pickGap) {
                ForEach(ramp?.steps ?? []) { step in
                    let shape = RoundedRectangle(cornerRadius: M.pickRadius, style: .continuous)
                    Button { set(mode, step.ref) } label: {
                        shape.fill(KTrackGradient.colour(step.colour))
                            .frame(height: M.pickHeight)
                            .overlay {
                                if step.ref == ref {
                                    // Screen 67's #f4f4f5 ring, the light foreground in both modes (D16), never dark.
                                    shape.inset(by: -M.pickOutlineOffset - M.pickOutline / 2)
                                        .stroke(KColor.handleRing, lineWidth: M.pickOutline)
                                }
                            }
                            .contentShape(shape)
                    }
                    .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.pickRadius)))
                    .focusEffectDisabled()
                    .accessibilityLabel("\(ramp?.name ?? "").\(step.label)")
                    .accessibilityAddTraits(step.ref == ref ? .isSelected : [])
                }
            }
            .padding(M.pickOutlineOffset + M.pickOutline)
            .contextMenu { rampMenu(mode, ref, ramps) }
        }
    }

    /// The ramps; picking one keeps the step where it can.
    @ViewBuilder private func rampMenu(_ mode: TokenMode, _ ref: StepRef, _ ramps: [SystemizeRamp]) -> some View {
        ForEach(ramps) { r in
            Button(r.name) { if let step = Self.rampSwitch(ref, to: r) { set(mode, step) } }
        }
    }

    /// The step on another ramp: the same step number where it has one, else its first.
    static func rampSwitch(_ ref: StepRef, to ramp: SystemizeRamp) -> StepRef? {
        (ramp.steps.first { $0.ref.step == ref.step } ?? ramp.steps.first)?.ref
    }

    private func set(_ mode: TokenMode, _ ref: StepRef) {
        if mode == .light { draft.light = ref } else { draft.dark = ref }
    }
}

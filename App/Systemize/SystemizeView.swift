import AppKit
import KoppsaColor
import KoppsaTokens
import SwiftUI

/// Systemize (screens 19, 47 and 66): the ramps, each step with its swatch, label and anchor dot, and the semantic
/// tokens with their Light and Dark refs (effective, after enforcement) and the WCAG ratios. A step, a token or a
/// ramp name fills the inspector; a token's Light or Dark cell opens the re-point menu. P pins the selected token,
/// the arrows move through the steps, esc closes ramp settings.
struct SystemizeView: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession

    nonisolated static func scrollID(_ token: String) -> String { "systemize-token-" + token }
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if session.systemizeDark, let dark = session.systemizeDarkView {
                SystemizeDarkScreen(session: session, model: dark)
            } else if let model = session.systemize {
                VStack(alignment: .leading, spacing: M.gap) {
                    if let banner = session.failureBanner {
                        SystemizeFailureCard(session: session, banner: banner).transition(KMotion.transition)
                    }
                    heading("Ramps", note: rampSelected ? "Click a ramp to tune how its steps are made"
                                                        : "Dot marks the palette tone each ramp is built on")
                    RampsCard(session: session, model: model)
                    heading("Semantic tokens", note: "Target 4.5 for text, 3.0 for borders") {
                        // E59: New token, visible (the context menu, the Palette menu and ⌘K open it too).
                        Button { session.openNewToken() } label: {
                            Icon(.plus, size: KMetrics.Button.iconSize)
                            Text("New token")
                        }
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                        .focusEffectDisabled()
                    }
                    TokensCard(session: session, model: model)
                        .contextMenu { Button("New token…") { session.openNewToken() } }
                    if let previews = session.failurePreviews {
                        SystemizeFailurePreviews(before: previews.before, after: previews.after)
                            .transition(KMotion.transition)
                    }
                    // E64 (doc 06 4.8, not drawn on 19 or 20): the contrast matrix for light, then the notices.
                    if let matrix = session.systemizeMatrix(.light) {
                        heading("Contrast", note: "Failing cells move to the nearest passing step")
                        ContrastMatrixCard(session: session, matrix: matrix)
                    }
                    NoticesCard(notices: session.systemizeNotices)
                }
                // Audit 2, I55: the failure card and its before and after previews come and go with KMotion, the
                // ramps and tokens below moving with them.
                .kAppearMotion(value: SystemizeMotionKey(banner: session.failureBanner != nil,
                                                         previews: session.failurePreviews != nil))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Audit 2, I59: a token selected by F, Add token or the arrows comes into view.
        .followsSelection({ session.systemizeShown }, scrollID: { shown in
            if case .token(let id) = shown { return SystemizeView.scrollID(id) }
            return nil
        })
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat]) { session.newTokenShown == nil ? key($0) : .ignored }
        .onAppear { focused = true }
        // E36: after a change made outside the page (a name field, the inspector's controls, a cell's menu), P, F, D
        // and the arrows come back to Systemize unless a text field is being typed in, as on Iterate (D36).
        .onChange(of: session.changeCount) { reclaim() }
        .onChange(of: session.pageKeysRequest) { focused = true }
        .onChange(of: session.systemizeSelection) { reclaim() }
        .onChange(of: session.systemizeDark) { reclaim() }
        // Audit 2, I9: New token's field had the keys; when the dialog goes (Cancel, Esc, a click on the scrim, Add
        // token) they come back to the page.
        .onChange(of: session.newTokenShown == nil) { _, closed in if closed { focused = true } }
    }

    private func reclaim() { if PageKeys.reclaims(textHasFocus: CommandRouter.textHasFocus) { focused = true } }

    private var rampSelected: Bool { if case .ramp = session.systemizeShown { true } else { false } }

    private func heading(_ title: String, note: String) -> some View {
        heading(title, note: note) { EmptyView() }
    }

    private func heading<Trailing: View>(_ title: String, note: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).textStyle(KType.subheading).foregroundStyle(KColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: KMetrics.Space.x8)
            Text(note).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            trailing()
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let action: SystemizeKey.Action?
        switch press.key {
        case .escape: action = .close
        case .leftArrow: action = .move(.left)
        case .rightArrow: action = .move(.right)
        case .upArrow: action = .move(.up)
        case .downArrow: action = .move(.down)
        default:
            var mods = NSEvent.ModifierFlags()
            if press.modifiers.contains(.shift) { mods.insert(.shift) }
            if press.modifiers.contains(.option) { mods.insert(.option) }
            if press.modifiers.contains(.command) { mods.insert(.command) }
            if press.modifiers.contains(.control) { mods.insert(.control) }
            action = SystemizeKey.action(characters: press.characters, modifiers: mods)
        }
        guard let action, !Shortcuts.isMenuBound(SystemizeKey.command(action)) else { return .ignored }
        session.perform(action)
        return .handled
    }

    /// The anchor dot: white on a dark swatch, bg.window on a light one, whichever reads more against the swatch
    /// (screen 19: white on fuji 800, #0b0b0c on sunrise 300; screen 47 keeps white and uses its bg.window).
    static func dotColour(on c: OKLCH) -> Color {
        // Safe: constant hex values from the design tokens.
        let white = OKLCH(hex: KColor.systemizeAnchorDotToken.dark.css)!, window = OKLCH(hex: KColor.bgWindowToken.dark.css)!
        return PaletteSession.contrast(c, white) >= PaletteSession.contrast(c, window) ? KColor.systemizeAnchorDot
            : KColor.bgWindow
    }
}

// MARK: Ramps

private struct RampsCard: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeModel

    var body: some View {
        VStack(alignment: .leading, spacing: M.rampGap) {
            ForEach(model.ramps) { ramp in
                let selected = session.systemizeShown == .ramp(ramp.id)
                row(ramp)
                    .padding(selected ? M.selectedInset : 0)
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: M.selectedRadius, style: .continuous)
                                .strokeBorder(KColor.glowTo, lineWidth: M.selectedRing)
                        }
                    }
                    .padding(selected ? -M.selectedInset : 0)
            }
        }
        .padding(M.rampsPadding)
        .kCard(radius: M.cardRadius)
    }

    private func row(_ ramp: SystemizeRamp) -> some View {
        HStack(alignment: .top, spacing: M.rampGap) {
            Button { session.selectRamp(ramp.id) } label: {
                Text(ramp.name).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                    .lineLimit(1).truncationMode(.tail)
                    .padding(.top, M.rampNameTop)
                    .frame(width: M.rampName, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(KRowButtonStyle(radius: M.rowRadius, surface: KColor.bgCardToken))
            .focusEffectDisabled()
            .accessibilityLabel("Ramp \(ramp.name)")
            .accessibilityHint("Ramp settings")
            HStack(alignment: .top, spacing: M.stepGap) {
                ForEach(ramp.steps) { step in stepView(ramp, step) }
            }
        }
    }

    private func stepView(_ ramp: SystemizeRamp, _ step: SystemizeStep) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.stepRadius, style: .continuous)
        let selected = session.systemizeShown == .step(step.ref)
        return Button { session.selectStep(step.ref) } label: {
            VStack(alignment: .leading, spacing: M.stepLabelGap) {
                shape.fill(KTrackGradient.colour(step.colour))
                    .frame(height: M.stepHeight)
                    .overlay(alignment: .top) {
                        if step.anchor {
                            Circle().fill(SystemizeView.dotColour(on: step.colour))
                                .frame(width: M.anchorDot, height: M.anchorDot)
                                .padding(.top, M.anchorTop)
                        }
                    }
                    .overlay {
                        if selected {
                            shape.strokeBorder(KColor.glowTo, lineWidth: M.selectedRing)
                        }
                    }
                    .kRingHover(shape)
                Text(step.label).textStyle(KType.mono10).foregroundStyle(KColor.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.stepRadius)))
        .focusEffectDisabled()
        .accessibilityLabel("\(ramp.name) \(step.label), \(NumberFormat.hex(step.colour))\(step.anchor ? ", palette tone" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Tokens

/// Four columns in the design's proportions (1.3 : 1 : 1 : 1).
struct FractionColumns: Layout {
    let fractions: [CGFloat]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let total = fractions.reduce(0, +)
        var x = bounds.minX
        for (i, view) in subviews.enumerated() {
            let w = bounds.width * (i < fractions.count ? fractions[i] : 0) / total
            view.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                       proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w
        }
    }
}

private struct TokensCard: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeModel

    var body: some View {
        VStack(spacing: 0) {
            FractionColumns(fractions: M.columns) {
                header("Token")
                header("Light")
                header("Dark")
                header("WCAG, light / dark")
            }
            .padding(M.headerPadding)
            ForEach(Array(model.tokens.enumerated()), id: \.element.id) { i, row in
                tokenRow(row, last: i == model.tokens.count - 1)
                    .id(SystemizeView.scrollID(row.id))
            }
        }
        .padding(M.tokensPadding)
        .kCard(radius: M.cardRadius)
    }

    private func header(_ text: String) -> some View {
        Text(text).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tokenRow(_ row: SystemizeTokenRow, last: Bool) -> some View {
        let selected = session.systemizeShown == .token(row.id)
        return FractionColumns(fractions: M.columns) {
            Button { session.selectToken(row.id) } label: {
                HStack(spacing: M.cellGap) {
                    Text(row.name).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    if row.pinned {
                        Icon(.lock, size: M.statusIcon).foregroundStyle(KColor.textSecondary)
                            .accessibilityLabel("Pinned")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.rowRadius)))
            .focusEffectDisabled()
            refCell(row, .light)
            refCell(row, .dark)
            status(row)
        }
        .frame(height: M.rowHeight)
        .padding(.horizontal, M.rowPaddingX)
        // Audit 2, I57: the row steps on hover as the app's rows do; the selection keeps its fill.
        .kRowHover(selected: selected, radius: M.rowRadius, surface: KColor.bgCardToken)
        .background {
            if selected { RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous).fill(KColor.bgControl) }
        }
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The cell's menu re-points the token for that column's mode: every ramp, then its steps.
    private func refCell(_ row: SystemizeTokenRow, _ mode: TokenMode) -> some View {
        let cell = row.cell(mode)
        let shape = RoundedRectangle(cornerRadius: M.refSwatchRadius, style: .continuous)
        return Menu {
            ForEach(model.ramps) { ramp in
                Menu(ramp.name) {
                    ForEach(ramp.steps) { step in
                        // Audit 2, I72: the menu's own checkmark on the step in use.
                        Toggle(isOn: Binding(get: { step.ref == cell.ref }, set: { _ in
                            session.selectToken(row.id, mode: mode)
                            session.repoint(row.id, mode: mode, to: step.ref)
                        })) {
                            Label {
                                Text("\(ramp.name).\(step.label)")
                            } icon: {
                                Image(nsImage: RoleBar.swatch(step.colour))
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: M.cellGap) {
                shape.fill(KTrackGradient.colour(cell.colour))
                    .frame(width: M.refSwatch, height: M.refSwatch)
                    .overlay {
                        if mode == .dark {
                            shape.inset(by: -KMetrics.Stroke.hairline)
                                .stroke(KColor.systemizeDarkRing, lineWidth: KMetrics.Stroke.hairline)
                        }
                    }
                Text(cell.label).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        // The button style draws the swatch and label whole; the borderless style flattens them to text (E38).
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel("\(row.name) \(mode.rawValue), \(cell.label)")
        .accessibilityHint("Re-point")
    }

    @ViewBuilder private func status(_ row: SystemizeTokenRow) -> some View {
        switch row.status {
        case .ground, .none:
            Text(row.status == .ground ? "ground" : "none").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .measured:
            HStack(spacing: M.cellGap) {
                Icon(row.allPass ? .check : .alertTriangle, size: M.statusIcon)
                    .foregroundStyle(row.allPass ? KColor.statusOk : KColor.statusWarn)
                HStack(spacing: M.cellGap) {
                    ratio(row, .light)
                    Text("/").foregroundStyle(KColor.textHint)
                    ratio(row, .dark)
                }
                .textStyle(KType.mono12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.spoken(row))
        }
    }

    /// Audit 4, A23: "light 4.62, passes; dark 3.10, fails".
    static func spoken(_ row: SystemizeTokenRow) -> String {
        [TokenMode.light, .dark].map { mode in
            let figure = row.ratio(mode).map(PaletteSession.ratioText) ?? ""
            return "\(mode == .light ? "light" : "dark") \(ContrastVerdict.spoken(figure, passes: row.passes(mode)))"
        }.joined(separator: "; ")
    }

    /// Audit 4, A23: the mode that fails carries the mark beside its ratio.
    private func ratio(_ row: SystemizeTokenRow, _ mode: TokenMode) -> some View {
        HStack(spacing: KMetrics.Contrast.failGap) {
            if !row.passes(mode) { FailMark() }
            Text(row.ratio(mode).map(PaletteSession.ratioText) ?? "")
                .foregroundStyle(row.passes(mode) ? KColor.textPrimary : KColor.statusWarn)
        }
    }
}

// MARK: Contrast matrix and notices (doc 06 4.8, E64)

/// Rows: the tokens with a target; columns: the grounds. Each cell its ratio, a failing one in the warning colour;
/// a failing cell the token is measured against moves it to the nearest passing step.
struct ContrastMatrixCard: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let matrix: SystemizeMatrix

    private var fractions: [CGFloat] { [M.matrixNameShare] + Array(repeating: 1, count: matrix.columns.count) }

    var body: some View {
        VStack(spacing: 0) {
            FractionColumns(fractions: fractions) {
                Text("Token").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(matrix.columns, id: \.self) { c in
                    Text(c).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(M.headerPadding)
            ForEach(Array(matrix.rows.enumerated()), id: \.element) { i, row in
                FractionColumns(fractions: fractions) {
                    Text(row).textStyle(KType.mono12half).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(matrix.columns, id: \.self) { column in cell(matrix.cell(row, column)) }
                }
                .frame(height: M.matrixRowHeight)
                .padding(.horizontal, M.rowPaddingX)
                .overlay(alignment: .bottom) {
                    if i < matrix.rows.count - 1 { Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline) }
                }
                .accessibilityElement(children: .contain)
            }
        }
        .padding(M.tokensPadding)
        .kCard(radius: M.cardRadius)
    }

    @ViewBuilder private func cell(_ c: SystemizeMatrix.Cell?) -> some View {
        if let c {
            // Audit 4, A23: a failing cell carries the mark, and every cell speaks its sentence.
            let text = HStack(spacing: KMetrics.Contrast.failGap) {
                if !c.passes { FailMark() }
                Text(c.ratio).textStyle(c.measured ? KType.mono12 : KType.caption)
                    .foregroundStyle(c.passes ? (c.measured ? KColor.textPrimary : KColor.textSecondary) : KColor.statusWarn)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !c.passes, c.measured {
                Button { session.applyMatrixFix(c, mode: matrix.mode) } label: { text.contentShape(Rectangle()) }
                    // Audit 2, I57: a cell that applies a fix steps on hover as a row does.
                    .buttonStyle(KRowButtonStyle(radius: M.rowRadius, surface: KColor.bgCardToken))
                    .focusEffectDisabled()
                    .help(c.help)
                    .accessibilityLabel(c.help)
            } else {
                text.help(c.help).accessibilityElement(children: .ignore).accessibilityLabel(c.help)
            }
        } else {
            Text("–").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Doc 06 4.8's notices list: failures first, or "All contrast targets met.", then the enforcement notices.
struct NoticesCard: View {
    typealias M = KMetrics.Systemize
    let notices: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: M.noticesGap) {
            Text("Notices").textStyle(KType.caption).foregroundStyle(KColor.textHint).accessibilityAddTraits(.isHeader)
            ForEach(notices, id: \.self) { n in
                Text(n).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(M.tokensPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(radius: M.cardRadius)
    }
}

/// Audit 2, I55: what comes and goes on the Systemize page.
struct SystemizeMotionKey: Equatable {
    let banner: Bool
    let previews: Bool
}

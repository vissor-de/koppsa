import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import SwiftUI

/// The editor card of screen 29: the name with Rename, the strip and hex chips (a click marks the accent), the tag
/// rows with suggestions, the live checklist, and the footer with the source, Reject and Mark ready.
struct CuratorEditorCard: View {
    typealias M = KMetrics.Curator
    let service: CuratorService
    @Bindable var editor: CuratorEditor
    @Binding var renaming: Bool
    var onRenameDone: () -> Void = {}
    @FocusState private var nameFocused: Bool
    /// The name when the rename began, for Esc.
    @State private var nameBefore: String?

    var body: some View {
        card
    }

    private var card: some View {
        let tones = editor.palette.tones
        return VStack(alignment: .leading, spacing: M.cardGap) {
            nameRow
            PaletteStrip(hex: tones.map { CuratorEditorCard.hex($0.color) }, radius: M.stripRadius)
                .frame(height: M.stripHeight)
            // Audit 2, I47: one row of equal chips as screen 29 draws them; where they do not fit, they wrap.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: M.hexGap) {
                    ForEach(tones) { tone in hexChip(tone) }
                }
                CuratorFlow(spacing: M.hexGap) {
                    ForEach(tones) { tone in hexChip(tone).fixedSize() }
                }
            }
            VStack(alignment: .leading, spacing: M.rowGap) {
                ForEach(editor.rows, id: \.facet) { row in tagRow(row) }
            }
            checklist
            footer
        }
        .padding(M.cardPadding)
        .kCard(radius: M.cardRadius)
    }

    // MARK: Name

    private var nameRow: some View {
        HStack {
            HStack(alignment: .firstTextBaseline, spacing: M.nameGap) {
                if renaming {
                    TextField("", text: $editor.name)
                        .textFieldStyle(.plain)
                        .textStyle(KType.subheading)
                        .foregroundStyle(KColor.textPrimary)
                        .focused($nameFocused)
                        .onSubmit { renaming = false; onRenameDone() }
                        // Audit 2, I23: focus once the field is there; a click away ends the rename, keeping the
                        // name; Esc puts the name it had back. Either way the curator's keys come back.
                        .onAppear {
                            nameBefore = editor.name
                            nameFocused = true
                        }
                        .onChange(of: nameFocused) { _, now in
                            if !now, renaming { renaming = false; onRenameDone() }
                        }
                        .escapeLayer(.field, active: renaming) {
                            if let nameBefore { editor.name = nameBefore }
                            renaming = false
                            onRenameDone()
                            return true
                        }
                        .accessibilityLabel("Name")
                } else {
                    Text(editor.name).textStyle(KType.subheading).foregroundStyle(KColor.textPrimary)
                }
                Text(editor.queueID).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
                    .layoutPriority(1)
            }
            Spacer(minLength: M.nameGap)
            Button {
                renaming.toggle()
                if !renaming { onRenameDone() }
            } label: {
                Icon(.pencil, size: M.renameIcon).foregroundStyle(KColor.textSecondary)
                    .frame(width: M.renameSize, height: M.renameSize)
                    .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                    .overlay { Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline) }
                    .contentShape(Circle())
            }
            .buttonStyle(KStateButtonStyle(focus: .circle))
            .accessibilityLabel("Rename")
        }
    }

    // MARK: Hex chips and the accent marker

    private func hexChip(_ tone: Tone) -> some View {
        let accent = tone.id == editor.accentToneID
        let shape = RoundedRectangle(cornerRadius: M.hexRadius, style: .continuous)
        return Button {
            editor.accentToneID = accent ? nil : tone.id
        } label: {
            HStack(spacing: M.hexInner) {
                RoundedRectangle(cornerRadius: M.hexSwatchRadius, style: .continuous)
                    .fill(PaletteStrip.colour(Self.hex(tone.color)))
                    .frame(width: M.hexSwatch, height: M.hexSwatch)
                Text(Self.hex(tone.color).lowercased()).textStyle(KType.monoKey)
                    .foregroundStyle(accent ? KColor.textPrimary : KColor.textSecondary)
                Spacer(minLength: 0)
                if accent { Icon(.star, size: KMetrics.Curator.starIcon).foregroundStyle(KColor.textPrimary) }
            }
            .padding(.horizontal, M.hexPaddingX)
            .frame(maxWidth: .infinity)
            .frame(height: M.hexHeight)
            // Audit 2, I57: the chip's well steps on hover as a row on it does.
            .kRowHover(radius: M.hexRadius, surface: KColor.wellToken)
            .background(shape.fill(KColor.well))
            .overlay(shape.strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
            .contentShape(shape)
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.hexRadius)))
        .accessibilityLabel(Self.hex(tone.color))
        .accessibilityValue(accent ? "Accent" : "")
        .help(accent ? "Accent" : "Mark as accent")
    }

    static func hex(_ c: OKLCH) -> String { c.mapped(to: .sRGB).hex }

    // MARK: Tags

    private func tagRow(_ row: CuratorTagRow) -> some View {
        HStack(alignment: .top, spacing: M.labelGap) {
            Text(row.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                .frame(width: M.labelWidth, height: M.chipHeight, alignment: .leading)
            CuratorFlow(spacing: M.chipGap) {
                ForEach(row.chips, id: \.self) { chip in tagChip(chip) }
                plus(row)
            }
        }
    }

    private func tagChip(_ chip: CuratorChip) -> some View {
        let shape = Capsule()
        let focusedChip = chip.suggestion != nil && chip.suggestion == editor.focusedSuggestion
        return Button {
            if let s = chip.suggestion { editor.toggle(s) } else { editor.removeTag(chip.facet, chip.id) }
        } label: {
            Text(chip.title)
                .textStyle(chip.selected ? KType.captionStrong : KType.caption)
                .foregroundStyle(chip.selected ? KColor.textPrimary : (chip.weak ? KColor.textHint : KColor.textSecondary))
                .padding(.horizontal, M.chipPaddingX)
                .frame(height: M.chipHeight)
                .background {
                    if chip.selected { KGradient.primaryFill.clipShape(shape) } else { shape.fill(KColor.well) }
                }
                .overlay {
                    if focusedChip {
                        FocusBorder(shape: shape)
                    } else if !chip.selected {
                        shape.strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if chip.facet == .industry, chip.selected {
                Button("Fit") { editor.setLens(chip.id, .fit) }
                Button("Stand-out") { editor.setLens(chip.id, .standOut) }
            }
        }
        .accessibilityLabel(chip.title)
        .accessibilityValue(chip.selected ? "Tagged" : (chip.weak ? "Weak suggestion" : "Suggestion"))
        .help(chip.weak ? "Weak suggestion" : "")
    }

    private func plus(_ row: CuratorTagRow) -> some View {
        Menu {
            ForEach(row.more, id: \.self) { word in
                Button(word) { editor.addTag(row.facet, word) }
            }
        } label: {
            Icon(.plus, size: M.plusIcon).foregroundStyle(KColor.textSecondary)
                .frame(width: M.chipHeight, height: M.chipHeight)
                .overlay {
                    Circle().strokeBorder(KColor.menuStroke,
                                          style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline, dash: [M.dash, M.dash]))
                }
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(row.more.isEmpty)
        .accessibilityLabel("Add \(row.title.lowercased()) tag")
    }

    // MARK: Checklist

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(editor.checklist, id: \.rule) { item in
                HStack(spacing: M.checkGap) {
                    // Audit 3, D23 (screen 29): a passing icon in status.ok; its value stays secondary.
                    Icon(item.state == .pass ? .check : .alertTriangle, size: M.checkIcon)
                        .foregroundStyle(colour(item.state, pass: KColor.statusOk))
                    Text(item.title).textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                    Spacer(minLength: M.checkGap)
                    Text(item.value).textStyle(KType.mono12)
                        .foregroundStyle(colour(item.state, pass: KColor.textSecondary))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(height: M.checkRow)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, M.checkTop)
        .overlay(alignment: .top) {
            Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
        }
    }

    private func colour(_ state: CuratorCheck.State, pass: Color) -> Color {
        switch state {
        case .pass: pass
        case .warn: KColor.statusWarn
        case .fail: KColor.dangerText
        }
    }

    // MARK: Footer

    /// Audit 2, I47: the source line and the buttons on one line as screen 29 draws them; where they do not fit, the
    /// buttons go under the source line, at the trailing edge.
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                source
                Spacer(minLength: M.footerGap)
                buttons
            }
            VStack(alignment: .trailing, spacing: M.footerGap) {
                source.frame(maxWidth: .infinity, alignment: .leading)
                buttons
            }
        }
    }

    private var source: some View {
        HStack(spacing: 0) {
            Text("Source: ")
            Menu(editor.sourceKind.title) {
                ForEach([SourceKind.original, .reference, .historical], id: \.self) { kind in
                    Button(kind.title) { editor.sourceKind = kind }
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            if editor.sourceKind != .original {
                Text(" · ")
                TextField("note", text: $editor.sourceNote,
                          prompt: Text("note").foregroundStyle(KColor.textTertiary))
                    .textFieldStyle(.plain)
                    .frame(maxWidth: M.noteMaxWidth)
                    .fixedSize()
                    .accessibilityLabel("Source note")
            }
            Text(" · CC BY 4.0")
        }
        .textStyle(KType.caption)
        .foregroundStyle(KColor.textSecondary)
        .fixedSize()
    }

    private var buttons: some View {
        HStack(spacing: M.footerGap) {
            Button { service.reject() } label: {
                Icon(.x, size: KMetrics.Button.iconSize)
                Text("Reject")
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
            Button { accept() } label: {
                Icon(.check, size: KMetrics.Button.iconSize)
                Text("Mark ready")
                // Audit 2, I87: plain Return accepts (CuratorKey), so the button shows ↵ alone.
                ShortcutGlyphs(modifiers: [], key: "↵").foregroundStyle(KColor.primaryShortcut)
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .action))
            .disabled(!editor.canAccept)
        }
        .fixedSize()
    }

    private func accept() { CuratorView.accept(service) }
}

/// Chips that wrap onto new lines (screen 29's flex-wrap rows).
struct CuratorFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let next = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if next > width, !current.items.isEmpty {
                rows.append(current)
                current = ([i], size.width, size.height)
            } else {
                current = (current.items + [i], next, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

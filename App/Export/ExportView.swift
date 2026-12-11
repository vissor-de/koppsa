import KoppsaStore
import KoppsaTokens
import SwiftUI

/// Export (screens 21, 63, 64 and 65): the formats on the left, each with its switch, and the previewed format's
/// files exactly as exported on the right, with Copy.
struct ExportView: View {
    typealias M = KMetrics.Export
    let session: PaletteSession

    var body: some View {
        Group {
            if let model = session.exportScreen {
                VStack(alignment: .leading, spacing: M.gap) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Export").textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: KMetrics.Space.x8)
                        Text(model.summary).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    }
                    HStack(alignment: .top, spacing: M.bodyGap) {
                        FormatList(session: session, model: model)
                        CodePreview(session: session, model: model)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Formats

private struct FormatList: View {
    typealias M = KMetrics.Export
    let session: PaletteSession
    let model: ExportScreen

    var body: some View {
        VStack(spacing: M.rowGap) {
            ForEach(model.rows) { row in
                FormatRow(icon: row.format == .markdown ? .typography : .code, title: row.title, detail: row.detail,
                          selected: row.selected, on: Binding(get: { row.on }, set: { session.setExportFormat(row.format, on: $0) }),
                          select: { session.selectExportFormat(row.format) })
            }
            // Drawn as coming later (doc 07 6.6): off and not available.
            FormatRow(icon: .code, title: "SwiftUI", detail: "Later", selected: false, on: .constant(false), select: nil)
            FormatRow(icon: .layout, title: "Figma variables", detail: "Later", selected: false, on: .constant(false),
                      select: nil)
        }
        .padding(M.listPadding)
        .frame(width: M.listWidth, alignment: .top)
        .kCard(radius: M.cardRadius)
    }
}

private struct FormatRow: View {
    typealias M = KMetrics.Export
    let icon: TablerIcon
    let title: String
    let detail: String
    let selected: Bool
    @Binding var on: Bool
    /// Nil for a format that is not available yet.
    let select: (() -> Void)?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous)
        let available = select != nil
        HStack(spacing: M.rowPartGap) {
            Button { select?() } label: {
                HStack(spacing: M.rowPartGap) {
                    Icon(icon, size: KMetrics.Button.iconSize)
                        .foregroundStyle(available ? KColor.textSecondary : KColor.codeGutter)
                    VStack(alignment: .leading, spacing: M.rowLineGap) {
                        Text(title).textStyle(KType.buttonPrimary)
                            .foregroundStyle(available ? KColor.textPrimary : KColor.textSecondary)
                        Text(detail).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.rowRadius)))
            .focusEffectDisabled()
            .disabled(!available)
            .accessibilityLabel("\(title), \(detail)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(available ? "Shows its file" : "")
            if available {
                Toggle(isOn: $on) { EmptyView() }
                    .toggleStyle(KToggleStyle(gap: 0))
                    .accessibilityLabel("Export \(title)")
            } else {
                // Audit 2, I72: dimmed, as a control that is off limits (Later).
                KToggleTrack(isOn: false).opacity(KMetrics.Control.disabledOpacity).accessibilityHidden(true)
            }
        }
        .padding(M.rowPadding)
        // Audit 2, I57: the row steps on hover as the app's rows do (on the card); the selection keeps its fill.
        .kRowHover(selected: selected, radius: M.rowRadius, surface: KColor.bgCardToken)
        .background { if selected { shape.fill(KColor.exportRowSelected) } }
        .overlay { if selected { shape.strokeBorder(KColor.exportRowSelectedStroke, lineWidth: KMetrics.Stroke.hairline) } }
    }
}

// MARK: Preview

private struct CodePreview: View {
    typealias M = KMetrics.Export
    let session: PaletteSession
    let model: ExportScreen

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: M.previewGap) {
            HStack {
                // E71: the CSS view's three tabs where they fit, else the format's own files; nothing is cut.
                ViewThatFits(in: .horizontal) {
                    tabRow(model.tabs)
                    tabRow(model.tabs.filter { $0.format == model.format })
                }
                Spacer(minLength: KMetrics.Space.x8)
                Button { session.copyExportFile() } label: {
                    Icon(.copy, size: KMetrics.Button.iconSize)
                    Text("Copy")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .code))
                .focusEffectDisabled()
                .accessibilityLabel("Copy \(model.file)")
            }
            ScrollView([.vertical, .horizontal]) {
                CodeLines(text: model.contents, format: model.format)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollIndicators(.never)
            // Audit 2, I53: another file or format opens at its top left.
            .id(model.file)
            .accessibilityLabel("\(model.file), read only")
        }
        .padding(M.previewPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(KColor.codeBackground))
        .overlay(shape.strokeBorder(KColor.codeStroke, lineWidth: KMetrics.Stroke.hairline))
    }

    private func tabRow(_ tabs: [ExportTab]) -> some View {
        HStack(spacing: M.tabGap) {
            ForEach(tabs) { tab($0) }
        }
        .fixedSize()
    }

    private func tab(_ t: ExportTab) -> some View {
        let name = t.file
        let selected = name == model.file
        return Button { session.selectExportTab(t) } label: {
            Text(name).textStyle(KType.mono12)
                .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
                .padding(.horizontal, M.tabPaddingX)
                .frame(height: M.tabHeight)
                .background {
                    if selected { RoundedRectangle(cornerRadius: M.tabRadius, style: .continuous).fill(KColor.bgCard) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(KRowButtonStyle(selected: selected, radius: M.tabRadius, surface: KColor.codeBackgroundToken))
        .focusEffectDisabled()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The file's lines with their numbers, coloured as screens 21 and 63 to 65 draw them.
private struct CodeLines: View {
    typealias M = KMetrics.Export
    let text: String
    let format: ExportFormat

    var body: some View {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // A file ends with a newline; the empty piece after it is not a line.
        let shown = lines.last == "" ? Array(lines.dropLast()) : lines
        // Audit 2, I53: the gutter is its own column and the code one text, so a drag selects a block of lines and
        // the width never changes while scrolling. Both are drawn line on line at the code style's own line height.
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.indices), id: \.self) { i in
                    Text("\(i + 1)").font(KType.code.font).tracking(KType.code.tracking)
                        .foregroundStyle(KColor.codeGutter)
                }
            }
            .frame(width: M.gutter, alignment: .leading)
            .accessibilityHidden(true)
            CodeSyntax.joined(shown, format)
                .fixedSize()
                .textSelection(.enabled)
        }
    }
}

/// Code colours as drawn: names (CSS custom properties, JSON keys with a value) in code.name, their values in
/// code.value, comments in the hint colour, colors.md's headings in the primary colour at 600, the rest secondary.
@MainActor enum CodeSyntax {
    enum Part: Hashable { case plain, comment, heading, name, punctuation, value }

    static func parts(_ line: String, _ format: ExportFormat) -> [(String, Part)] {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        switch format {
        case .markdown:
            return [(line, trimmed.hasPrefix("#") ? .heading : .plain)]
        case .css, .tailwind:
            if trimmed.hasPrefix("/*") { return [(line, .comment)] }
            if trimmed.hasPrefix("--"), let r = line.range(of: ": ") {
                return [(String(line[..<r.lowerBound]), .name), (": ", .punctuation), (String(line[r.upperBound...]), .value)]
            }
            return [(line, .plain)]
        case .dtcg:
            if trimmed.hasPrefix("\""), let r = line.range(of: "\": ") {
                let key = String(line[..<line.index(after: r.lowerBound)])
                let value = String(line[r.upperBound...])
                if trimmed.hasPrefix("\"$") || !value.hasSuffix("{") {
                    return [(key, .name), (": ", .punctuation), (value, .value)]
                }
            }
            return [(line, .plain)]
        }
    }

    /// Audit 2, I53: the file as one text, each line in its own colours and style (colors.md's headings at 600).
    static func joined(_ lines: [String], _ format: ExportFormat) -> Text {
        lines.enumerated().reduce(Text("")) { text, item in
            let parts = parts(item.element, format)
            let style = parts.first?.1 == .heading ? KType.codeStrong : KType.code
            let line = parts.reduce(Text("")) { t, part in
                t + Text(part.0).font(style.font).tracking(style.tracking).foregroundStyle(colour(part.1))
            }
            return item.offset == 0 ? line : text + Text("\n").font(KType.code.font) + line
        }
    }

    static func colour(_ part: Part) -> Color {
        switch part {
        case .plain, .punctuation: KColor.textSecondary
        case .comment: KColor.textSecondary
        case .heading: KColor.textPrimary
        case .name: KColor.codeName
        case .value: KColor.codeValue
        }
    }
}

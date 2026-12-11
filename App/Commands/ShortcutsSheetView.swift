import SwiftUI

/// The keyboard shortcuts sheet (screen 37; ⌘/ and Help > Keyboard shortcuts): centred on the dialog scrim, the
/// title, the find field and close, then the shortcut table in four columns. esc closes it.
struct ShortcutsSheetView: View {
    typealias M = KMetrics.ShortcutSheet
    let close: () -> Void
    @State private var find = ""
    @FocusState private var findFocused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                KColor.dialogScrim
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                sheet.frame(width: min(M.width, geo.size.width - 2 * M.margin))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .onAppear { findFocused = true }
        .onKeyPress(.escape) { close(); return .handled }
    }

    var sheet: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            header
            HStack(alignment: .top, spacing: M.columnGap) {
                ForEach(Array(ShortcutSheet.filter(find).enumerated()), id: \.offset) { _, column in
                    VStack(alignment: .leading, spacing: M.groupGap) {
                        ForEach(column, id: \.title) { group($0) }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .padding(.top, M.paddingTop)
        .padding(.horizontal, M.paddingX)
        .padding(.bottom, M.paddingBottom)
        .kPanel(radius: M.radius, wash: .sheet)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ShortcutSheet.title)
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        HStack {
            HStack(alignment: .firstTextBaseline, spacing: M.titleGap) {
                Text(ShortcutSheet.title).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(ShortcutSheet.subtitle).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
            Spacer(minLength: M.headerGap)
            HStack(spacing: M.headerGap) {
                findField
                Button(action: close) {
                    Icon(.x, size: M.closeIcon).foregroundStyle(KColor.textSecondary)
                        .frame(width: M.close, height: M.close)
                        .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                        .overlay(Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
                        .contentShape(Circle())
                }
                .buttonStyle(KStateButtonStyle())
                .focusEffectDisabled()
                .accessibilityLabel("Close")
            }
        }
    }

    private var findField: some View {
        let shape = Capsule(style: .continuous)
        return HStack(spacing: M.findGap) {
            Icon(.search, size: M.findIcon).foregroundStyle(KColor.textHint)
            TextField("", text: $find, prompt: Text(ShortcutSheet.findPlaceholder).foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.callout)
                .foregroundStyle(KColor.textPrimary)
                .focused($findFocused)
                .onKeyPress(.escape) { close(); return .handled }
                .accessibilityLabel(ShortcutSheet.findPlaceholder)
        }
        .padding(.horizontal, M.findPaddingX)
        .frame(width: M.findWidth, height: M.findHeight)
        .background(KColor.well, in: shape)
        .overlay(shape.strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
    }

    private func group(_ g: ShortcutSheet.Group) -> some View {
        VStack(alignment: .leading, spacing: M.rowGap) {
            Text(g.title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                .padding(.bottom, M.groupTitleBottom)
                .accessibilityAddTraits(.isHeader)
            ForEach(g.rows, id: \.title) { row in
                HStack(spacing: M.rowInnerGap) {
                    Text(row.title).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                        // K5a: five columns at the smallest window; a long title steps down a little, never cut.
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    HStack(spacing: M.capGap) {
                        ForEach(Array(row.keys.enumerated()), id: \.offset) { _, k in KeyCapView(keys: k) }
                    }
                }
                .frame(height: M.rowHeight)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// One key cap of the sheet (screen 37): 24 high, at least 22 wide, radius 7, #2a2b2f to bg.card with the card
/// stroke, the keys in Geist Mono 12, text.primary.
struct KeyCapView: View {
    typealias M = KMetrics.ShortcutSheet
    let keys: KeyCombo

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.capRadius, style: .continuous)
        ShortcutGlyphs(modifiers: keys.icons, key: keys.keyText, style: KType.mono12, prefix: keys.glyphs.joined())
            .foregroundStyle(KColor.textPrimary)
            .padding(.horizontal, M.capPaddingX)
            .frame(minWidth: M.capMinWidth, minHeight: M.capHeight, maxHeight: M.capHeight)
            .background {
                LinearGradient(colors: [KColor.shortcutCapTop, KColor.bgCard], startPoint: .top, endPoint: .bottom)
                    .clipShape(shape.inset(by: 1))
            }
            .overlay(shape.strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
    }
}

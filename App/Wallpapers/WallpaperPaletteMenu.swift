import KoppsaStore
import SwiftUI

/// The palette menu (screen 90): search, the palettes open in this window and its tabs, Recent, the two most recent
/// of Your library with All palettes…, and Browse the library…, then the note. All palettes… and Browse the
/// library… are searchable lists in the same popover. In the editor a choice changes the wallpaper's palette (one
/// undo step); from the empty state's Pick a palette it makes a Mesh from it and opens it.
struct WallpaperPaletteMenu: View {
    typealias M = KMetrics.Wallpaper

    enum Mode { case change, create }
    enum Page: Hashable { case main, yours, library }

    let session: PaletteSession
    let model: WallpapersModel
    let mode: Mode
    let close: () -> Void
    @State private var page: Page
    @State private var query: String
    @FocusState private var searchFocused: Bool
    /// Audit 2, I77: the row the arrow keys are on, ringed (Library's filter menu, I37); Return picks it, or the
    /// first row shown when none is.
    @State private var highlighted: Int?

    init(session: PaletteSession, model: WallpapersModel, mode: Mode, page: Page = .main, query: String = "",
         close: @escaping () -> Void) {
        self.session = session
        self.model = model
        self.mode = mode
        self.close = close
        _page = State(initialValue: page)
        _query = State(initialValue: query)
    }

    /// The palette the wallpaper follows now: checked in Open.
    private var current: UUID? { mode == .change ? model.editor?.recipe.paletteID : nil }

    /// Loaded before the menu opens (with the editor and home): nothing fills in after it is shown.
    private var lists: WallpaperPaletteMenuLists { model.paletteMenuLists }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.menuRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            search
            // One height for every page and every search: the lists scroll inside it, so typing or moving to All
            // palettes… never resizes the menu.
            Group {
                switch page {
                case .main where query.isEmpty:
                    ScrollView(.vertical) { VStack(alignment: .leading, spacing: 0) { main } }
                        .scrollBounceBehavior(.basedOnSize)
                case .main: results(WallpaperPaletteMenuLists.filter(lists.allYours, query)
                                    + WallpaperPaletteMenuLists.filter(lists.library, query))
                case .yours: list("Your library", WallpaperPaletteMenuLists.filter(lists.allYours, query))
                case .library: list("Library", WallpaperPaletteMenuLists.filter(lists.library, query))
                }
            }
            .frame(height: M.paletteMenuBodyHeight, alignment: .top)
            Text("Tones are matched by role first, then by lightness. The composition stays.")
                .textStyle(KType.captionLoose)
                .foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(EdgeInsets(top: M.noteTop, leading: M.groupLeading, bottom: M.noteBottom,
                                    trailing: M.groupTrailing))
        }
        .padding(M.menuPadding)
        .frame(width: M.menuWidth)
        .background(KGradient.wallpaperMenuFill, in: shape)
        .kGradientStroke(shape, .wallpaperMenu)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mode == .change ? "Palette for this wallpaper" : "Pick a palette")
        // Focused from its first frame, not a pass after it.
        .defaultFocus($searchFocused, true)
        .onChange(of: query) { highlighted = nil }
        .onChange(of: page) { highlighted = nil }
        .escapeLayer(.popover, active: true) {
            // Audit 2, I61: typed search text clears first, as a search field's Esc does.
            if !query.isEmpty { query = ""; return true }
            if page != .main { page = .main; query = ""; return true }
            close()
            return true
        }
    }

    // MARK: Parts

    private var search: some View {
        let shape = RoundedRectangle(cornerRadius: M.searchRadius, style: .continuous)
        return HStack(spacing: M.searchGap) {
            Icon(.search, size: M.searchIcon).foregroundStyle(KColor.textHint)
            TextField("", text: $query, prompt: Text(placeholder).foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.callout)
                .foregroundStyle(KColor.textPrimary)
                .focused($searchFocused)
                // Audit 2, I77: Return picks the ringed row, or the first; Up and Down move through the rows.
                .onSubmit { pickHighlighted() }
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .accessibilityLabel(placeholder)
        }
        .padding(.horizontal, M.searchPaddingX)
        .frame(height: M.searchHeight)
        .background(KColor.well, in: shape)
        .overlay { shape.strokeBorder(KColor.wallpaperMenuLine, lineWidth: KMetrics.Stroke.hairline) }
        .padding(EdgeInsets(top: M.searchMarginTop, leading: M.searchMarginX, bottom: M.searchMarginBottom,
                            trailing: M.searchMarginX))
    }

    /// The rows the keys move through, in the order shown (the More rows are left out: they open pages).
    var shownChoices: [WallpaperPaletteChoice] {
        Self.shownChoices(page: page, query: query, lists: lists)
    }

    static func shownChoices(page: Page, query: String, lists: WallpaperPaletteMenuLists) -> [WallpaperPaletteChoice] {
        switch page {
        case .main where query.isEmpty: lists.open + lists.recent + lists.yourLibrary
        case .main: WallpaperPaletteMenuLists.filter(lists.allYours, query) + WallpaperPaletteMenuLists.filter(lists.library, query)
        case .yours: WallpaperPaletteMenuLists.filter(lists.allYours, query)
        case .library: WallpaperPaletteMenuLists.filter(lists.library, query)
        }
    }

    /// Up and Down: from no row, Down takes the first and Up the last; they stay at the ends.
    static func moved(_ highlighted: Int?, by step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let h = highlighted else { return step > 0 ? 0 : count - 1 }
        return min(max(0, h + step), count - 1)
    }

    private func move(_ step: Int) {
        highlighted = Self.moved(highlighted, by: step, count: shownChoices.count)
        KKeyboardNavigation.shared.began()
        // Audit 4, A21: the search field keeps focus, so the ringed row is spoken.
        let choices = shownChoices
        if let i = highlighted, choices.indices.contains(i) { KAnnounce.post(Self.spoken(choices[i])) }
    }

    nonisolated static func spoken(_ c: WallpaperPaletteChoice) -> String { "\(c.name), \(c.detail)" }

    private func pickHighlighted() {
        let choices = shownChoices
        guard let choice = choices.indices.contains(highlighted ?? 0) ? choices[highlighted ?? 0] : nil else { return }
        choose(choice)
    }

    private var placeholder: String {
        switch page {
        case .main: "Search palettes"
        case .yours: "Search Your library"
        case .library: "Search the library"
        }
    }

    @ViewBuilder private var main: some View {
        if !lists.open.isEmpty {
            group("Open")
            ForEach(lists.open) { row($0) }
            divider
        }
        if !lists.recent.isEmpty {
            group("Recent")
            ForEach(lists.recent) { row($0) }
            divider
        }
        group("Your library")
        ForEach(lists.yourLibrary) { row($0) }
        moreRow("All palettes…", count: lists.allYours.count) { page = .yours; query = "" }
        divider
        moreRow("Browse the library…", count: lists.library.count) { page = .library; query = "" }
    }

    private func list(_ title: String, _ choices: [WallpaperPaletteChoice]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            group(title)
            scrolling(choices)
        }
    }

    private func results(_ choices: [WallpaperPaletteChoice]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            group(choices.isEmpty ? "No palettes match" : "Palettes")
            scrolling(choices)
        }
    }

    private func scrolling(_ choices: [WallpaperPaletteChoice]) -> some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 0) { ForEach(choices) { row($0) } }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func group(_ title: String) -> some View {
        Text(title)
            .textStyle(KType.footnote)
            .foregroundStyle(KColor.textHint)
            .padding(EdgeInsets(top: M.groupTop, leading: M.groupLeading, bottom: M.groupBottom,
                                trailing: M.groupTrailing))
            .accessibilityAddTraits(.isHeader)
    }

    private var divider: some View {
        Rectangle().fill(KColor.wallpaperMenuLine).frame(height: KMetrics.Stroke.hairline)
            .padding(.vertical, M.dividerMarginY)
            .padding(.horizontal, M.dividerMarginX)
            .accessibilityHidden(true)
    }

    private func row(_ choice: WallpaperPaletteChoice) -> some View {
        let checked = current.map { choice.source == .yours($0) } ?? false
        let ringed = highlighted.map { shownChoices.indices.contains($0) && shownChoices[$0].id == choice.id } ?? false
        return Button { choose(choice) } label: {
            rowLabel(check: checked, hex: choice.hex, name: choice.name, detail: choice.detail)
        }
        .buttonStyle(KMenuRowStyle(selected: checked, radius: M.rowRadius))
        .focusEffectDisabled()
        .overlay {
            if ringed {
                FocusBorder(shape: RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous))
                    .padding(.vertical, KMetrics.Shell.rowFillInsetY)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel("\(choice.name), \(choice.detail)")
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

    private func moreRow(_ title: String, count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(check: false, hex: nil, name: title, detail: "\(count)") }
            .buttonStyle(KMenuRowStyle(radius: M.rowRadius))
            .focusEffectDisabled()
    }

    private func rowLabel(check: Bool, hex: [String]?, name: String, detail: String) -> some View {
        HStack(spacing: M.menuRowGap) {
            Group {
                if check { Icon(.check, size: M.rowCheck) } else { Color.clear }
            }
            .frame(width: M.rowCheck, height: M.rowCheck)
            Group {
                if let hex { WallpaperStrip(tones: hex, radius: M.stripRadius) } else { Color.clear }
            }
            .frame(width: M.rowStripWidth, height: M.rowStripHeight)
            Text(name).textStyle(KType.callout).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(detail).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary).lineLimit(1)
        }
        .foregroundStyle(KColor.textPrimary)
        .padding(.horizontal, M.rowPaddingX)
        .frame(height: M.rowHeight)
        .contentShape(Rectangle())
    }

    private func choose(_ choice: WallpaperPaletteChoice) {
        close()
        switch mode {
        case .change:
            Task { await model.choosePalette(choice.source) }
        case .create:
            Task {
                if let id = await model.create(form: .mesh, from: choice.source) { session.destination = .wallpaper(id) }
            }
        }
    }
}

/// Where the palette menu sits: A6, as every menu, under its pill, 6 below, right edges aligned.
extension WallpaperPaletteMenu {
    static var spec: WallpaperPopoverPlacement.Spec { WallpaperPopoverPlacement.menu }
}

/// When the palette menus' lists are loaded again: the store changed or a wallpaper came or went.
struct PaletteMenuListsKey: Hashable {
    let store: Int
    let wallpapers: Int
}

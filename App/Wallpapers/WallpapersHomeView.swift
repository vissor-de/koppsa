import AppKit
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import SwiftUI

/// Wallpapers home (screen 85): the title, Last edited, and a three-column grid whose first card is New
/// wallpaper; with no wallpapers, the empty state (89). One click selects a card (the inspector shows it), a
/// double-click or Return opens it; ⌘N is New wallpaper.
struct WallpapersHomeView: View {
    typealias M = KMetrics.Wallpaper
    let session: PaletteSession
    let model: WallpapersModel
    @FocusState private var gridFocused: Bool
    @State private var now = Date()
    /// K5a: the card the keyboard moved to wears the focus ring while the grid has the keys; a click takes it off.
    @State private var keyboardCursor = false
    /// Audit 2, I76: the arrows are on New wallpaper.
    @State private var newCellCursor = false
    /// Each card's frame in the window, for the menu key's menu.
    @State private var frames: [UUID: CGRect] = [:]
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Group {
            if model.isEmpty {
                WallpapersEmptyView(session: session, model: model)
            } else {
                home
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Pick a palette's lists, ready before it opens.
        .task(id: PaletteMenuListsKey(store: services?.storeRevision ?? 0, wallpapers: model.entries.count)) {
            await model.refreshPaletteMenuLists(session: session)
        }
    }

    @State private var cardFrames = CardFrames()

    nonisolated static func scrollID(_ id: UUID) -> String { "wallpaper-card-" + id.uuidString }

    private var home: some View {
        VStack(alignment: .leading, spacing: M.homeGap) {
            header
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: M.columnGap, alignment: .top),
                                     count: model.gridColumns),
                      alignment: .leading, spacing: M.rowGap) {
                newCard
                ForEach(Array(model.entries.enumerated()), id: \.element.id) { i, entry in
                    card(entry)
                        .id(Self.scrollID(entry.id))
                        // Audit 2, I60: where each card is, for a right-click to select it.
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrames.frames[entry.id] = $0 }
                        .onAppear { model.cardAppeared(at: i + 1) }
                }
            }
            // Audit 4, A17: more columns at the drawn card width on a large display.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                let c = ShellLayout.gridColumns(width: width, drawn: M.columns, gap: M.columnGap, inspector: true)
                if c != model.gridColumns { model.gridColumns = c }
            }
        }
        // Audit 2, I59: the selected card comes into view (arrows, Duplicate, Restore).
        .followsSelection({ model.selection }, scrollID: { Self.scrollID($0) })
        // Audit 2, I60: a right-click selects the card under it before its menu opens, as a click does.
        .background {
            RightMouseDownReader { point in
                if let id = CardFrames.card(at: point, in: cardFrames.frames) { model.selection = id }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($gridFocused)
        .onKeyPress(phases: .down) { key($0) }
        .onAppear {
            gridFocused = true
            now = Date()
        }
        // Audit 2, I76: a click or a menu choosing a card leaves New wallpaper; a rename gives the keys back.
        .onChange(of: model.selection) { _, s in if s != nil { newCellCursor = false } }
        .onChange(of: model.renameEnded) { gridFocused = true }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: M.headerGap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("Wallpapers").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                Text(model.subtitle).textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            Spacer(minLength: 0)
            // The only order until K5 (doc 10 2). Audit 2, I72 (decided): plain caption text, no chevron or fill,
            // until sorting exists, so it does not look like a menu.
            Text("Last edited")
                .textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
                .frame(height: M.sortHeight)
                .accessibilityLabel("Sorted by last edited")
        }
    }

    // MARK: Cards

    private var newCard: some View {
        Button { Task { await model.newFromOpenPalette(in: session) } } label: {
            VStack(alignment: .leading, spacing: M.cardGap) {
                VStack(spacing: M.newGap) {
                    Icon(.plus, size: M.newIcon)
                    Text("New wallpaper")
                }
                .textStyle(KType.callout)
                .foregroundStyle(KColor.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: M.cardThumbHeight)
                .overlay {
                    RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
                        .strokeBorder(KColor.wallpaperNewCardDash,
                                      style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline, dash: M.dash))
                }
                .overlay { KHoverOutline(shape: RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)) }
                // Audit 2, I76: the keyboard's cursor on New wallpaper, as on a card.
                .overlay {
                    if newCellCursor, keyboardCursor, gridFocused {
                        FocusBorder(shape: RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
                            .inset(by: -M.focusRingOffset(outside: M.selectedOutlineOffset))).allowsHitTesting(false)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous))
                Text("From the open palette or any in Your library")
                    .textStyle(KType.caption)
                    .foregroundStyle(KColor.textSecondary)
                    // Audit 4, A16: two lines where the card is narrower than the caption (up to about 1440).
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .kCardHover()
    }

    private func card(_ entry: WallpaperEntry) -> some View {
        let selected = model.selection == entry.id
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: M.cardGap) {
            WallpaperThumbnail(recipe: entry.recipe, palette: model.palette(for: entry.recipe), radius: M.cardRadius,
                               remember: { [thumbnails = model.thumbnails] in thumbnails.cardPoints = $0 })
                .frame(height: M.cardThumbHeight)
                .overlay { KHoverOutline(shape: shape) }
                .overlay {
                    if selected {
                        shape.inset(by: M.outlineInset(M.selectedOutlineOffset))
                            .stroke(KColor.textPrimary, lineWidth: M.selectedOutline)
                    }
                }
                .overlay {
                    if selected, keyboardCursor, gridFocused {
                        FocusBorder(shape: shape.inset(by: -M.focusRingOffset(outside: M.selectedOutlineOffset)))
                            .allowsHitTesting(false)
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames[entry.id] = $0 }
            VStack(alignment: .leading, spacing: M.cardTextGap) {
                HStack {
                    // K5: a double-click on the name renames (screen 61's field).
                    WallpaperNameField(id: entry.id, name: entry.recipe.name, style: KType.buttonPrimary, model: model,
                                       doubleClick: true, place: .card) { _ in
                        model.selection = entry.id
                        gridFocused = true
                    }
                    Spacer(minLength: M.metaGap)
                    Text(WallpaperAge.card(entry.edited, now: now)).textStyle(KType.footnote)
                        .foregroundStyle(KColor.textTertiary)
                }
                HStack(spacing: M.metaGap) {
                    WallpaperStrip(tones: model.palette(for: entry.recipe).map(WallpapersModel.hex)
                                   ?? (entry.recipe.frozen ?? []).map(\.color.hex),
                                   radius: M.stripRadius)
                        .frame(width: M.cardStripWidth, height: M.cardStripHeight)
                    Text(model.formLine(for: entry.recipe)).lineLimit(1)
                }
                .textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
            }
        }
        .contentShape(Rectangle())
        .kCardHover()
        .onClick { n in
            model.selection = entry.id
            gridFocused = true
            keyboardCursor = false
            if KClick.isDouble(n) { session.destination = .wallpaper(entry.id) }
        }
        // K5: the wallpaper menu (…) as the card's context menu. Audit 2, I60: opening it selects the card, as a
        // right-click does in Your library and Library.
        .contextMenu {
            WallpaperMenuItems(frozen: entry.recipe.frozen != nil, canFollow: model.canFollow(entry),
                               showsDeleteKey: true) { model.perform($0, on: entry.id, session: session, place: .card) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(WallpaperAccessibility.cardLabel(name: entry.recipe.name, form: entry.recipe.form,
                                                             palette: model.paletteName(for: entry.recipe),
                                                             edited: entry.edited, now: now))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { session.destination = .wallpaper(entry.id) }
        .accessibilityAction(named: "Rename") { model.perform(.rename, on: entry.id, session: session, place: .card) }
        .accessibilityAction(named: "Duplicate") { model.perform(.duplicate, on: entry.id, session: session, place: .card) }
        .accessibilityAction(named: "Delete") { model.perform(.delete, on: entry.id, session: session, place: .card) }
    }

    /// K5a: the Menu key or ⇧F10 on a selected card: its … menu at the card.
    private func openCardMenu() -> Bool {
        guard let id = model.selection, let entry = model.entries.first(where: { $0.id == id }),
              let view = session.hostWindow()?.contentView, let frame = frames[id] else { return false }
        let menu = WallpaperCardMenu.make(frozen: entry.recipe.frozen != nil, canFollow: model.canFollow(entry)) {
            model.perform($0, on: id, session: session, place: .card)
        }
        let y = view.isFlipped ? frame.minY + M.cardThumbHeight / 2 : view.bounds.height - frame.minY - M.cardThumbHeight / 2
        menu.popUp(positioning: nil, at: NSPoint(x: frame.minX + M.cardThumbHeight / 2, y: y), in: view)
        return true
    }

    // MARK: Keys

    /// Arrows move the selection, Return opens, the Menu key (⇧F10) opens the card's menu. ⌘N, ⌘D and ⌘⌫ are menu
    /// items (File > New window runs New wallpaper here; Edit > Duplicate wallpaper, Delete wallpaper).
    private func key(_ press: KeyPress) -> KeyPress.Result {
        if WallpaperCardMenu.isMenuKey(characters: press.characters, shift: press.modifiers.contains(.shift)) {
            return openCardMenu() ? .handled : .ignored
        }
        guard press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else { return .ignored }
        let ids = model.entries.map(\.id)
        if press.key == .return {
            // Audit 2, I76 (decided): Return on New wallpaper creates one, as its click does.
            if newCellCursor {
                Task { await model.newFromOpenPalette(in: session) }
                return .handled
            }
            if let id = model.selection {
                session.destination = .wallpaper(id)
                return .handled
            }
        }
        guard let arrow = YourLibraryView.arrow(press.key) else { return .ignored }
        let current = newCellCursor ? 0 : model.selection.flatMap { ids.firstIndex(of: $0) }.map { $0 + 1 }
        guard let next = Self.nextCell(from: current, arrow: arrow, count: ids.count + 1, columns: model.gridColumns) else {
            return .handled
        }
        keyboardCursor = true
        KKeyboardNavigation.shared.began()
        if next == 0 {
            newCellCursor = true
            model.selection = nil
            if current != 0 { KAnnounce.post("New wallpaper") }
        } else {
            newCellCursor = false
            model.selection = ids[next - 1]
            // Audit 4, A21: the card an arrow lands on is spoken.
            if next != current, let entry = model.entries.first(where: { $0.id == ids[next - 1] }) {
                KAnnounce.post(entry.recipe.name)
            }
        }
        return .handled
    }

    /// Audit 2, I76 (decided): the grid's cells are New wallpaper (0), then the wallpapers. An arrow moves one cell,
    /// or a row; past an edge (Up on the first row, Down onto a row's missing cell) it stays put instead of
    /// jumping sideways. With nothing chosen yet, any arrow lands on the first cell. Nil: stay.
    static func nextCell(from current: Int?, arrow: YourLibraryModel.Arrow, count: Int, columns: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let current else { return 0 }
        let next: Int
        switch arrow {
        case .left: next = current - 1
        case .right: next = current + 1
        case .up: next = current - columns
        case .down: next = current + columns
        }
        return (0..<count).contains(next) ? next : nil
    }
}

/// A palette's tones from "#RRGGBB" strings, 2 apart.
struct WallpaperStrip: View {
    let tones: [String]
    let radius: CGFloat

    var body: some View { PaletteStrip(hex: tones, radius: radius) }
}

/// Screen 89: three ways in, then the ⌘N line.
struct WallpapersEmptyView: View {
    typealias M = KMetrics.Wallpaper
    let session: PaletteSession
    let model: WallpapersModel
    @State private var highlighted: WallpaperStartCard.Kind = .mesh
    @State private var picking = false
    @FocusState private var focused: Bool

    /// Audit 2, I76: Left and Right move the highlight across the start cards (staying at the ends); Return runs it.
    static func moved(_ kind: WallpaperStartCard.Kind, by step: Int, in kinds: [WallpaperStartCard.Kind])
        -> WallpaperStartCard.Kind {
        guard let i = kinds.firstIndex(of: kind) else { return kinds.first ?? kind }
        return kinds[min(max(0, i + step), kinds.count - 1)]
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isEmpty else { return .ignored }
        let kinds = model.startCards.map(\.kind)
        switch press.key {
        case .leftArrow: highlighted = Self.moved(highlighted, by: -1, in: kinds)
        case .rightArrow: highlighted = Self.moved(highlighted, by: 1, in: kinds)
        case .return:
            guard let card = model.startCards.first(where: { $0.kind == highlighted }) else { return .ignored }
            run(card)
        default: return .ignored
        }
        return .handled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: M.emptyGap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("Wallpapers").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                Text("Turn any palette into a desktop picture. Start with one of these.")
                    .textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            HStack(alignment: .top, spacing: M.startColumnGap) {
                ForEach(model.startCards) { card in
                    startCard(card).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            HStack(spacing: M.footerGap) {
                Text("Or press")
                Text("⌘N").textStyle(KType.monoKey)
                Text("for a new wallpaper from the open palette.")
            }
            .textStyle(KType.callout)
            .foregroundStyle(KColor.textSecondary)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { key($0) }
        .onAppear { focused = true }
    }

    private func startCard(_ card: WallpaperStartCard) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.startRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: M.startGap) {
            thumbnail(card)
                .frame(height: M.startThumbHeight)
                .overlay {
                    if highlighted == card.kind {
                        shape.inset(by: M.outlineInset(M.selectedOutlineOffset))
                            .stroke(KColor.textPrimary, lineWidth: M.selectedOutline)
                    }
                }
                // Home scrolls: the palette menu opens in the popover panel, never clipped by it or the window.
                .overlay(alignment: .top) {
                    if card.kind == .pick {
                        Color.clear.frame(height: 0)
                            .wallpaperPanel(isPresented: picking, spec: WallpaperPaletteMenu.spec, design: .paletteMenu,
                                            onClose: { picking = false }) {
                                WallpaperPaletteMenu(session: session, model: model, mode: .create) { picking = false }
                            }
                            .allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: M.startTextGap) {
                Text(card.title).textStyle(KType.sectionTitle).foregroundStyle(KColor.textPrimary).lineLimit(1)
                Text(card.description).textStyle(KType.calloutNote).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: M.metaGap) {
                    if let hex = card.choice?.hex {
                        WallpaperStrip(tones: hex, radius: M.stripRadius)
                            .frame(width: M.cardStripWidth, height: M.startStripHeight)
                    }
                    Text(card.meta).lineLimit(1)
                }
                .textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
            }
        }
        .contentShape(Rectangle())
        .kCardHover()
        .onHover { if $0 { highlighted = card.kind } }
        .onTapGesture { run(card) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { run(card) }
    }

    @ViewBuilder private func thumbnail(_ card: WallpaperStartCard) -> some View {
        switch card.kind {
        case .mesh, .aurora:
            WallpaperThumbnail(recipe: card.form.flatMap { form in
                                   card.palette.flatMap {
                                       try? WallpaperRecipe.makeDefault(form: form, palette: $0, seed: 1,
                                                                        aspect: WallpaperDisplay.aspect(model.displaySize()))
                                   }
                               },
                               palette: card.palette, radius: M.startRadius)
        case .pick:
            let shape = RoundedRectangle(cornerRadius: M.startRadius, style: .continuous)
            VStack(spacing: M.pickGap) {
                VStack(spacing: M.pickStripGap) {
                    ForEach(Array(model.pickStrips.enumerated()), id: \.offset) { _, hex in
                        WallpaperStrip(tones: hex, radius: M.stripRadius)
                            .frame(width: M.pickStripWidth, height: M.pickStripHeight)
                    }
                }
                Icon(.plus, size: M.newIcon).foregroundStyle(KColor.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KColor.wallpaperPickFill, in: shape)
            .overlay {
                shape.strokeBorder(KColor.wallpaperNewCardDash,
                                   style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline, dash: M.dash))
            }
        }
    }

    private func run(_ card: WallpaperStartCard) {
        highlighted = card.kind
        switch card.kind {
        case .mesh, .aurora:
            guard let form = card.form, let source = card.choice?.source else { return }
            Task {
                if let id = await model.create(form: form, from: source) { session.destination = .wallpaper(id) }
            }
        case .pick:
            guard !WallpaperPopoverCenter.shared.isClosingClick() else { return }
            model.openPaletteMenu(session: session) { picking = true }
        }
    }
}

// MARK: Inspectors

/// Screen 85's inspector: the selected wallpaper.
struct WallpaperHomeInspector: View {
    typealias M = KMetrics.Wallpaper
    let session: PaletteSession
    let model: WallpapersModel
    let entry: WallpaperEntry

    var body: some View {
        VStack(alignment: .leading, spacing: M.homeInspectorGap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: M.inspectorTitleGap) {
                    Text("Wallpaper").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    WallpaperNameField(id: entry.id, name: entry.recipe.name, style: KType.heading, model: model,
                                       doubleClick: true, place: .homeInspector)
                }
                Spacer(minLength: M.buttonsGap)
                // Screen 94: the menu as a popover under the … button.
                WallpaperMenuButton(frozen: entry.recipe.frozen != nil, canFollow: model.canFollow(entry)) {
                    model.perform($0, on: entry.id, session: session, place: .homeInspector)
                }
            }
            WallpaperThumbnail(recipe: entry.recipe, palette: model.palette(for: entry.recipe), radius: M.cardRadius,
                               remember: { [thumbnails = model.thumbnails] in thumbnails.inspectorPoints = $0 })
                .frame(height: M.inspectorThumbHeight)
            VStack(spacing: M.rowsGap) {
                WallpaperValueRow(label: "Form", value: entry.recipe.form.title)
                WallpaperValueRow(label: "Palette", value: model.paletteName(for: entry.recipe) ?? "Not found")
                WallpaperValueRow(label: "Colours", value: entry.recipe.frozen == nil ? "follow the palette" : "frozen")
                WallpaperValueRow(label: "Last export", value: WallpaperOutputs.lastExport(entry.document.export))
                WallpaperValueRow(label: "Desktop", value: WallpaperOutputs.desktopLine(entry.document.desktop))
                WallpaperValueRow(label: "Edited", value: WallpaperAge.inspector(entry.edited, now: Date()))
            }
            WallpaperDivider()
            VStack(spacing: M.buttonsGap) {
                // Visar's decision (ca67422): "Open" without the return glyph; Return still opens.
                Button { session.destination = .wallpaper(entry.id) } label: {
                    Text("Open").frame(maxWidth: .infinity)
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .large))
                // K4b: every display, toasts in the window's stack.
                Button {
                    let id = entry.id
                    Task { await model.setDesktop(id) { model.windowToast($0, $1) } }
                } label: {
                    HStack(spacing: KMetrics.Space.x8) {
                        if model.busy == .desktop {
                            ProgressView().controlSize(.small)
                                .frame(width: KMetrics.Button.iconSize, height: KMetrics.Button.iconSize)
                        } else {
                            Icon(.deviceDesktop, size: KMetrics.Button.iconSize)
                        }
                        Text("Set as desktop")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .large))
                .disabled(model.running != nil)
            }
        }
    }
}

/// Screen 89's inspector: what Wallpapers are.
struct WallpaperEmptyInspector: View {
    typealias M = KMetrics.Wallpaper

    var body: some View {
        VStack(alignment: .leading, spacing: M.emptyInspectorGap) {
            VStack(alignment: .leading, spacing: M.inspectorTitleGap) {
                Text("Wallpapers").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                Text("None yet").textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
            }
            feature(.palette, "Made only from the palette",
                    "Every colour comes from its tones, so a wallpaper follows the palette when it changes.")
            feature(.download, "Sharp up to 8K", "Rendered at the exact size of each display, never scaled up.")
            feature(.deviceDesktop, "Set as desktop in one step",
                    "On every display at once, or only the one this window is on.")
            WallpaperDivider()
            VStack(spacing: M.rowsGap) {
                WallpaperValueRow(label: "Forms", value: "\(WallpaperForm.allCases.count)")
                WallpaperValueRow(label: "Largest size", value: "\(WallpaperSize.sideRange.upperBound) px")
                WallpaperValueRow(label: "Formats", value: "PNG · HEIC · JPEG")
            }
        }
    }

    private func feature(_ icon: TablerIcon, _ title: String, _ text: String) -> some View {
        let box = RoundedRectangle(cornerRadius: M.featureRadius, style: .continuous)
        return HStack(alignment: .top, spacing: M.featureGap) {
            Icon(icon, size: M.featureIcon)
                .foregroundStyle(KColor.textSecondary)
                .frame(width: M.featureBox, height: M.featureBox)
                .background(KColor.wallpaperFeatureFill, in: box)
                .overlay { box.strokeBorder(KColor.wallpaperFeatureStroke, lineWidth: KMetrics.Stroke.hairline) }
            VStack(alignment: .leading, spacing: M.featureTextGap) {
                Text(title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                Text(text).textStyle(KType.captionLoose).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Form … Mesh": label 13 secondary, value mono 11 secondary (screens 85, 89).
struct WallpaperValueRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).textStyle(KType.callout)
            Spacer(minLength: KMetrics.Space.x8)
            Text(value).textStyle(KType.monoKey).lineLimit(1)
        }
        .foregroundStyle(KColor.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

struct WallpaperDivider: View {
    var body: some View {
        Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline).accessibilityHidden(true)
    }
}

/// Audit 2, I60: the home cards' frames in the window's global space, kept outside observation so a scroll does not
/// redraw the page.
final class CardFrames {
    var frames: [UUID: CGRect] = [:]

    static func card(at point: CGPoint, in frames: [UUID: CGRect]) -> UUID? {
        frames.first { $0.value.contains(point) }?.key
    }
}

/// Audit 2, I60: calls `onRightMouseDown` with the point of each right mouse-down in its window (SwiftUI's global
/// space), and lets the event go on to whatever it was on, so the context menu opens as before.
struct RightMouseDownReader: NSViewRepresentable {
    let onRightMouseDown: @MainActor (CGPoint) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.handler = onRightMouseDown
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) { view.handler = onRightMouseDown }

    /// The point of a window event in SwiftUI's global space (top-left origin of the window's content).
    static func globalPoint(_ locationInWindow: CGPoint, in content: NSView) -> CGPoint {
        let p = content.convert(locationInWindow, from: nil)
        return CGPoint(x: p.x, y: content.isFlipped ? p.y : content.bounds.height - p.y)
    }

    final class ReaderView: NSView {
        var handler: (@MainActor (CGPoint) -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
                guard let self, let window = self.window, event.window === window, let content = window.contentView
                else { return event }
                let point = RightMouseDownReader.globalPoint(event.locationInWindow, in: content)
                MainActor.assumeIsolated { self.handler?(point) }
                return event
            }
        }

        override func removeFromSuperview() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            super.removeFromSuperview()
        }
    }
}

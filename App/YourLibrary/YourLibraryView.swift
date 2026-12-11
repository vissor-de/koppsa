import AppKit
import KoppsaEngine
import KoppsaStore
import SwiftUI

/// The palette menu (screen 59), exactly the items drawn: Open, Rename, Duplicate, Move to project, Export again,
/// then Delete under a divider.
enum YourLibraryMenu {
    enum Action: Hashable, Sendable { case open, rename, duplicate, move, exportAgain, makeWallpaper, delete }

    struct Item: Hashable, Sendable {
        let action: Action
        let title: String
        let dividerAbove: Bool
    }

    static let items: [Item] = [
        Item(action: .open, title: "Open", dividerAbove: false),
        Item(action: .rename, title: "Rename", dividerAbove: false),
        Item(action: .duplicate, title: "Duplicate", dividerAbove: false),
        Item(action: .move, title: "Move to project", dividerAbove: false),
        Item(action: .exportAgain, title: "Export again", dividerAbove: false),
        // K5a (doc 10 2): a Mesh from this palette, in the wallpaper editor.
        Item(action: .makeWallpaper, title: "Make a wallpaper", dividerAbove: false),
        Item(action: .delete, title: "Delete", dividerAbove: true),
    ]

    /// The submenu: every project (a check on the one holding the palette), Unsorted, then New project.
    /// Audit 4, A46: no ellipsis; it opens no dialog (the new project is named in place).
    static let newProject = "New project"
    static let unsorted = "Unsorted"
}

/// Your library (screens 23, 36, 59, 61): the header with search, sort and New project, then one section per
/// project and Unsorted, each a four-column grid of cards. The dialog (60) and the hint pill sit over the window
/// (ShellRoot).
struct YourLibraryView: View {
    typealias M = KMetrics.YourLibrary
    let session: PaletteSession
    let model: YourLibraryModel
    var libraryCount: Int?

    @State private var draft = ""
    /// Audit 2, I88: the card or project header a drag is over, ringed (as Apply's role cards, I16).
    @State private var dropTarget: UUID?
    @FocusState private var gridFocused: Bool
    @FocusState private var searchFocused: Bool

    var body: some View {
        Group {
            if model.isEmpty {
                YourLibraryEmptyView(session: session, libraryCount: libraryCount)
            } else {
                VStack(alignment: .leading, spacing: M.mainGap) {
                    header
                    ForEach(model.sections) { section($0).transition(KMotion.transition) }
                    if let line = model.quietLine {
                        Text(line).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    }
                }
                // Audit 2, I55: cards deleted, moved or restored come and go with KMotion, the rest moving into
                // place. Results changing while a search is typed stay instant.
                .kAppearMotion(value: Self.layoutKey(model))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($gridFocused)
        .onKeyPress(phases: .down) { key($0) }
        // Audit 2, I59: the selected card, and a new project's name field, come into view.
        .followsSelection({ model.selection }, scrollID: { Self.scrollID($0) })
        .followsSelection({ model.renamingProject }, scrollID: { Self.projectScrollID($0) })
        .background {
            Button("Search your palettes") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        }
        .onAppear { draft = model.query; gridFocused = true }
        // Audit 6, S18: a delete dialog holds the keys while it is up; the grid takes them back when it goes.
        .onChange(of: model.deleteDialog == nil && model.trashConfirm == nil) { _, closed in if closed { gridFocused = true } }
        .onChange(of: draft) { _, text in
            guard text != model.query else { return }
            Task { await model.setQuery(text) }
        }
        .onChange(of: model.query) { _, q in if q != draft { draft = q } }
    }

    /// F8: one click selects at once; the second click of a double-click opens (one gesture reading the click count,
    /// as Iterate's tone cards do, so single clicks never wait out the double-click time).
    nonisolated static func opens(clickCount: Int) -> Bool { KClick.isDouble(clickCount) }

    /// F9: the arrow keys of the grids (Your library, Recently deleted); nil for any other key.
    nonisolated static func arrow(_ key: KeyEquivalent) -> YourLibraryModel.Arrow? {
        switch key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .up
        case .downArrow: .down
        default: nil
        }
    }

    // MARK: Keys (doc 07 7.3): Return opens, ⌘⌫ deletes, arrows move (F9).

    private func key(_ press: KeyPress) -> KeyPress.Result {
        if model.renaming != nil || model.renamingProject != nil || model.deleteDialog != nil || model.trashConfirm != nil {
            return .ignored
        }
        // Esc is the window's (EscapeRouter).
        guard !searchFocused else { return .ignored }
        if press.modifiers.isEmpty, let arrow = Self.arrow(press.key) {
            model.moveSelection(arrow, columns: model.gridColumns)
            return .handled
        }
        guard let id = model.selection else { return .ignored }
        let mods = KeyCombo.Mods(press.modifiers)
        // Return opens and ⌘⌫ deletes (the shortcut table); ⌘D is File > Duplicate on the menu bar.
        if press.key == .return, mods == Shortcuts.keys(.openPalette)?.mods {
            model.open(id, in: session)
            return .handled
        }
        if press.key == .delete || press.key == .deleteForward, mods == Shortcuts.keys(.deleteFromLibrary)?.mods {
            Task { await model.askDelete(id) }
            return .handled
        }
        return .ignored
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: M.toolsGap) {
            HStack(alignment: .firstTextBaseline, spacing: M.titleGap) {
                Text("Your library").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(model.similarTitle ?? model.subtitle).textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            Spacer(minLength: M.toolsGap)
            KSearchField("Search your palettes", text: $draft)
                .focused($searchFocused)
                .onSubmit { searchFocused = false; gridFocused = true }
                // Audit 2, I61: as Library's: Esc clears the text (the field's own layer), then leaves the field
                // for the grid.
                .escapeLayer(.field, active: searchFocused) { searchFocused = false; gridFocused = true; return true }
            KSegmented("Sort", selection: Binding(get: { model.sort == .lightness ? .recent : model.sort },
                                                  set: { s in Task { await model.setSort(s) } }),
                       options: YourLibrarySort.drawn.map { ($0, $0.title) })
            Button {
                Task { await model.createProject() }
            } label: {
                Icon(.plus, size: M.newProjectIcon)
                Text("New project")
            }
            // Audit 3, D21 (screen 23): 36 high, level with the search field; Restore and Empty follow.
            .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
        }
    }

    // MARK: Sections

    nonisolated static func scrollID(_ id: UUID) -> String { "your-library-card-" + id.uuidString }
    nonisolated static func projectScrollID(_ id: UUID) -> String { "your-library-project-" + id.uuidString }

    /// What the sections hold, in order; empty while a search is typed (results there change instantly).
    static func layoutKey(_ model: YourLibraryModel) -> [[UUID]] {
        model.isSearching ? [] : model.sections.map { $0.cards.map(\.id) }
    }

    private func section(_ s: YourLibrarySection) -> some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            sectionHeader(s)
                .id(s.projectID.map(Self.projectScrollID) ?? "your-library-unsorted")
            if !s.cards.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: M.gridGap), count: model.gridColumns),
                          alignment: .leading, spacing: M.gridGap) {
                    ForEach(s.cards) { card($0).id(Self.scrollID($0.id)).transition(KMotion.transition) }
                }
                // Audit 4, A17: more columns at the drawn card width on a large display.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    let c = ShellLayout.gridColumns(width: width, drawn: M.columns, gap: M.gridGap, inspector: true)
                    if c != model.gridColumns { model.gridColumns = c }
                }
            }
        }
    }

    /// A project's header: double-click its name or Rename in its menu to rename (F20), Delete project in its menu
    /// (F21), and drag it onto another project's header to reorder (F20). Unsorted has none of these.
    @ViewBuilder private func sectionHeader(_ s: YourLibrarySection) -> some View {
        let row = HStack(alignment: .center, spacing: M.sectionHeaderGap) {
            Icon(.folder, size: M.sectionIcon).foregroundStyle(KColor.textSecondary)
            if let id = s.projectID, model.renamingProject == id {
                YourLibraryRenameField(text: Binding(get: { model.projectDraft }, set: { model.projectDraft = $0 }),
                                       style: KType.cardTitle,
                                       commit: { Task { await model.commitProjectRename() } },
                                       cancel: { model.cancelProjectRename() },
                                       end: { Task { await model.endProjectRename() } })
            } else {
                Text(s.title).textStyle(KType.cardTitle).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .onClick { n in if KClick.isDouble(n), let id = s.projectID { model.beginProjectRename(id) } }
            }
            Text(s.countText).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
        }
        if let id = s.projectID {
            row
                .contentShape(Rectangle())
                .contextMenu {
                    let size = KMetrics.Iterate.menuIcon
                    Button { model.beginProjectRename(id) } label: {
                        Label { Text("Rename") } icon: { Icon(.pencil, size: size) }
                    }
                    // Audit 4, A27: the order without a drag.
                    Button(KReorder.earlier) { Task { await model.stepProject(id, by: -1) } }
                        .disabled(!model.canStepProject(id, by: -1))
                    Button(KReorder.later) { Task { await model.stepProject(id, by: 1) } }
                        .disabled(!model.canStepProject(id, by: 1))
                    Divider()
                    Button(role: .destructive) { Task { await model.deleteProject(id) } } label: {
                        Label { Text("Delete project") } icon: { Icon(.trash, size: size) }
                    }
                }
                .accessibilityAction(named: KReorder.earlier) { Task { await model.stepProject(id, by: -1) } }
                .accessibilityAction(named: KReorder.later) { Task { await model.stepProject(id, by: 1) } }
                .draggable(YourLibraryProjectDrag.text(id))
                .dropDestination(for: String.self) { items, _ in
                    guard let dragged = items.first.flatMap(YourLibraryProjectDrag.id),
                          let target = model.collections.firstIndex(where: { $0.id == id }) else { return false }
                    Task { await model.moveProject(dragged, to: target) }
                    return true
                } isTargeted: { over in
                    dropTarget = YourLibraryDropTarget.after(dropTarget, id: id, isTargeted: over)
                }
                .overlay {
                    if dropTarget == id {
                        FocusBorder(shape: RoundedRectangle(cornerRadius: M.sectionDropRadius, style: .continuous),
                                    keyboardOnly: false)
                            .padding(-M.sectionDropOutset)
                            .allowsHitTesting(false)
                    }
                }
        } else {
            row
        }
    }

    private func card(_ c: YourLibraryCard) -> some View {
        KSelected(is: { model.selected.isSelected(c.id) }) { selected in
            YourLibraryCardView(card: c, selected: selected,
                                renaming: model.renaming == c.id ? Binding(get: { model.renameDraft },
                                                                            set: { model.renameDraft = $0 }) : nil,
                                commitRename: { Task { await model.commitRename() } },
                                cancelRename: { model.cancelRename() },
                                endRename: { Task { await model.endRename() } })
        }
        .kCardHover()
        .onClick { n in
            model.selection = c.id
            gridFocused = true
            if Self.opens(clickCount: n) { model.open(c.id, in: session) }
        }
        .contextMenu { menu(c) }
        .accessibilityAction(named: KReorder.earlier) { Task { await model.stepPalette(c.id, by: -1) } }
        .accessibilityAction(named: KReorder.later) { Task { await model.stepPalette(c.id, by: 1) } }
        // F22: a card dropped on another card of its project takes that place (one undoable change).
        .draggable(YourLibraryPaletteDrag.text(c.id))
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first.flatMap(YourLibraryPaletteDrag.id), dragged != c.id,
                  model.projectID(of: c.id) != nil, model.projectID(of: dragged) == model.projectID(of: c.id)
            else { return false }
            Task { await model.dropPalette(dragged, onto: c.id) }
            return true
        } isTargeted: { over in
            dropTarget = YourLibraryDropTarget.after(dropTarget, id: c.id, isTargeted: over)
        }
        .overlay {
            if dropTarget == c.id {
                FocusBorder(shape: RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous), keyboardOnly: false)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.open(c.id, in: session) }
    }

    // MARK: Palette menu (screen 59)

    @ViewBuilder private func menu(_ c: YourLibraryCard) -> some View {
        ForEach(YourLibraryMenu.items, id: \.self) { item in
            if item.dividerAbove { Divider() }
            menuItem(item, c)
            // Audit 4, A27: in a project, the order without a drag, after Move to project.
            if item.action == .move, model.projectID(of: c.id) != nil {
                Button(KReorder.earlier) { Task { await model.stepPalette(c.id, by: -1) } }
                    .disabled(!model.canStepPalette(c.id, by: -1))
                Button(KReorder.later) { Task { await model.stepPalette(c.id, by: 1) } }
                    .disabled(!model.canStepPalette(c.id, by: 1))
            }
        }
    }

    @ViewBuilder private func menuItem(_ item: YourLibraryMenu.Item, _ c: YourLibraryCard) -> some View {
        let size = KMetrics.Iterate.menuIcon
        switch item.action {
        case .open:
            Button { model.open(c.id, in: session) } label: {
                Label { Text(item.title) } icon: { Icon(.arrowRight, size: size) }
            }
            .keyboardShortcut(CommandID.openPalette)
        case .rename:
            Button { model.beginRename(c.id) } label: { Label { Text(item.title) } icon: { Icon(.pencil, size: size) } }
        case .duplicate:
            Button { Task { await model.duplicate(c.id) } } label: {
                Label { Text(item.title) } icon: { Icon(.copy, size: size) }
            }
            .keyboardShortcut(CommandID.duplicate)
        case .move:
            Menu {
                let current = model.projectID(of: c.id)
                ForEach(model.collections) { p in
                    Toggle(p.name, isOn: Binding(get: { current == p.id },
                                                 set: { _ in Task { await model.move(c.id, to: p.id) } }))
                }
                Toggle(YourLibraryMenu.unsorted, isOn: Binding(get: { current == nil },
                                                               set: { _ in Task { await model.move(c.id, to: nil) } }))
                Divider()
                Button {
                    Task {
                        if let p = await model.createProject() { await model.move(c.id, to: p) }
                    }
                } label: { Label { Text(YourLibraryMenu.newProject) } icon: { Icon(.plus, size: size) } }
            } label: { Label { Text(item.title) } icon: { Icon(.folder, size: size) } }
        case .exportAgain:
            Button { Task { await model.exportAgain(c.id, in: session) } } label: {
                Label { Text(item.title) } icon: { Icon(.download, size: size) }
            }
            .keyboardShortcut(CommandID.exportAgain)
            .disabled(!model.canExportAgain(c.id))
        case .makeWallpaper:
            Button { session.makeWallpaper(from: .yours(c.id)) } label: {
                Label { Text(item.title) } icon: { Icon(.wallpaper, size: size) }
            }
            .disabled(session.wallpapersModel == nil)
        case .delete:
            Button(role: .destructive) { Task { await model.askDelete(c.id) } } label: {
                Label { Text(item.title) } icon: { Icon(.trash, size: size) }
            }
            .keyboardShortcut(CommandID.deleteFromLibrary)
        }
    }
}

/// One card (screen 23): strip, name, age, and the Exported badge; screen 61's rename field over the name.
struct YourLibraryCardView: View {
    typealias M = KMetrics.YourLibrary
    let card: YourLibraryCard
    let selected: Bool
    var renaming: Binding<String>?
    var commitRename: () -> Void = {}
    var cancelRename: () -> Void = {}
    var endRename: () -> Void = {}
    var badge: String? = nil
    /// K5: a deleted wallpaper shows its live thumbnail in the strip's place.
    var wallpaper: WallpaperTrashThumbnail? = nil
    /// Told the size a deleted wallpaper's thumbnail is drawn at (audit 2, I30).
    var rememberThumbnail: ((CGSize) -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: M.cardGap) {
            if let wallpaper {
                WallpaperThumbnail(recipe: wallpaper.recipe, palette: wallpaper.palette,
                                   radius: KMetrics.innerRadius(outer: M.cardRadius, inset: M.cardPadding),
                                   remember: rememberThumbnail)
                    .frame(height: M.stripHeight)
            } else {
                PaletteStrip(hex: card.hex, radius: KMetrics.innerRadius(outer: M.cardRadius, inset: M.cardPadding))
                    .frame(height: M.stripHeight)
            }
            HStack(alignment: .center, spacing: M.labelGap) {
                VStack(alignment: .leading, spacing: M.labelLineGap) {
                    if let renaming {
                        YourLibraryRenameField(text: renaming, style: KType.buttonPrimary, commit: commitRename,
                                               cancel: cancelRename, end: endRename, hugs: true)
                    } else {
                        Text(card.name).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                            .lineLimit(1).truncationMode(.tail)
                            .help(card.name)
                    }
                    Text(card.subline).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let text = badge ?? (card.exported ? "Exported" : nil) {
                    Text(text).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                        .padding(.horizontal, M.badgePaddingX)
                        .padding(.vertical, M.badgePaddingY)
                        .background(KColor.well, in: Capsule())
                        .overlay(Capsule().strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline))
                }
            }
            .padding(.horizontal, M.labelPaddingX)
            .padding(.bottom, M.labelPaddingBottom)
        }
        .padding(M.cardPadding)
        .kCard(radius: M.cardRadius)
        .overlay { if selected { shape.strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline) } }
        .contentShape(shape)
        .accessibilityElement(children: renaming == nil ? .ignore : .contain)
        .accessibilityLabel("\(card.name), \(badge.map { "\($0), " } ?? "")\(card.subline)\(card.exported ? ", exported" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Screen 61's inline field: the well, a 1.5 ring in glow.to, the name selected. Return saves, Escape cancels.
struct YourLibraryRenameField: View {
    typealias M = KMetrics.YourLibrary
    @Binding var text: String
    let style: TextStyle
    let commit: () -> Void
    let cancel: () -> Void
    /// F17: focus moved away (a click elsewhere): the field closes.
    var end: () -> Void = {}
    /// Audit 3, D22 (screen 61): the field hugs the name and the caret instead of filling the column.
    var hugs = false
    @FocusState private var focused: Bool

    /// The text's width in `style` (the placeholder's when empty) plus the caret.
    static func hugWidth(_ text: String, style: TextStyle) -> CGFloat {
        let font = NSFont(name: style.postScriptName, size: style.size) ?? .systemFont(ofSize: style.size)
        let width = ((text.isEmpty ? "Name" : text) as NSString).size(withAttributes: [.font: font]).width
        return ceil(width) + M.renameCaret
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.renameRadius, style: .continuous)
        TextField("Name", text: $text)
            // Audit 1, S28: palette, project and wallpaper names stop at 40 characters as they are typed.
            .onChange(of: text) { _, now in
                if now.count > NameClip.limit { text = String(now.prefix(NameClip.limit)) }
            }
            .textFieldStyle(.plain)
            .textStyle(style)
            .foregroundStyle(KColor.textPrimary)
            .focused($focused)
            .onSubmit(commit)
            // Audit 2, I61: Esc cancels the rename before the page's own Esc (What's missing, a preview), through
            // the window's layers as CompareView's branch name does.
            .escapeLayer(.field, active: focused) { cancel(); return true }
            .frame(maxWidth: hugs ? Self.hugWidth(text, style: style) : nil, alignment: .leading)
            .padding(.horizontal, M.renamePaddingX)
            .frame(height: M.renameHeight)
            .background(KColor.well, in: shape)
            .overlay(shape.strokeBorder(KColor.glowTo, lineWidth: M.renameRing))
            .padding(.vertical, -M.renameOutsetY)
            .padding(.leading, -M.renameOutsetX)
            .onAppear { focused = true }
            .onChange(of: focused) { was, now in
                if was && !now { end() }
                // F18: the name selected as the field opens, so typing replaces it.
                if now && !was { DispatchQueue.main.async { FieldSelection.selectAll(in: NSApp?.keyWindow) } }
            }
            .accessibilityLabel("Name")
    }
}

/// F18: the whole text of the field being edited in a window selected (AppKit's field editor).
@MainActor enum FieldSelection {
    static func selectAll(in window: NSWindow?) {
        (window?.firstResponder as? NSText)?.selectAll(nil)
    }
}

/// Screen 61's pill: "↵ save  esc cancel", or the store's sentence when the name is refused.
struct YourLibraryHintPill: View {
    typealias M = KMetrics.YourLibrary
    let error: String?

    var body: some View {
        HStack(spacing: M.hintGap) {
            if let error {
                Text(error).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            } else {
                Keycap(modifiers: [], key: "↵")
                Text("save").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                Keycap(modifiers: [], key: "esc")
                Text("cancel").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
        }
        .padding(.horizontal, M.hintPaddingX)
        .padding(.vertical, M.hintPaddingY)
        .background(KColor.bgCard, in: Capsule())
        .overlay(Capsule().strokeBorder(KColor.hintPillStroke, lineWidth: KMetrics.Stroke.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Screen 60: the strip, "Delete Fuji dawn?", what goes with it, the 30-day sentence, Cancel (esc) and the
/// destructive Delete palette. Delete permanently uses the same dialog.
struct YourLibraryDeleteDialogView: View {
    typealias M = KMetrics.YourLibrary
    let model: YourLibraryModel
    let dialog: YourLibraryDeleteDialog

    /// F35: ↵ never confirms a delete that cannot be undone; only a click does.
    nonisolated static func returnConfirms(permanent: Bool) -> Bool { !permanent }

    /// Audit 6, S18: the controls Tab and Shift-Tab move through, in order.
    enum Control: Hashable, CaseIterable { case cancel, delete }
    @FocusState private var focus: Control?

    var body: some View {
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture { model.cancelDelete() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.dialogGap) {
                HStack(spacing: M.dialogStripGap) {
                    PaletteStrip(hex: dialog.hex, radius: M.dialogStripRadius)
                        .frame(width: M.dialogStripWidth, height: M.dialogStripHeight)
                    VStack(alignment: .leading, spacing: M.dialogTitleGap) {
                        Text(dialog.title).textStyle(KType.dialogTitle).foregroundStyle(KColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text(dialog.detail).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    }
                }
                Text(dialog.body).textStyle(KType.calloutLoose).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: M.dialogButtonGap) {
                    Spacer(minLength: 0)
                    Button { model.cancelDelete() } label: {
                        Text("Cancel")
                        ButtonShortcut(text: "esc")
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                    .keyboardShortcut(.cancelAction)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focus, equals: .cancel)
                    Button { Task { await model.confirmDelete() } } label: {
                        Icon(.trash, size: M.dialogIcon)
                        Text(dialog.confirmTitle)
                    }
                    .buttonStyle(KButtonStyle(kind: .destructive, size: .regular))
                    .focusable()
                    .focused($focus, equals: .delete)
                    // F35: ↵ confirms only what Recently deleted can still bring back.
                    .keyboardShortcut(Self.returnConfirms(permanent: dialog.permanent) ? .defaultAction : nil)
                }
                .focusEffectDisabled()
            }
            .padding(M.dialogPadding)
            .frame(width: M.dialogWidth)
            .kPanel(radius: M.dialogRadius, wash: .none)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(dialog.permanent ? "Delete permanently" : "Delete palette")
            .accessibilityAddTraits(.isModal)
        }
        .kDialogFocus(cycling: Control.allCases, focus: $focus)
        .onExitCommand { model.cancelDelete() }
    }
}

/// Screen 36: five empty slots, "Nothing saved yet", and three ways to start.
struct YourLibraryEmptyView: View {
    typealias M = KMetrics.YourLibrary
    let session: PaletteSession
    var libraryCount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: M.mainGap) {
            HStack(alignment: .firstTextBaseline, spacing: M.titleGap) {
                Text("Your library").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("0 palettes").textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            VStack(spacing: M.emptyGap) {
                HStack(spacing: M.emptySlotGap) {
                    ForEach(1...M.emptySlotCount, id: \.self) { n in
                        RoundedRectangle(cornerRadius: M.emptySlotRadius, style: .continuous)
                            .strokeBorder(KColor.libraryEmptyDash,
                                          style: StrokeStyle(lineWidth: M.emptySlotDash, dash: [M.emptySlotDashLength, M.emptySlotDashLength]))
                            .frame(width: M.emptySlotWidth, height: M.emptySlotHeight)
                            .overlay(alignment: .bottom) {
                                Text(String(format: "%02d", n)).textStyle(KType.monoKey)
                                    .foregroundStyle(KColor.libraryEmptyNumber)
                                    .padding(.bottom, M.emptySlotNumberBottom)
                            }
                    }
                }
                .accessibilityHidden(true)
                VStack(spacing: M.emptyTextGap) {
                    Text(YourLibraryModel.emptyTitle).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                    Text(YourLibraryModel.emptyText).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: M.emptyTextWidth)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: M.emptyWayGap) {
                    way(.message, "Start from a topic", "Describe the work in a few words", "T", .topic)
                    way(.photo, "Drop an image", "A photo, a render, a screenshot", "I", .image)
                    way(.books, "Browse the library",
                        libraryCount.map { "\($0) palettes by mood and place" } ?? "Palettes by mood and place", "L", .library)
                }
                // Audit 4, A10: never wider than the column it sits in.
                .frame(maxWidth: M.emptyWaysWidth)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func way(_ icon: TablerIcon, _ title: String, _ line: String, _ key: String,
                     _ destination: Destination) -> some View {
        Button { session.destination = destination } label: {
            HStack(spacing: M.emptyWayInnerGap) {
                Icon(icon, size: M.emptyWayIcon)
                    .foregroundStyle(KColor.textPrimary)
                    .frame(width: M.emptyWayDisc, height: M.emptyWayDisc)
                    .background(KColor.panelTop, in: Circle())
                    .overlay(KGlowBorder(shape: Circle()))
                VStack(alignment: .leading, spacing: M.emptyWayLineGap) {
                    Text(title).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                    Text(line).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Keycap(modifiers: [.option, .command], key: key)
            }
            .padding(M.emptyWayPadding)
            .frame(maxWidth: .infinity)
            .kCard(radius: M.emptyWayRadius)
            .contentShape(RoundedRectangle(cornerRadius: M.emptyWayRadius, style: .continuous))
        }
        .buttonStyle(KCardPressStyle(shape: RoundedRectangle(cornerRadius: M.emptyWayRadius, style: .continuous)))
        .modifier(KFocusRing(shape: RoundedRectangle(cornerRadius: M.emptyWayRadius, style: .continuous)))
    }
}

/// Recently deleted (no screen draws it; built in screen 23's card style): the palettes waiting in the trash with
/// the days left. F38: a click selects a card; ↵ or Restore in the header brings it back (F33), ⌘⌫ asks to delete it
/// now, and the arrows move. F37: with nothing in it, a line says what it is for.
struct RecentlyDeletedView: View {
    typealias M = KMetrics.YourLibrary
    let model: YourLibraryModel
    @FocusState private var gridFocused: Bool

    static let emptyTitle = "Nothing in Recently deleted"
    static let emptyText = "Palettes you delete wait here for 30 days, so you can bring them back."
    /// F33: the switched-off Restore says why.
    static let restoreReason = "Select a palette to restore it."

    var body: some View {
        VStack(alignment: .leading, spacing: M.mainGap) {
            HStack(alignment: .firstTextBaseline, spacing: M.titleGap) {
                Text("Recently deleted").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(model.trashCount).textStyle(KType.body)
                    .foregroundStyle(KColor.textSecondary)
                Spacer(minLength: M.toolsGap)
                // F33: Restore on the selected palette, beside Empty.
                Button { restoreSelected() } label: {
                    Icon(.arrowBackUp, size: M.newProjectIcon)
                    Text("Restore")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
                .disabled(model.trashSelection == nil)
                .help(model.trashSelection == nil ? Self.restoreReason : "")
                // F36: everything in Recently deleted, after the confirm.
                Button { model.askEmptyTrash() } label: {
                    Icon(.trash, size: M.newProjectIcon)
                    Text("Empty")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
                .disabled(!model.canEmptyTrash)
            }
            // Audit 2, I29: the empty state only once the trash was read.
            if model.loaded && model.trash.isEmpty {
                VStack(spacing: M.emptyTextGap) {
                    Text(Self.emptyTitle).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                    Text(Self.emptyText).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: M.emptyTextWidth)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, M.mainGap)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: M.gridGap), count: model.trashColumns),
                      alignment: .leading, spacing: M.gridGap) {
                ForEach(model.trash) { t in
                    KSelected(is: { model.trashSelected.isSelected(t.id) }) { selected in
                        YourLibraryCardView(card: YourLibraryCard(id: t.id, name: t.name, hex: t.hex, subline: t.subline,
                                                                  exported: false),
                                            selected: selected, badge: t.wallpaper == nil ? nil : "Wallpaper",
                                            wallpaper: t.wallpaper,
                                            rememberThumbnail: { model.trashThumbnailPoints = $0 })
                    }
                    .id(YourLibraryView.scrollID(t.id))
                    .transition(KMotion.transition)
                    .kCardHover()
                    .onClick { n in
                        model.trashSelection = t.id
                        gridFocused = true
                        if YourLibraryView.opens(clickCount: n) {
                            Task { await model.restore(t.id) }
                        }
                    }
                    .contextMenu {
                        Button { Task { await model.restore(t.id) } } label: {
                            Label { Text("Restore") } icon: { Icon(.arrowBackUp, size: KMetrics.Iterate.menuIcon) }
                        }
                        Divider()
                        Button(role: .destructive) { model.askDeleteNow(t.id) } label: {
                            Label { Text("Delete now") } icon: { Icon(.trash, size: KMetrics.Iterate.menuIcon) }
                        }
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: "Restore") { Task { await model.restore(t.id) } }
                }
            }
            // Audit 4, A17: Recently deleted, at its own drawn card width (no inspector).
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                let c = ShellLayout.gridColumns(width: width, drawn: M.columns, gap: M.gridGap, inspector: false)
                if c != model.trashColumns { model.trashColumns = c }
            }
            // Audit 2, I55: restored and deleted palettes leave with KMotion.
            .kAppearMotion(value: model.trash.map(\.id))
            if let line = model.quietLine {
                Text(line).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($gridFocused)
        .onKeyPress(phases: .down) { Self.key($0, model) }
        // Audit 2, I59: the selected card comes into view (arrows, after Restore).
        .followsSelection({ model.trashSelection }, scrollID: { YourLibraryView.scrollID($0) })
        .onAppear { gridFocused = true }
        // Audit 6, S18: a delete dialog holds the keys while it is up; the grid takes them back when it goes.
        .onChange(of: model.deleteDialog == nil && model.trashConfirm == nil) { _, closed in if closed { gridFocused = true } }
    }

    private func restoreSelected() {
        guard let id = model.trashSelection else { return }
        Task { await model.restore(id) }
    }

    /// F38: ↵ restores the selected palette, ⌘⌫ asks to delete it now, the arrows move. Esc is the window's.
    static func key(_ press: KeyPress, _ model: YourLibraryModel) -> KeyPress.Result {
        guard model.trashConfirm == nil else { return .ignored }
        if press.modifiers.isEmpty, let arrow = YourLibraryView.arrow(press.key) {
            model.moveTrashSelection(arrow, columns: model.trashColumns)
            return .handled
        }
        guard let id = model.trashSelection else { return .ignored }
        let mods = KeyCombo.Mods(press.modifiers)
        if press.key == .return, mods == Shortcuts.keys(.openPalette)?.mods {
            Task { await model.restore(id) }
            return .handled
        }
        if press.key == .delete || press.key == .deleteForward, mods == Shortcuts.keys(.deleteFromLibrary)?.mods {
            model.askDeleteNow(id)
            return .handled
        }
        return .ignored
    }
}

/// F36, F35: the confirm before palettes leave Recently deleted for good, built like screen 60's dialog over the
/// window. Cancel takes esc; Delete takes no key at all, so ↵ never deletes for good.
struct YourLibraryTrashConfirmView: View {
    typealias M = KMetrics.YourLibrary
    let model: YourLibraryModel
    let confirm: YourLibraryTrashConfirm

    /// Audit 6, S18: the controls Tab and Shift-Tab move through, in order.
    enum Control: Hashable, CaseIterable { case cancel, delete }
    @FocusState private var focus: Control?

    var body: some View {
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture { model.cancelTrashConfirm() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.dialogGap) {
                Text(confirm.title).textStyle(KType.dialogTitle).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text(confirm.message).textStyle(KType.calloutLoose).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: M.dialogButtonGap) {
                    Spacer(minLength: 0)
                    Button { model.cancelTrashConfirm() } label: {
                        Text("Cancel")
                        ButtonShortcut(text: "esc")
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                    .keyboardShortcut(.cancelAction)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focus, equals: .cancel)
                    Button { Task { await model.confirmTrashDelete(confirm) } } label: {
                        Icon(.trash, size: M.dialogIcon)
                        Text(confirm.confirmTitle)
                    }
                    .buttonStyle(KButtonStyle(kind: .destructive, size: .regular))
                    .focusable()
                    .focused($focus, equals: .delete)
                }
                .focusEffectDisabled()
            }
            .padding(M.dialogPadding)
            .frame(width: M.dialogWidth)
            .kPanel(radius: M.dialogRadius, wash: .none)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Delete permanently")
            .accessibilityAddTraits(.isModal)
        }
        .kDialogFocus(cycling: Control.allCases, focus: $focus)
        .onExitCommand { model.cancelTrashConfirm() }
    }
}

/// F22: a palette's card dragged onto another card, as text the drop reads back.
enum YourLibraryPaletteDrag {
    static let prefix = "koppsa-palette:"
    static func text(_ id: UUID) -> String { prefix + id.uuidString }
    static func id(_ text: String) -> UUID? {
        text.hasPrefix(prefix) ? UUID(uuidString: String(text.dropFirst(prefix.count))) : nil
    }
}

/// F20: a project's header dragged onto another's, as text the drop reads back.
enum YourLibraryProjectDrag {
    static let prefix = "koppsa-project:"
    static func text(_ id: UUID) -> String { prefix + id.uuidString }
    static func id(_ text: String) -> UUID? {
        text.hasPrefix(prefix) ? UUID(uuidString: String(text.dropFirst(prefix.count))) : nil
    }
}

/// Audit 2, I88: which card or header a drag is over (Apply's RoleDropTarget, for ids).
enum YourLibraryDropTarget {
    static func after(_ current: UUID?, id: UUID, isTargeted: Bool) -> UUID? {
        isTargeted ? id : (current == id ? nil : current)
    }
}

import AppKit
import KoppsaStore
import KoppsaWallpaper
import SwiftUI

/// The wallpaper menu (…) in the editor's inspector and on home cards (K5), styled as screen 59's palette menu:
/// Rename, Duplicate, Freeze colours (Follow palette when frozen), Change palette…, Reset form, then Delete under a
/// divider in the danger colour.
enum WallpaperMenu {
    enum Action: Hashable, Sendable { case rename, duplicate, freeze, follow, changePalette, resetForm, delete }

    /// The items for a wallpaper: frozen ones offer Follow palette in Freeze colours' place.
    static func items(frozen: Bool) -> [(Action, String)] {
        [(.rename, "Rename"), (.duplicate, "Duplicate"),
         frozen ? (.follow, "Follow palette") : (.freeze, "Freeze colours"),
         (.changePalette, "Change palette…"), (.resetForm, "Reset form"), (.delete, "Delete")]
    }

    /// Audit 2, I60: each item's icon, the same in the context menu and the Menu key's menu.
    static func icon(_ action: Action) -> TablerIcon {
        switch action {
        case .rename: .pencil
        case .duplicate: .copy
        case .freeze, .follow: .lock
        case .changePalette: .palette
        case .resetForm: .refresh
        case .delete: .trash
        }
    }

    /// The command whose key an item shows on a home card (⌘D, ⌘⌫); none for the rest.
    static func command(_ action: Action) -> CommandID? {
        switch action {
        case .duplicate: .duplicateWallpaper
        case .delete: .deleteWallpaper
        default: nil
        }
    }
}

/// The menu's items, for a `Menu` or a context menu.
struct WallpaperMenuItems: View {
    let frozen: Bool
    /// Follow palette needs the palette (it may be gone).
    let canFollow: Bool
    /// ⌘⌫ deletes a selected home card (doc 10 5.3); the editor's menu shows no key.
    var showsDeleteKey = false
    let perform: (WallpaperMenu.Action) -> Void

    var body: some View {
        let size = KMetrics.Iterate.menuIcon
        ForEach(WallpaperMenu.items(frozen: frozen), id: \.0) { action, title in
            let icon = WallpaperMenu.icon(action)
            switch action {
            case .delete:
                Divider()
                Button(role: .destructive) { perform(action) } label: {
                    Label { Text(title) } icon: { Icon(icon, size: size) }
                }
                .keyboardShortcut(showsDeleteKey ? WallpaperMenu.command(action) : nil)
            default:
                Button { perform(action) } label: { Label { Text(title) } icon: { Icon(icon, size: size) } }
                    .keyboardShortcut(WallpaperMenu.command(action))
                    .disabled(action == .follow && !canFollow)
            }
        }
    }
}

/// Screen 94: the inspector's … button opens the wallpaper menu as a popover under it, drawn as the palette menu
/// (248 wide, 6 padding, radius 16, the wallpaper menu's fill and stroke): rows 34 high with a 15 pt icon in
/// text.secondary, the title, and the key (⌘D on Duplicate) in mono; Delete under a divider in the danger text. A
/// click outside or Esc closes it. It opens in the popover panel (`WallpaperPopoverPanel`), above every card of the
/// inspector, outside its scroll view and past the window's edge when it must. Right-click menus on home cards stay
/// the system's context menu.
struct WallpaperMenuButton: View {
    typealias M = KMetrics.Wallpaper
    let frozen: Bool
    let canFollow: Bool
    let perform: (WallpaperMenu.Action) -> Void
    @State private var isOpen = false
    /// A6: directly under the button, 6 below, right edges aligned (screen 94's 62 put it over the preview).
    static let spec = WallpaperPopoverPlacement.menu

    var body: some View {
        Button {
            guard !WallpaperPopoverCenter.shared.isClosingClick() else { return }
            isOpen.toggle()
        } label: {
            Icon(.dots, size: M.menuButtonGlyph).foregroundStyle(KColor.textSecondary)
                .frame(width: M.menuButton, height: M.menuButton)
                .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                .kGradientStroke(Circle(), .card)
                .contentShape(Circle())
        }
        .buttonStyle(KStateButtonStyle(focus: .circle))
        .focusEffectDisabled()
        .fixedSize()
        .accessibilityLabel("Wallpaper menu")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .wallpaperPanel(isPresented: isOpen, spec: Self.spec, design: .wallpaperMenu, onClose: { isOpen = false }) {
            WallpaperMenuPopover(frozen: frozen, canFollow: canFollow) { action in
                isOpen = false
                perform(action)
            }
        }
    }
}

struct WallpaperMenuPopover: View {
    typealias M = KMetrics.Wallpaper
    let frozen: Bool
    let canFollow: Bool
    let perform: (WallpaperMenu.Action) -> Void

    static func icon(_ action: WallpaperMenu.Action) -> TablerIcon {
        switch action {
        case .rename: .pencil
        case .duplicate: .copy
        case .freeze, .follow: .lock
        case .changePalette: .palette
        case .resetForm: .refresh
        case .delete: .trash
        }
    }

    /// Audit 2, I76: ⌘D and ⌘⌫, as the context menu shows them.
    static func key(_ action: WallpaperMenu.Action) -> String? {
        switch action {
        case .duplicate: Shortcuts.keys(.duplicateWallpaper)?.display
        case .delete: Shortcuts.keys(.deleteWallpaper)?.display
        default: nil
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.menuRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(WallpaperMenu.items(frozen: frozen), id: \.0) { action, title in
                if action == .delete {
                    Rectangle().fill(KColor.swatchStroke).frame(height: KMetrics.Stroke.hairline)
                        .padding(M.wallpaperMenuDividerMargin)
                        .accessibilityHidden(true)
                }
                row(action, title)
            }
        }
        .padding(M.menuPadding)
        .frame(width: M.wallpaperMenuWidth)
        .background(KGradient.wallpaperMenuFill, in: shape)
        .kGradientStroke(shape, .wallpaperMenu)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Wallpaper menu")
    }

    private func row(_ action: WallpaperMenu.Action, _ title: String) -> some View {
        let danger = action == .delete
        let enabled = action != .follow || canFollow
        return Button { perform(action) } label: {
            HStack(spacing: M.menuRowGap) {
                Icon(Self.icon(action), size: M.wallpaperMenuIcon)
                    .foregroundStyle(danger ? KColor.dangerText : KColor.textSecondary)
                Text(title).textStyle(KType.callout).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let key = Self.key(action) {
                    Text(key).textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
                }
            }
            .foregroundStyle(danger ? KColor.dangerText : KColor.textPrimary)
            .padding(.horizontal, M.rowPaddingX)
            .frame(height: M.wallpaperMenuRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(KMenuRowStyle(radius: M.rowRadius))
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(KMetrics.Control.opacity(enabled: enabled))
    }
}

/// K5a (doc 10 5.5): the keyboard's way to a home card's … menu: the Menu key (PC keyboards) or ⇧F10 opens the same
/// items as the card's context menu, at the card.
@MainActor enum WallpaperCardMenu {
    /// The Menu key's character (NSMenuFunctionKey), and F10's.
    static let menuKey = "\u{F735}"
    static let f10 = "\u{F70D}"

    static func isMenuKey(characters: String, shift: Bool) -> Bool {
        characters == menuKey || (shift && characters == f10)
    }

    /// The card's menu as an AppKit menu: the same titles in the same order, Delete under a separator; each item
    /// runs the action.
    static func make(frozen: Bool, canFollow: Bool, perform: @escaping (WallpaperMenu.Action) -> Void) -> NSMenu {
        let menu = NSMenu(title: "Wallpaper")
        menu.autoenablesItems = false
        for (action, title) in WallpaperMenu.items(frozen: frozen) {
            if action == .delete { menu.addItem(.separator()) }
            let target = Target { perform(action) }
            let item = NSMenuItem(title: title, action: #selector(Target.fire), keyEquivalent: "")
            // Audit 2, I60: the context menu's icons and keys (⌘D, ⌘⌫), so the two menus read the same.
            let image = NSImage(named: WallpaperMenu.icon(action).assetName())
            image?.isTemplate = true
            image?.size = NSSize(width: KMetrics.Iterate.menuIcon, height: KMetrics.Iterate.menuIcon)
            item.image = image
            if let (key, mods) = Self.keyEquivalent(action) {
                item.keyEquivalent = key
                item.keyEquivalentModifierMask = mods
            }
            item.target = target
            item.representedObject = target
            item.isEnabled = !(action == .follow && !canFollow)
            menu.addItem(item)
        }
        return menu
    }

    /// ⌘D on Duplicate and ⌘⌫ on Delete, from the shortcut table.
    static func keyEquivalent(_ action: WallpaperMenu.Action) -> (String, NSEvent.ModifierFlags)? {
        switch action {
        case .duplicate: ("d", .command)
        case .delete: ("\u{8}", .command)
        default: nil
        }
    }

    final class Target: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire() { run() }
    }
}

/// A wallpaper's name that becomes screen 61's inline field (K5): a click (editor header, toolbar) or a double-click
/// (home) starts it, as does Rename in the menu. Return saves, Esc cancels, clicking away saves; the rules (trimmed,
/// at most 80 characters, empty keeps the old name) are the model's.
struct WallpaperNameField: View {
    let id: UUID
    let name: String
    let style: TextStyle
    let model: WallpapersModel
    var doubleClick = false
    /// Where this field sits, so Rename in a menu opens the right one.
    var place: WallpaperRenamePlace
    var fieldWidth: CGFloat? = nil
    /// A click on the name that does not start a rename (a home card: a single click selects the card).
    var otherClick: ((Int) -> Void)? = nil
    @State private var renaming = false
    @State private var draft = ""

    var body: some View {
        Group {
            if renaming {
                YourLibraryRenameField(text: $draft, style: style, commit: { finish(save: true) },
                                       cancel: { finish(save: false) }, end: { finish(save: true) })
                    .frame(width: fieldWidth)
            } else {
                Text(name).textStyle(style).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    .contentShape(Rectangle())
                    .onClick { n in
                        if !doubleClick || KClick.isDouble(n) { begin() } else { otherClick?(n) }
                    }
                    .help("Rename")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Rename")
                    .accessibilityAction(named: "Rename") { begin() }
            }
        }
        .onChange(of: model.renameRequest) { _, request in
            if request == WallpaperRenameRequest(id: id, place: place) {
                model.renameRequest = nil
                begin()
            }
        }
        .onAppear {
            if model.renameRequest == WallpaperRenameRequest(id: id, place: place) {
                model.renameRequest = nil
                begin()
            }
        }
    }

    private func begin() {
        draft = name
        renaming = true
        model.renamingField = true
    }

    private func finish(save: Bool) {
        guard renaming else { return }
        renaming = false
        model.renamingField = false
        // Audit 2, I76: the keys go back to the page the name is on (the home grid, the editor's elements).
        model.renameEnded += 1
        guard save else { return }
        let text = draft
        Task { await model.rename(id, to: text) }
    }
}

enum WallpaperRenamePlace: Hashable, Sendable { case header, toolbar, card, homeInspector }

/// Rename in a menu: which name's field opens.
struct WallpaperRenameRequest: Hashable, Sendable {
    let id: UUID
    let place: WallpaperRenamePlace
}

/// The inspector's note when the palette went (doc 10 5.3, 5.4): "Palette deleted, colours kept" or "Palette not
/// found, colours replaced", with Change palette.
/// Screen 95: one compact card (as the Output card: padding 12, radius 16): the warning icon 16, the note in 13 pt
/// semibold with the line under it ("<palette> is in Recently deleted."), and a small "Change" pill (28 high) that
/// opens the palette menu.
struct WallpaperPaletteNoteView: View {
    typealias M = KMetrics.Wallpaper
    let note: WallpaperPaletteNote
    var paletteName: String? = nil
    let changePalette: () -> Void

    /// The line under the note. Screen 95 draws the deleted case; a palette not found says so plainly.
    static func detail(_ note: WallpaperPaletteNote, paletteName: String?) -> String {
        switch note {
        case .deleted: paletteName.map { "\($0) is in Recently deleted." } ?? "Its colours stay as they were."
        case .notFound: "Its colours come from a starting palette."
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.selectionRadius, style: .continuous)
        HStack(spacing: M.noteCardGap) {
            Icon(.alertTriangle, size: M.noteCardIcon).foregroundStyle(KColor.textSecondary)
            VStack(alignment: .leading, spacing: M.noteCardLineGap) {
                Text(note.text).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                Text(Self.detail(note, paletteName: paletteName)).textStyle(KType.caption)
                    .foregroundStyle(KColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Change", action: changePalette)
                .buttonStyle(WallpaperPillButtonStyle(height: M.noteCardButtonHeight))
                .focusEffectDisabled()
                .fixedSize()
                .accessibilityLabel("Change palette")
        }
        .padding(M.selectionPadding)
        .background(KColor.wallpaperSelectionFill, in: shape)
        .overlay { shape.strokeBorder(KColor.wallpaperSelectionStroke, lineWidth: KMetrics.Stroke.hairline) }
        .accessibilityElement(children: .contain)
    }
}

extension WallpapersModel {
    /// Runs a wallpaper menu item for `id` in this window.
    func perform(_ action: WallpaperMenu.Action, on id: UUID, session: PaletteSession, place: WallpaperRenamePlace) {
        switch action {
        case .rename: renameRequest = WallpaperRenameRequest(id: id, place: place)
        case .duplicate:
            Task { if let copy = await duplicate(id) { session.destination = .wallpaper(copy) } }
        case .freeze: Task { await freezeColours(id) }
        case .follow: Task { await followPalette(id) }
        case .changePalette:
            // The palette menu lives in the editor's header: open the wallpaper there with it open.
            paletteMenuRequest = id
            if session.destination != .wallpaper(id) { session.destination = .wallpaper(id) }
        case .resetForm: Task { await resetForm(id) }
        case .delete:
            if session.destination == .wallpaper(id) { session.destination = .wallpapers }
            Task { await delete(id) }
        }
    }
}

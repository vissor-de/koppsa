import AppKit
import SwiftUI

/// One key with its modifiers, as doc 07 section 7 writes it.
struct KeyCombo: Hashable, Sendable {
    enum Key: Hashable, Sendable {
        /// A letter, digit or sign, stored lower case.
        case char(String)
        case space, escape, delete, returnKey
        /// "1 … 9": the digit keys.
        case digits
        /// "← →": the left and right arrows.
        case leftRight
        /// K5a: Tab, and "← → ↑ ↓": the four arrows.
        case tab, arrows
    }

    struct Mods: OptionSet, Hashable, Sendable {
        let rawValue: Int
        static let control = Mods(rawValue: 1)
        static let option = Mods(rawValue: 2)
        static let shift = Mods(rawValue: 4)
        static let command = Mods(rawValue: 8)

        init(rawValue: Int) { self.rawValue = rawValue }

        init(_ flags: NSEvent.ModifierFlags) {
            var m = Mods()
            if flags.contains(.control) { m.insert(.control) }
            if flags.contains(.option) { m.insert(.option) }
            if flags.contains(.shift) { m.insert(.shift) }
            if flags.contains(.command) { m.insert(.command) }
            self = m
        }

        init(_ modifiers: EventModifiers) {
            var m = Mods()
            if modifiers.contains(.control) { m.insert(.control) }
            if modifiers.contains(.option) { m.insert(.option) }
            if modifiers.contains(.shift) { m.insert(.shift) }
            if modifiers.contains(.command) { m.insert(.command) }
            self = m
        }

        var eventModifiers: EventModifiers {
            var e = EventModifiers()
            if contains(.control) { e.insert(.control) }
            if contains(.option) { e.insert(.option) }
            if contains(.shift) { e.insert(.shift) }
            if contains(.command) { e.insert(.command) }
            return e
        }
    }

    let key: Key
    let mods: Mods

    init(_ key: String, _ mods: Mods = []) {
        self.key = .char(key.lowercased())
        self.mods = mods
    }

    init(_ key: Key, _ mods: Mods = []) {
        self.key = key
        self.mods = mods
    }

    /// The key without its modifiers, as drawn: "T", "Space", "esc", "⌫", "↵", "1 … 9", "← →".
    var keyText: String {
        switch key {
        case .char(let c): c.uppercased()
        case .space: "Space"
        case .escape: "esc"
        case .delete: "⌫"
        case .returnKey: "↵"
        case .digits: "1 … 9"
        case .leftRight: "← →"
        // Screen 37 writes Tab as "tab", and the arrows with a modifier as "arrows".
        case .tab: "tab"
        case .arrows: mods.isEmpty ? "← → ↑ ↓" : "arrows"
        }
    }

    /// The whole shortcut in the order ⌃ ⌥ ⇧ ⌘: "⌥⌘T", "⇧Space".
    var display: String {
        var s = ""
        if mods.contains(.control) { s += "⌃" }
        if mods.contains(.option) { s += "⌥" }
        if mods.contains(.shift) { s += "⇧" }
        if mods.contains(.command) { s += "⌘" }
        return s + keyText
    }

    /// Modifiers drawn as text: only ⌃ (screen 37 writes it as a character).
    var glyphs: [String] { mods.contains(.control) ? ["⌃"] : [] }

    /// Modifiers drawn as Tabler glyphs, in order: ⌥, ⇧, ⌘.
    var icons: [TablerIcon] {
        var i = [TablerIcon]()
        if mods.contains(.option) { i.append(.option) }
        if mods.contains(.shift) { i.append(.arrowBigUp) }
        if mods.contains(.command) { i.append(.command) }
        return i
    }

    /// Whether a key press is this shortcut. Letters match either case (⇧ gives the capital).
    func matches(characters: String, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard Mods(modifiers.intersection([.shift, .option, .command, .control])) == mods else { return false }
        switch key {
        case .char(let c): return characters.lowercased() == c
        case .space: return characters == " " || characters == "\u{00A0}"
        case .escape: return characters == "\u{1B}"
        case .delete: return characters == "\u{7F}" || characters == "\u{08}"
        case .returnKey: return characters == "\r" || characters == "\n"
        case .digits: return digit(characters: characters, modifiers: modifiers) != nil
        case .leftRight: return characters == "\u{F702}" || characters == "\u{F703}"
        case .tab: return characters == "\t" || characters == "\u{19}"
        case .arrows: return ["\u{F700}", "\u{F701}", "\u{F702}", "\u{F703}"].contains(characters)
        }
    }

    /// For the digit keys: the number 1 to 9 pressed.
    func digit(characters: String, modifiers: NSEvent.ModifierFlags) -> Int? {
        guard key == .digits, Mods(modifiers.intersection([.shift, .option, .command, .control])) == mods,
              characters.count == 1, let n = Int(characters), (1...9).contains(n) else { return nil }
        return n
    }

    /// The menu's key equivalent, for keys a menu item can carry.
    var keyEquivalent: KeyEquivalent? {
        switch key {
        case .char(let c): c.first.map { KeyEquivalent($0) }
        case .space: .space
        case .escape: .escape
        case .delete: .delete
        case .returnKey: .return
        case .digits, .leftRight, .tab, .arrows: nil
        }
    }
}

/// Where a shortcut works (doc 07 7.1 to 7.3).
enum ShortcutContext: Hashable, Sendable {
    case anywhere, iterate, topic, apply, systemize, libraries, curator, wallpaper
}

/// Every command of the menus, the sheet and the command palette.
enum CommandID: String, CaseIterable, Hashable, Sendable {
    // Koppsa
    case about, checkForUpdates, downloadUpdate, settings, hide, hideOthers, quit
    // File
    case topic, image, seed, harmony, library, wallpapers, newWindow, newTab, openRecent, saveVersion, duplicate, exportAgain,
         export, close
    // Palette
    case shuffleUnlocked, shuffleOne, shuffleWithinMood, lockTone, splitTone, addTone, removeTone, whatsMissing,
         newBranch, compareBranches, pickFromScreen, findSimilar, newToken
    // View
    case iterate, apply, systemize, exportStage, lightPreview, toneByTone, showSidebar, showInspector, showHistory,
         fullScreen
    // Help
    case search, shortcuts, koppsaGuide, sendFeedback
    // Edit
    case undo, redo
    // Keys handled by the screens
    case selectTone, alternatives, copyHex, copyLCH, newSet, moreLike, explain, roleShuffle, pin, nextFailure,
         closeSheet, openPalette, deleteFromLibrary, markReady, nextForm, previousForm, toggleHandles, assignTone,
         openTonePicker, exportWallpaper
    // K5a (doc 10 2, 5.5): Wallpapers from the menus, the command palette and the editor's keys.
    // Palette > Make a wallpaper (doc 10 2): the shared action on the open palette, no shortcut.
    case makeWallpaper
    case newWallpaperFromPalette, setAsDesktop, renameWallpaper, duplicateWallpaper, deleteWallpaper,
         shuffleWallpaper, shuffleWallpaperTones, removeElements, freezeColours, followPalette, changePalette,
         newWallpaper, exportWallpaperAgain, nextElement, previousElement, nudge, nudgeLarge
    // K6 (doc 10 5.6): Describe it.
    case describeWallpaper
}

/// What carries a shortcut, so each is bound once.
enum ShortcutBinding: Hashable, Sendable {
    /// A menu bar item (KoppsaMenus).
    case menu
    /// Edit's Undo and Redo, which the design does not draw.
    case editMenu
    /// The toolbar's search pill (⌘K).
    case toolbar
    /// A hidden window button (⌥⌘L: no drawn menu has Library).
    case window
    /// The screen's own key handler.
    case view
    /// K5a: the key reaches it through that command's binding (its menu item), which runs this one in this
    /// context: ⌘N on Wallpapers home is New window's key, ⇧⌘E in the editor Export again's.
    case through(CommandID)
}

struct Shortcut: Hashable, Sendable {
    let command: CommandID
    let keys: KeyCombo
    let context: ShortcutContext
    let binding: ShortcutBinding
    /// On the keyboard shortcuts sheet (screen 37).
    var inSheet = true
    /// K5a: in its context this takes the key of an anywhere command, whose menu item is disabled there (with its
    /// reason) and gives up the key: Space, ⇧Space, ⌫ and ⌘D in Wallpapers.
    var over: CommandID? = nil
}

/// The one shortcut table (doc 07 section 7; screen 37). The menus, the key handlers, the sheet and the command
/// palette all read it. Its order is the sheet's.
enum Shortcuts {
    private typealias K = KeyCombo

    static let table: [Shortcut] = [
        // Anywhere
        .init(command: .search, keys: K("k", .command), context: .anywhere, binding: .toolbar),
        .init(command: .shortcuts, keys: K("/", .command), context: .anywhere, binding: .menu),
        .init(command: .settings, keys: K(",", .command), context: .anywhere, binding: .menu),
        .init(command: .undo, keys: K("z", .command), context: .anywhere, binding: .editMenu),
        .init(command: .redo, keys: K("z", [.shift, .command]), context: .anywhere, binding: .editMenu),
        .init(command: .showHistory, keys: K("y", .command), context: .anywhere, binding: .menu),
        .init(command: .saveVersion, keys: K("s", .command), context: .anywhere, binding: .menu),
        .init(command: .newWindow, keys: K("n", .command), context: .anywhere, binding: .menu),
        .init(command: .newTab, keys: K("t", .command), context: .anywhere, binding: .menu),
        .init(command: .duplicate, keys: K("d", .command), context: .anywhere, binding: .menu),
        .init(command: .close, keys: K("w", .command), context: .anywhere, binding: .menu),
        // Libraries
        .init(command: .openPalette, keys: K(.returnKey), context: .libraries, binding: .view),
        .init(command: .deleteFromLibrary, keys: K(.delete, .command), context: .libraries, binding: .view),
        // Doors
        .init(command: .topic, keys: K("t", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .library, keys: K("l", [.option, .command]), context: .anywhere, binding: .window),
        .init(command: .image, keys: K("i", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .seed, keys: K("s", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .harmony, keys: K("r", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .pickFromScreen, keys: K("i"), context: .anywhere, binding: .menu),
        // Stages
        .init(command: .iterate, keys: K("1", .command), context: .anywhere, binding: .menu),
        .init(command: .apply, keys: K("2", .command), context: .anywhere, binding: .menu),
        .init(command: .systemize, keys: K("3", .command), context: .anywhere, binding: .menu),
        .init(command: .exportStage, keys: K("4", .command), context: .anywhere, binding: .menu),
        .init(command: .exportAgain, keys: K("e", [.shift, .command]), context: .anywhere, binding: .menu),
        // Iterate
        .init(command: .shuffleUnlocked, keys: K(.space), context: .anywhere, binding: .menu),
        .init(command: .shuffleOne, keys: K(.space, .shift), context: .anywhere, binding: .menu),
        .init(command: .shuffleWithinMood, keys: K(.space, .option), context: .anywhere, binding: .menu),
        .init(command: .selectTone, keys: K(.digits), context: .iterate, binding: .view),
        .init(command: .alternatives, keys: K(.leftRight), context: .iterate, binding: .view),
        .init(command: .lockTone, keys: K("l"), context: .anywhere, binding: .menu),
        .init(command: .addTone, keys: K("=", .command), context: .anywhere, binding: .menu),
        .init(command: .removeTone, keys: K(.delete), context: .anywhere, binding: .menu),
        .init(command: .copyHex, keys: K("c", .command), context: .iterate, binding: .view),
        .init(command: .copyLCH, keys: K("c", [.option, .command]), context: .iterate, binding: .view),
        .init(command: .whatsMissing, keys: K("w"), context: .anywhere, binding: .menu),
        .init(command: .newBranch, keys: K("b"), context: .anywhere, binding: .menu),
        // Topic
        .init(command: .newSet, keys: K("r"), context: .topic, binding: .view),
        .init(command: .moreLike, keys: K("r", .shift), context: .topic, binding: .view),
        .init(command: .explain, keys: K("e"), context: .topic, binding: .view),
        // Apply and Systemize
        .init(command: .roleShuffle, keys: K("r", .shift), context: .apply, binding: .view),
        .init(command: .lightPreview, keys: K("d"), context: .anywhere, binding: .menu),
        .init(command: .pin, keys: K("p"), context: .systemize, binding: .view),
        .init(command: .nextFailure, keys: K("f"), context: .systemize, binding: .view),
        // Window
        .init(command: .showSidebar, keys: K("s", [.control, .command]), context: .anywhere, binding: .menu),
        .init(command: .showInspector, keys: K("0", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .fullScreen, keys: K("f", [.control, .command]), context: .anywhere, binding: .menu),
        .init(command: .closeSheet, keys: K(.escape), context: .anywhere, binding: .view),
        // Curator mode (doc 04 10.2), hidden, so not on the sheet.
        .init(command: .markReady, keys: K(.returnKey, .command), context: .curator, binding: .view, inSheet: false),
        // K5a: Wallpapers (doc 06 6.7, doc 10 5.5), the sheet's fifth column. ⌥⌘W is View > Wallpapers; ⌘N on home
        // and ⇧⌘E in the editor come through New window and Export again; Space, ⇧Space, ⌫ and ⌘D take the palette
        // commands' keys while Wallpapers is open. ⌘J (Describe it) comes with K6.
        .init(command: .wallpapers, keys: K("w", [.option, .command]), context: .anywhere, binding: .menu),
        .init(command: .newWallpaper, keys: K("n", .command), context: .wallpaper, binding: .through(.newWindow)),
        .init(command: .shuffleWallpaper, keys: K(.space), context: .wallpaper, binding: .view, over: .shuffleUnlocked),
        .init(command: .shuffleWallpaperTones, keys: K(.space, .shift), context: .wallpaper, binding: .view,
              over: .shuffleOne),
        .init(command: .toggleHandles, keys: K("h"), context: .wallpaper, binding: .menu),
        .init(command: .nextElement, keys: K(.tab), context: .wallpaper, binding: .view),
        // Screen 37 draws only Tab on the Elements row.
        .init(command: .previousElement, keys: K(.tab, .shift), context: .wallpaper, binding: .view, inSheet: false),
        .init(command: .nudge, keys: K(.arrows), context: .wallpaper, binding: .view),
        .init(command: .nudgeLarge, keys: K(.arrows, .shift), context: .wallpaper, binding: .view),
        .init(command: .openTonePicker, keys: K(.returnKey), context: .wallpaper, binding: .view),
        .init(command: .assignTone, keys: K(.digits), context: .wallpaper, binding: .view),
        .init(command: .removeElements, keys: K(.delete), context: .wallpaper, binding: .view, over: .removeTone),
        .init(command: .nextForm, keys: K("]", .command), context: .wallpaper, binding: .menu),
        .init(command: .previousForm, keys: K("[", .command), context: .wallpaper, binding: .menu),
        .init(command: .exportWallpaper, keys: K("e", .command), context: .wallpaper, binding: .menu),
        .init(command: .exportWallpaperAgain, keys: K("e", [.shift, .command]), context: .wallpaper,
              binding: .through(.exportAgain)),
        .init(command: .duplicateWallpaper, keys: K("d", .command), context: .wallpaper, binding: .menu, over: .duplicate),
        // On Wallpapers home (Edit > Delete wallpaper); Your library's ⌘⌫ is its own (the item gives up the key there).
        // Screen 37 does not draw ⌘⌫ on home in the Wallpapers group.
        .init(command: .deleteWallpaper, keys: K(.delete, .command), context: .wallpaper, binding: .menu, inSheet: false),
        .init(command: .describeWallpaper, keys: K("j", .command), context: .wallpaper, binding: .menu),
    ]

    /// K5a: a menu item whose key another command shares carries it only while it is enabled, so the key reaches
    /// the other one where this one does not work (Your library's ⌘⌫, the wallpaper editor's Space).
    static func sharesKey(_ id: CommandID) -> Bool {
        guard let keys = keys(id) else { return false }
        return table.contains { $0.command != id && $0.keys == keys }
    }

    private static let byCommand: [CommandID: Shortcut] =
        Dictionary(table.map { ($0.command, $0) }, uniquingKeysWith: { a, _ in a })

    static func entry(_ id: CommandID) -> Shortcut? { byCommand[id] }

    static func keys(_ id: CommandID) -> KeyCombo? { byCommand[id]?.keys }

    /// The menu bar carries this command's keys, so no view handles them too.
    static func isMenuBound(_ id: CommandID?) -> Bool { id.flatMap { byCommand[$0] }?.binding == .menu }

    /// The palette commands a wallpaper command takes the key of, while Wallpapers is open.
    static let overridden: [CommandID: CommandID] =
        Dictionary(table.compactMap { s in s.over.map { ($0, s.command) } }, uniquingKeysWith: { a, _ in a })

    /// The view-bound command in a context that a key press is, if any.
    static func command(in context: ShortcutContext, characters: String, modifiers: NSEvent.ModifierFlags) -> CommandID? {
        table.first { $0.context == context && $0.keys.matches(characters: characters, modifiers: modifiers) }?.command
    }
}

extension View {
    /// The table's shortcut on a button or menu item, when a menu item can carry it (none for nil).
    @ViewBuilder func keyboardShortcut(_ id: CommandID?) -> some View {
        if let id, let keys = Shortcuts.keys(id), let key = keys.keyEquivalent {
            keyboardShortcut(key, modifiers: keys.mods.eventModifiers)
        } else {
            self
        }
    }
}

/// The keyboard shortcuts sheet (screen 37): four columns of groups, each row a title and its keys from the table.
enum ShortcutSheet {
    struct Row: Hashable, Sendable {
        let title: String
        let commands: [CommandID]
        var keys: [KeyCombo] { commands.compactMap(Shortcuts.keys) }
    }

    struct Group: Hashable, Sendable {
        let title: String
        let rows: [Row]
    }

    static let title = "Keyboard shortcuts"
    static let subtitle = "Single keys work when no text field is active"
    static let findPlaceholder = "Find a shortcut"

    private static func r(_ title: String, _ commands: CommandID...) -> Row { Row(title: title, commands: commands) }

    static let columns: [[Group]] = [
        [
            Group(title: "Anywhere", rows: [
                r("Search or run a command", .search), r("Shortcuts", .shortcuts), r("Settings", .settings),
                r("Undo, redo", .undo, .redo), r("History", .showHistory), r("Save version", .saveVersion),
                r("New window", .newWindow), r("New tab", .newTab), r("Duplicate", .duplicate),
                r("Close", .close),
            ]),
            Group(title: "Libraries", rows: [r("Open palette", .openPalette),
                                             r("Delete from Your library", .deleteFromLibrary)]),
        ],
        [
            Group(title: "Doors", rows: [
                r("Topic", .topic), r("Library", .library), r("Image", .image), r("Seed colour", .seed),
                r("Harmony", .harmony), r("Pick from screen", .pickFromScreen),
            ]),
            Group(title: "Stages", rows: [
                r("Iterate", .iterate), r("Apply", .apply), r("Systemize", .systemize), r("Export", .exportStage),
                r("Export again", .exportAgain),
            ]),
        ],
        [
            Group(title: "Iterate", rows: [
                r("Shuffle unlocked tones", .shuffleUnlocked), r("Shuffle one tone", .shuffleOne),
                r("Shuffle within mood", .shuffleWithinMood), r("Select a tone", .selectTone),
                r("Step through alternatives", .alternatives), r("Lock or unlock tone", .lockTone),
                r("Add tone", .addTone), r("Remove tone", .removeTone), r("Copy hex", .copyHex),
                r("Copy as LCH", .copyLCH), r("What’s missing", .whatsMissing), r("New branch", .newBranch),
            ]),
        ],
        [
            Group(title: "Topic", rows: [r("New set", .newSet), r("More like the selected", .moreLike),
                                         r("Explain", .explain)]),
            Group(title: "Apply and Systemize", rows: [
                r("Role shuffle", .roleShuffle), r("Light or dark preview", .lightPreview),
                r("Pin token to its step", .pin), r("Next failing token", .nextFailure),
            ]),
            Group(title: "Window", rows: [
                r("Sidebar", .showSidebar), r("Inspector", .showInspector), r("Full screen", .fullScreen),
                r("Close sheet or preview", .closeSheet),
            ]),
        ],
        // K5a: doc 06 6.7 and doc 10 5.5, in a fifth column (four would run past the smallest window's height).
        [
            // Short titles: the group says Wallpapers, and five columns fit the smallest window.
            Group(title: "Wallpapers", rows: [
                r("Open Wallpapers", .wallpapers), r("New (on home)", .newWallpaper),
                r("Shuffle", .shuffleWallpaper), r("Shuffle tones", .shuffleWallpaperTones),
                r("Handles", .toggleHandles), r("Elements", .nextElement),
                r("Nudge", .nudge), r("Nudge 10 pt", .nudgeLarge), r("Tone picker", .openTonePicker),
                r("Assign tone", .assignTone), r("Remove", .removeElements),
                // Screen 37: Export and Export again (⌘E, ⇧⌘E) share a row; Describe it comes last; ⇧Tab and
                // Delete on home are not drawn.
                r("Forms", .nextForm, .previousForm), r("Export", .exportWallpaper, .exportWallpaperAgain),
                r("Duplicate", .duplicateWallpaper), r("Describe it", .describeWallpaper),
            ]),
        ],
    ]

    /// Find a shortcut: rows whose title or keys contain the text (case- and accent-insensitive); empty groups go.
    static func filter(_ text: String) -> [[Group]] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return columns }
        let needle = CommandPaletteModel.fold(q)
        return columns.map { column in
            column.compactMap { g in
                let rows = g.rows.filter { row in
                    CommandPaletteModel.fold(row.title).contains(needle)
                        || row.keys.contains { CommandPaletteModel.fold($0.display).contains(needle) }
                }
                return rows.isEmpty ? nil : Group(title: g.title, rows: rows)
            }
        }
    }
}

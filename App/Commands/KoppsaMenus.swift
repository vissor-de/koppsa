import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI

/// The menu bar as screen 71 draws it (doc 07 section 8): five menus, each item a command of the shortcut table.
enum KoppsaMenus {
    struct Item: Hashable, Sendable {
        let title: String
        /// nil for the system's own items (Help's search field).
        let command: CommandID?
        var dividerAbove = false
    }

    struct Menu: Hashable, Sendable {
        let title: String
        let items: [Item]
    }

    // Safe: a constant, well-formed URL literal.
    static let guideURL = URL(string: "https://koppsa.com/guide")!
    static let feedbackURL = URL(string: "https://koppsa.com/feedback")!

    private static func i(_ title: String, _ command: CommandID?, divider: Bool = false) -> Item {
        Item(title: title, command: command, dividerAbove: divider)
    }

    static let koppsa = Menu(title: "Koppsa", items: [
        i("About Koppsa", .about), i("Check for updates…", .checkForUpdates), i("Settings…", .settings, divider: true),
        i("Hide Koppsa", .hide, divider: true), i("Hide others", .hideOthers), i("Quit Koppsa", .quit, divider: true),
    ])

    static let file = Menu(title: "File", items: [
        i("New from topic", .topic), i("New from image…", .image), i("New from seed colour", .seed),
        i("New from harmony", .harmony),
        // K5a (doc 10 2): Wallpapers' File items, where screen 71b draws them.
        i("New wallpaper from this palette", .newWallpaperFromPalette),
        i("New window", .newWindow, divider: true), i("New tab", .newTab), i("Open recent", .openRecent),
        i("Save version", .saveVersion, divider: true), i("Duplicate", .duplicate),
        i("Export again", .exportAgain), i("Export…", .export),
        i("Export wallpaper…", .exportWallpaper), i("Set as desktop picture", .setAsDesktop),
        i("Close", .close, divider: true),
    ])

    /// K5a: the wallpaper items of the system's Edit menu (after Undo and Redo, which the design does not draw).
    static let edit = Menu(title: "Edit", items: [
        i("Rename wallpaper", .renameWallpaper), i("Duplicate wallpaper", .duplicateWallpaper),
        i("Delete wallpaper", .deleteWallpaper),
    ])

    static let palette = Menu(title: "Palette", items: [
        i("Shuffle unlocked tones", .shuffleUnlocked), i("Shuffle one tone", .shuffleOne),
        i("Shuffle within mood", .shuffleWithinMood), i("Lock tone", .lockTone, divider: true),
        i("Split tone", .splitTone), i("Add tone", .addTone), i("Remove tone", .removeTone),
        i("What’s missing", .whatsMissing, divider: true), i("New branch", .newBranch),
        i("Compare branches", .compareBranches), i("Pick from screen", .pickFromScreen, divider: true),
        i("Find similar in library", .findSimilar), i("New token…", .newToken, divider: true),
        // Doc 10 2: the shared Make a wallpaper on the open palette (the File item's command, no shortcut).
        i("Make a wallpaper", .makeWallpaper, divider: true),
    ])

    static let view = Menu(title: "View", items: [
        i("Iterate", .iterate), i("Apply", .apply), i("Systemize", .systemize), i("Export", .exportStage),
        // K5a: Wallpapers and the editor's handles and forms (screen 71b).
        i("Wallpapers", .wallpapers, divider: true), i("Show handles", .toggleHandles), i("Next form", .nextForm),
        i("Previous form", .previousForm), i("Describe it", .describeWallpaper),
        // A63: screen 71 has no Tone by tone; it stays on the tone's menu and in the command palette. Screens 71 and
        // 71b put Light preview with the sidebar and inspector.
        i("Light preview", .lightPreview, divider: true), i("Show sidebar", .showSidebar),
        i("Show inspector", .showInspector), i("Show history", .showHistory),
        i("Enter full screen", .fullScreen, divider: true),
    ])

    /// Search is the system's Help search field.
    static let help = Menu(title: "Help", items: [
        i("Search", nil), i("Keyboard shortcuts", .shortcuts, divider: true), i("Koppsa guide", .koppsaGuide),
        i("Send feedback", .sendFeedback),
    ])

    static let menus = [koppsa, file, edit, palette, view, help]

    /// Screen 71b: while Wallpapers is showing, File has no palette Export… and the Palette menu no New token…; the
    /// Palette menu ends with this note instead.
    static let hiddenInWallpapers: Set<CommandID> = [.export, .newToken]
    static let paletteNote = "Works on palettes, not wallpapers"

    static func visible(_ id: CommandID, inWallpapers: Bool) -> Bool {
        !(inWallpapers && hiddenInWallpapers.contains(id))
    }

    /// I1: the Koppsa menu's update items: Check for updates…, and Download update while a newer release is known.
    static func updateItems(available: Bool) -> [CommandID] {
        available ? [.checkForUpdates, .downloadUpdate] : [.checkForUpdates]
    }

    /// A62: View's full screen item says what it will do.
    static func fullScreenTitle(isFullScreen: Bool) -> String { isFullScreen ? "Exit full screen" : "Enter full screen" }

    /// A command's menu title, for the command palette.
    static func title(of id: CommandID) -> String? {
        menus.lazy.flatMap(\.items).first { $0.command == id }?.title
    }

    /// Open recent lists this many of the newest palettes (the macOS default for recent documents).
    static let recentCount = 10
}

/// Whether a command can run now (menus are enabled exactly when their action can).
@MainActor struct CommandState {
    let session: PaletteSession
    /// The command palette's own list: what the window could run once the palette closes.
    var ignoresModal = false

    private var hasPalette: Bool { session.document != nil && session.canChangeStage && !inWallpapers }
    private var onIterate: Bool { hasPalette && session.stage == .iterate }
    /// Audit 2, I84 (decided): the tone and shuffle commands act on Iterate's cards, which Compare covers: off while
    /// it is open.
    private var onTones: Bool { onIterate && !session.compareOpen }
    /// K5a: Wallpapers home or a wallpaper is open in this window.
    var inWallpapers: Bool { session.destination.isWallpapers }
    private var onWallpapersHome: Bool { session.destination == .wallpapers }

    /// K5a: the commands that act on a palette, disabled with their reason while Wallpapers is open: the Palette
    /// menu (Pick from screen, a door, stays), the stages and the palette's File items.
    static let paletteOnly: Set<CommandID> = {
        var ids = Set(KoppsaMenus.palette.items.compactMap(\.command)).subtracting([.pickFromScreen])
        ids.formUnion([.saveVersion, .duplicate, .export, .showHistory, .iterate, .apply, .systemize, .exportStage,
                       .lightPreview, .toneByTone, .selectTone, .alternatives, .copyHex, .copyLCH, .roleShuffle,
                       .pin, .nextFailure])
        return ids
    }()

    /// F5, F12: palette commands that Your library runs on its selected card.
    static let yourLibraryCommands: Set<CommandID> = [.findSimilar, .exportAgain]

    /// The commands that act on an open palette: with none open they are disabled in the menus and left out of
    /// the command palette.
    static let paletteCommands: Set<CommandID> = [
        .saveVersion, .findSimilar, .addTone, .exportAgain, .export, .showHistory, .iterate, .apply, .systemize,
        .exportStage, .shuffleUnlocked, .shuffleWithinMood, .shuffleOne, .lockTone, .removeTone, .splitTone,
        .whatsMissing, .newBranch, .compareBranches, .lightPreview, .toneByTone, .selectTone, .alternatives, .copyHex, .copyLCH,
        .roleShuffle, .pin, .nextFailure, .undo, .redo, .newToken,
    ]

    /// While the command palette or the shortcuts sheet is open, only these reach the window (A52, A81): the rest
    /// are disabled, so their keys go to the field being typed in and nothing changes behind.
    static let underModal: Set<CommandID> = [.quit, .hide, .hideOthers, .close, .fullScreen, .closeSheet, .undo, .redo]

    /// The command palette or the shortcuts sheet is over the window.
    var modalOpen: Bool { !ignoresModal && (session.commandPaletteOpen || session.shortcutsSheetOpen) }

    /// A dialog is over the window (E62, E88): New token or an Export dialog. Menu keys do not reach the page
    /// behind (⌘1 to ⌘4 stay put, ⇧⌘E does not run again); undo and redo reach only the field being typed in.
    /// F55: Your library's delete dialog and permanent-delete confirm count too, so ⌘K, ⌘/ and the rest cannot
    /// open over them.
    var dialogOpen: Bool {
        session.updateSheetOpen || session.newTokenShown != nil || session.exportFlow != nil
            || session.yourLibraryModel?.deleteDialog != nil || session.yourLibraryModel?.trashConfirm != nil
    }

    func isEnabled(_ id: CommandID) -> Bool {
        if modalOpen, !Self.underModal.contains(id) { return false }
        if dialogOpen, !Self.underModal.contains(id) { return false }
        if dialogOpen, id == .undo || id == .redo { return CommandRouter.textHasFocus }
        // Audit 1, S11: the focused place's own history, or the text field being edited.
        if id == .undo { return CommandRouter.textHasFocus || session.undoPlace?.canUndo == true }
        if id == .redo { return CommandRouter.textHasFocus || session.undoPlace?.canRedo == true }
        if inWallpapers, Self.paletteOnly.contains(id) { return false }
        if let wallpaper = wallpaperEnabled(id) { return wallpaper }
        // K3: ⌘Z and ⇧⌘Z in the wallpaper editor step its own history; Space shuffles, ⇧Space shuffles the tones,
        // ⌘] and ⌘[ step through the forms (doc 10 10).
        if let editor = session.wallpaperEditor {
            switch id {
            case .undo: return CommandRouter.textHasFocus || editor.canUndo
            case .redo: return CommandRouter.textHasFocus || editor.canRedo
            // K4b: ⇧⌘E exports again once there is a folder (doc 10 5.2).
            case .exportAgain:
                return session.wallpapersModel?.running == nil
                    && WallpaperOutputService.canExportAgain(editor.wallpaperDocument)
            default: break
            }
        }
        // ⌘Z in the Image door takes back a replaced image or a Re-sample.
        if id == .undo, session.imageDoorCanUndo || session.yourLibraryCanUndo || session.curatorCanUndo { return true }
        // K5: ⌘Z on Wallpapers home right after a delete brings the wallpaper back.
        if id == .undo, session.wallpaperCanUndoDelete { return true }
        if !hasPalette, Self.paletteCommands.contains(id),
           !(session.destination == .yourLibrary && Self.yourLibraryCommands.contains(id)) {
            // Undo and redo still reach a text field being edited.
            return (id == .undo || id == .redo) && CommandRouter.textHasFocus
        }
        switch id {
        case .newWindow, .newTab: return true
        case .saveVersion: return hasPalette
        // I1: with the app's update check; Download update only while a newer release is known.
        case .checkForUpdates: return session.updates.map { !$0.isChecking } ?? false
        case .downloadUpdate: return session.updates?.showsPill ?? false
        case .addTone: return hasPalette && session.canAddTone && !session.compareOpen
        // F5: in Your library, the selected card's look-alikes among your palettes.
        case .findSimilar:
            if hasPalette { return true }
            return session.destination == .yourLibrary && session.yourLibraryModel?.hasSelection == true
        case .about, .settings, .hide, .hideOthers, .quit, .topic, .image, .seed, .harmony, .library, .wallpapers, .close,
             .pickFromScreen, .showSidebar, .showInspector, .fullScreen, .search, .shortcuts, .koppsaGuide,
             .sendFeedback:
            return true
        case .undo, .redo: return true
        case .openRecent: return !session.recentPalettes.isEmpty
        case .duplicate:
            if hasPalette { return true }
            // K5: a selected card on Wallpapers home.
            if session.destination == .wallpapers { return session.wallpapersModel?.selection != nil }
            return session.destination == .yourLibrary && session.yourLibraryModel?.hasSelection == true
        // F12: ⇧⌘E in Your library exports the selected card again.
        case .exportAgain:
            if hasPalette { return session.canExportAgain }
            return session.destination == .yourLibrary && session.yourLibraryModel?.canExportAgainSelection == true
        case .export, .showHistory: return hasPalette
        case .iterate, .apply, .systemize, .exportStage: return hasPalette
        case .shuffleUnlocked: return onTones && (session.palette?.tones ?? []).contains { !$0.locked }
        case .shuffleWithinMood: return onTones && (session.palette?.tones ?? []).contains { !$0.locked }
        case .shuffleOne: return onTones && session.toneMenu.hasSelection
        // Audit 2, I60: L and Delete act on the Image door's selected tone too, as its inspector's Lock and Drop.
        case .lockTone: return onTones && session.toneMenu.hasSelection || KoppsaMenus.imageTone(session) != nil
        case .removeTone:
            if session.destination == .image, let image = session.imageModel {
                return image.detail != nil && image.canDropTone
            }
            return onTones && session.toneMenu.hasSelection
        case .splitTone: return onTones && session.toneMenu.splitReason == nil
        case .whatsMissing: return onTones && (session.whatsMissingOpen || session.canShowWhatsMissing)
        case .newBranch: return onIterate && session.canBranch
        case .compareBranches: return onIterate && session.canCompare
        case .lightPreview: return hasPalette && (session.stage == .apply || session.stage == .systemize)
        case .toneByTone: return onTones && session.toneMenu.hasSingle
        case .selectTone, .alternatives: return onTones
        // A51: copying needs a selected tone.
        case .copyHex, .copyLCH: return onTones && session.toneMenu.hasSelection || KoppsaMenus.imageTone(session) != nil
        case .roleShuffle: return hasPalette && session.stage == .apply
        // E59: on Systemize, with no New token form open.
        case .newToken: return hasPalette && session.stage == .systemize && session.newTokenShown == nil
        case .pin, .nextFailure: return hasPalette && session.stage == .systemize
        // A51: Topic's keys act on its proposals: New set needs a set, the others a selected proposal.
        case .newSet, .moreLike, .explain:
            guard session.destination == .topic else { return false }
            guard let topic = session.topicModel else { return true }
            return id == .newSet ? topic.result != nil : topic.hasSelectedProposal
        case .openPalette, .deleteFromLibrary: return session.destination == .yourLibrary
        case .closeSheet: return true
        case .markReady: return session.destination == .curator
        case .newWallpaperFromPalette: return hasPalette
        case .makeWallpaper: return session.document != nil
        case .nextForm, .previousForm, .toggleHandles, .assignTone, .openTonePicker, .exportWallpaper, .setAsDesktop,
             .renameWallpaper, .duplicateWallpaper, .deleteWallpaper, .shuffleWallpaper, .shuffleWallpaperTones,
             .removeElements, .freezeColours, .followPalette, .changePalette, .newWallpaper, .exportWallpaperAgain,
             .nextElement, .previousElement, .nudge, .nudgeLarge, .describeWallpaper:
            return false
        }
    }

    /// K5a: the Wallpapers commands where they work (nil: not a wallpaper command here, decided below).
    private func wallpaperEnabled(_ id: CommandID) -> Bool? {
        let model = session.wallpapersModel
        let idle = model?.running == nil
        if let editor = session.wallpaperEditor {
            switch id {
            case .shuffleWallpaper, .shuffleWallpaperTones, .nextForm, .previousForm, .describeWallpaper:
                return editor.formPalette != nil
            // K3b: ⌫ removes the selected elements (never below the form's minimum); H shows or hides the handles.
            case .removeElements: return editor.canRemoveSelection
            case .toggleHandles: return editor.handles != nil
            case .assignTone, .openTonePicker, .nudge, .nudgeLarge: return !editor.selection.isEmpty
            case .nextElement, .previousElement: return !editor.recipe.tabOrder.isEmpty
            case .exportWallpaper, .setAsDesktop: return idle
            case .exportWallpaperAgain:
                return idle && WallpaperOutputService.canExportAgain(editor.wallpaperDocument)
            case .renameWallpaper, .duplicateWallpaper, .changePalette: return true
            // Screen 71b: a new wallpaper from the open wallpaper's palette, while it is there.
            case .newWallpaperFromPalette: return editor.document != nil
            case .freezeColours: return !editor.isFrozen
            case .followPalette: return editor.canFollowPalette
            case .deleteWallpaper, .newWallpaper: return false
            default: return nil
            }
        }
        if onWallpapersHome {
            let selected = model?.selection != nil
            switch id {
            case .newWallpaper: return true
            // On a selected card; ⌘⌫ never deletes under a name being typed.
            case .renameWallpaper, .duplicateWallpaper: return selected
            case .deleteWallpaper: return selected && !CommandRouter.textHasFocus
            default: break
            }
        }
        switch id {
        case .setAsDesktop, .renameWallpaper, .duplicateWallpaper, .deleteWallpaper, .shuffleWallpaper,
             .shuffleWallpaperTones, .removeElements, .freezeColours, .followPalette, .changePalette, .newWallpaper,
             .exportWallpaperAgain, .nextElement, .previousElement, .nudge, .nudgeLarge, .nextForm, .previousForm,
             .toggleHandles, .assignTone, .openTonePicker, .exportWallpaper, .describeWallpaper:
            return false
        default: return nil
        }
    }

    /// K5a: why a command is off, for its menu item's tooltip (every disabled item says why); nil while it works.
    func reason(_ id: CommandID) -> String? {
        guard !isEnabled(id) else { return nil }
        if modalOpen { return "Close the command palette or the shortcuts first" }
        if dialogOpen { return "Finish the open dialog first" }
        if inWallpapers, Self.paletteOnly.contains(id) { return KoppsaMenus.paletteNote }
        let editor = session.wallpaperEditor
        switch id {
        // Audit 2, I84: while Compare covers the cards.
        case .addTone, .shuffleUnlocked, .shuffleWithinMood, .shuffleOne, .lockTone, .removeTone, .splitTone,
             .whatsMissing, .toneByTone, .selectTone, .alternatives, .copyHex, .copyLCH
            where onIterate && session.compareOpen:
            return PaletteSession.closeCompareFirst
        case .addTone: return session.addToneUnavailableReason ?? "Open a palette first"
        case .newBranch: return session.branchUnavailableReason ?? "Open a palette first"
        case .splitTone where hasPalette: return session.toneMenu.splitReason ?? "Select one unlocked tone"
        case .exportAgain:
            if editor != nil { return "Export once first" }
            return hasPalette ? "Export once first" : "Open a palette first"
        case .exportWallpaperAgain: return editor == nil ? "Open a wallpaper first" : "Export once first"
        case .shuffleOne, .lockTone, .removeTone, .copyHex, .copyLCH, .toneByTone where onIterate:
            return "Select a tone first"
        case .shuffleUnlocked, .shuffleWithinMood where onIterate: return "Every tone is locked"
        case .whatsMissing, .compareBranches where onIterate: return "Nothing to show yet"
        case .shuffleUnlocked, .shuffleWithinMood, .shuffleOne, .lockTone, .splitTone, .removeTone, .whatsMissing,
             .newBranch, .compareBranches, .toneByTone, .selectTone, .alternatives, .copyHex, .copyLCH:
            return hasPalette ? "Works in Iterate" : "Open a palette first"
        case .lightPreview: return hasPalette ? "Works in Apply and Systemize" : "Open a palette first"
        case .roleShuffle: return hasPalette ? "Works in Apply" : "Open a palette first"
        case .newToken, .pin, .nextFailure: return hasPalette ? "Works in Systemize" : "Open a palette first"
        case .newSet, .moreLike, .explain: return "Works in Topic"
        case .openPalette, .deleteFromLibrary: return "Works in Your library"
        case .markReady: return "Works in curator mode"
        case .openRecent: return "No recent palettes"
        case .checkForUpdates: return "Checking for updates"
        case .downloadUpdate: return "No update available"
        case .findSimilar, .duplicate: return "Open a palette or select one in Your library"
        case .newWallpaperFromPalette, .makeWallpaper: return "Open a palette first"
        case .renameWallpaper, .duplicateWallpaper:
            return onWallpapersHome ? "Select a wallpaper first" : "Open Wallpapers first"
        case .deleteWallpaper:
            if editor != nil { return "Delete from the wallpaper menu (…)" }
            return onWallpapersHome ? "Select a wallpaper first" : "Open Wallpapers first"
        case .newWallpaper: return "Works on Wallpapers home"
        case .toggleHandles: return editor == nil ? "Open a wallpaper first" : "This form has no handles"
        case .exportWallpaper, .setAsDesktop:
            return editor == nil ? "Open a wallpaper first" : "Wait for the export or the desktop picture"
        case .shuffleWallpaper, .shuffleWallpaperTones, .nextForm, .previousForm, .describeWallpaper:
            return editor == nil ? "Open a wallpaper first" : "The palette has no tones"
        case .removeElements: return editor == nil ? "Open a wallpaper first" : "The form keeps at least this many"
        case .assignTone, .openTonePicker, .nudge, .nudgeLarge:
            return editor == nil ? "Open a wallpaper first" : "Select an element first"
        case .freezeColours: return editor == nil ? "Open a wallpaper first" : "The colours are frozen"
        case .followPalette: return editor == nil ? "Open a wallpaper first" : "The palette is not there to follow"
        case .changePalette, .nextElement, .previousElement: return "Open a wallpaper first"
        default: return hasPalette || id == .undo || id == .redo ? "Nothing to do here" : "Open a palette first"
        }
    }
}

/// What a command needs from the window that runs it.
@MainActor struct CommandEnvironment {
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    var openAbout: () -> Void = {}
    /// ⌘N and ⌘T (H17).
    var newWindow: (NewWindowKind) -> Void = { WindowOpener.shared.request($0, from: NSApp?.keyWindow) }
    /// The app and window actions AppKit runs: Settings, Hide, Hide others, Quit, Close, Enter full screen.
    var system: @MainActor (CommandID) -> Void = CommandRouter.systemAction
    /// Settings (⌘, and the command palette's row): SwiftUI's openSettings.
    var openSettings: () -> Void = { NSApp?.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) }
    /// I: Pick spot in the Image door with a photo, else the system loupe.
    var pickColour: @MainActor (PaletteSession) -> Void = CommandRouter.pickFromScreen
}

/// Runs a command: each calls the action the screens already have.
@MainActor enum CommandRouter {
    /// A text field is being edited.
    static var textHasFocus: Bool { NSApp?.keyWindow?.firstResponder is NSTextView }

    /// A single-key menu item pressed while a text field is being edited: the key goes to the field instead.
    /// Returns whether it did.
    static func forwardToText(_ id: CommandID) -> Bool {
        guard let keys = Shortcuts.keys(id), keys.mods.isDisjoint(with: [.command, .control]),
              let event = NSApp?.currentEvent, event.type == .keyDown,
              let text = NSApp?.keyWindow?.firstResponder as? NSTextView
        else { return false }
        return forward(event, to: text)
    }

    /// A74: the key event itself goes to the field, through its input context: Caps Lock, the keyboard layout and
    /// an input method's composition apply as for any typed key (the table's own character is not inserted).
    @discardableResult static func forward(_ event: NSEvent, to text: NSTextView) -> Bool {
        guard event.type == .keyDown, event.modifierFlags.isDisjoint(with: [.command, .control]) else { return false }
        text.interpretKeyEvents([event])
        return true
    }

    /// Runs a command. `forwardKeys`: a single-key menu item pressed while a text field is being edited types its
    /// key instead (menu key equivalents); the command palette runs its rows with false, so Return always runs the
    /// highlighted row and no key text reaches its field (A47).
    static func perform(_ id: CommandID, session: PaletteSession, env: CommandEnvironment = .init(),
                        forwardKeys: Bool = true) {
        if forwardKeys, forwardToText(id) { return }
        guard CommandState(session: session).isEnabled(id) else { return }
        switch id {
        case .about: env.openAbout()
        case .settings: env.openSettings()
        case .hide, .hideOthers, .quit, .close, .fullScreen: env.system(id)
        case .topic: session.destination = .topic
        case .image: session.destination = .image
        case .seed: session.destination = .seed
        case .harmony: session.destination = .harmony
        case .library: session.destination = .library
        case .wallpapers: session.destination = .wallpapers
        case .findSimilar:
            if session.destination == .yourLibrary, let model = session.yourLibraryModel, let id = model.selection {
                Task { await model.findSimilar(id) }
                return
            }
            guard let request = session.similarRequest else { return }
            session.pendingSimilar = request
            session.destination = .library
        case .duplicateWallpaper: session.duplicateWallpaper()
        case .duplicate:
            guard let model = session.yourLibraryModel else { return }
            if let id = session.destination.paletteID {
                Task {
                    await session.flush()
                    await model.duplicate(id)
                }
            } else if let id = model.selection {
                Task { await model.duplicate(id) }
            }
        case .exportAgain where session.wallpaperEditor != nil, .exportWallpaperAgain:
            session.exportWallpaper(again: true)
        case .exportWallpaper: session.exportWallpaper(again: false)
        // K5a: the other Wallpapers commands (menus and the command palette).
        case .setAsDesktop: session.setDesktopWallpaper()
        case .newWallpaperFromPalette:
            // Screen 71b: on in the wallpaper editor, from the wallpaper's palette.
            if let editor = session.wallpaperEditor, editor.document != nil {
                session.makeWallpaper(from: .yours(editor.recipe.paletteID))
            } else {
                session.newWallpaperFromThisPalette()
            }
        case .makeWallpaper: session.newWallpaperFromThisPalette()
        case .newWallpaper:
            if let wallpapers = session.wallpapersModel { Task { await wallpapers.newFromOpenPalette(in: session) } }
        case .renameWallpaper, .deleteWallpaper, .changePalette, .freezeColours, .followPalette:
            session.performWallpaperMenu(id)
        case .shuffleWallpaper: session.wallpaperEditor?.shuffle()
        case .shuffleWallpaperTones: session.wallpaperEditor?.shuffleTones()
        case .removeElements: session.wallpaperEditor?.removeSelection()
        case .nextElement: session.wallpaperEditor?.selectNext(1)
        case .previousElement: session.wallpaperEditor?.selectNext(-1)
        case .nudge, .nudgeLarge: break
        case .describeWallpaper: session.wallpaperEditor?.describe.toggle()
        case .exportAgain:
            if session.destination == .yourLibrary, let model = session.yourLibraryModel, let id = model.selection {
                Task { await model.exportAgain(id, in: session) }
            } else {
                Task { await session.exportAgain() }
            }
        case .export, .exportStage: session.show(.export)
        case .shuffleUnlocked: session.shuffleUnlocked()
        case .shuffleOne: session.shuffleSelected()
        case .nextForm: session.wallpaperEditor?.stepForm(1)
        case .previousForm: session.wallpaperEditor?.stepForm(-1)
        case .shuffleWithinMood: session.shuffleWithinMood()
        case .lockTone:
            if session.destination == .image, let image = session.imageModel {
                Task { await image.toggleLock() }
            } else {
                session.toggleLockOnSelection()
            }
        case .splitTone: session.beginSplit()
        case .removeTone:
            if session.destination == .image, let image = session.imageModel {
                Task { await image.dropSelected() }
            } else {
                session.removeSelected()
            }
        case .toggleHandles: session.wallpaperEditor?.handlesVisible.toggle()
        case .whatsMissing: session.toggleWhatsMissing()
        case .newBranch: Task { await session.branchOrSayWhy() }
        case .compareBranches: session.toggleCompare()
        case .toneByTone: session.toggleToneByTone()
        case .pickFromScreen: env.pickColour(session)
        case .iterate: session.show(.iterate)
        case .apply: session.show(.apply)
        case .systemize: session.show(.systemize)
        case .lightPreview:
            if session.stage == .apply { session.toggleApplyMode() } else { session.setSystemizeDark(!session.systemizeDark) }
        case .showSidebar: session.toggleSidebar()
        case .showInspector: session.toggleInspector()
        case .showHistory: session.toggleHistory()
        case .search: session.commandPaletteOpen = true
        case .shortcuts: session.shortcutsSheetOpen = true
        case .koppsaGuide: env.openURL(KoppsaMenus.guideURL)
        case .sendFeedback: env.openURL(KoppsaMenus.feedbackURL)
        case .undo:
            // Audit 1, S11: the place's one history, as the menu and the toolbar use it.
            if let place = session.undoPlace, place.canUndo { place.startUndo() }
        case .redo:
            if let place = session.undoPlace, place.canRedo { place.startRedo() }
        case .roleShuffle: session.roleShuffle()
        case .newToken: session.openNewToken()
        // A51: the screens' own actions, run the same way their keys run them (from the command palette).
        case .pin: session.perform(SystemizeKey.Action.pin)
        case .nextFailure: session.perform(SystemizeKey.Action.nextFailure)
        case .copyHex: session.copy(.hex)
        case .copyLCH: session.copy(.lch)
        case .newSet: if let topic = session.topicModel { Task { await topic.newSet() } }
        case .moreLike: if let topic = session.topicModel { Task { await topic.moreLikeSelected() } }
        case .explain: session.topicModel?.toggleExplain(session: session)
        case .selectTone, .alternatives, .closeSheet, .openPalette, .deleteFromLibrary, .markReady, .openRecent,
             .assignTone, .openTonePicker:
            // Keys of the screens: their views run them (doc 07 7.2, 7.3).
            break
        case .newWindow:
            // K3 (doc 10 10): ⌘N on Wallpapers home is New wallpaper, a Mesh from the open palette.
            if session.destination == .wallpapers, let wallpapers = session.wallpapersModel {
                Task { await wallpapers.newFromOpenPalette(in: session) }
            } else {
                env.newWindow(.window)
            }
        case .newTab: env.newWindow(.tab)
        case .saveVersion: Task { await session.saveVersion() }
        case .addTone: session.addBestTone()
        case .checkForUpdates:
            guard let updates = session.updates else { return }
            Task {
                let result = await updates.checkNow()
                // A newer release opens its sheet; otherwise a toast says what the check found.
                if updates.available != nil, case .available = result {
                    session.updateSheetOpen = true
                } else if let result {
                    session.toastCenter.push(.message(result.text), kind: result == .failed ? .error : .info)
                }
            }
        case .downloadUpdate: session.updates?.download()
        }
    }

    static func systemAction(_ id: CommandID) {
        switch id {
        case .settings: NSApp?.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        case .hide: NSApp?.hide(nil)
        case .hideOthers: NSApp?.hideOtherApplications(nil)
        case .quit: NSApp?.terminate(nil)
        case .close: NSApp?.keyWindow?.performClose(nil)
        case .fullScreen: NSApp?.keyWindow?.toggleFullScreen(nil)
        default: break
        }
    }

    /// I (doc 07 7.1; doc 08 6.3): the system loupe. In the Image door with an image the colour replaces the
    /// selected tone; anywhere else it becomes the Seed colour door's seed.
    static func pickFromScreen(_ session: PaletteSession) {
        // In the Image door with a photo, I is Pick spot: the next click on the photo picks.
        if session.destination == .image, let image = session.imageModel, image.result != nil {
            image.beginPick()
            return
        }
        Task {
            guard let colour = await ImageDoorModel.sample() else { return }
            if session.destination == .image, let image = session.imageModel, image.result != nil {
                await image.pick(colour)
            } else {
                session.pendingSeedColor = colour
                session.destination = .seed
            }
        }
    }

    /// The command palette's other rows.
    static func perform(_ action: CommandPaletteAction, session: PaletteSession, env: CommandEnvironment = .init(),
                        openLibraryPalette: (String) -> Void = { _ in },
                        openCollection: (String) -> Void = { _ in }) {
        switch action {
        case .command(let id): perform(id, session: session, env: env, forwardKeys: false)
        case .useAsSeed(let colour):
            session.pendingSeedColor = colour
            session.destination = .seed
        case .findInLibrary(let text):
            session.pendingLibraryQuery = text
            session.destination = .library
        case .addAsTone(let colour): session.addTone(colour)
        case .openPalette(let id):
            if let uuid = UUID(uuidString: id) { session.destination = .palette(uuid) } else { openLibraryPalette(id) }
        case .openCollection(let id): openCollection(id)
        case .searchTopic(let text):
            session.pendingTopicText = text
            session.destination = .topic
        case .openWallpaper(let id): session.destination = .wallpaper(id)
        case .switchForm(let form):
            guard let editor = session.wallpaperEditor, editor.recipe.form != form else { return }
            editor.switchForm(form)
        }
    }
}

extension PaletteSession {
    /// Find similar in library for the open palette: its name, strip and palette.
    var similarRequest: SimilarRequest? {
        guard let document, let palette else { return nil }
        return SimilarRequest(name: document.name, hex: palette.tones.map { $0.color.mapped(to: .sRGB).hex },
                              palette: palette)
    }

    /// The command palette's Add as tone: the colour as a new tone, one change.
    @discardableResult func addTone(_ colour: OKLCH) -> Bool {
        guard document != nil else { return false }
        return apply(.addSuggestion(Suggestion(kind: .manual, color: colour)))
    }
}

/// The menu bar (screen 71), from KoppsaMenus and the shortcut table.
struct KoppsaCommands: Commands {
    @FocusedValue(\.paletteSession) private var session
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    /// Curator mode, read at launch (the setting is a launch setting).
    var curator: CuratorService?
    /// I1: the update check, for Download update's item.
    var updates: UpdateChecker?

    /// Curator mode's own Palette item (doc 04 10.2), only when it is on.
    static func curatorItems(curatorOn: Bool) -> [String] { curatorOn ? ["Send to curator"] : [] }

    private var env: CommandEnvironment {
        var env = CommandEnvironment(openAbout: { [openWindow] in openWindow(id: AboutCommand.windowID) })
        env.openSettings = { [openSettings] in openSettings() }
        return env
    }

    var body: some Commands {
        // Koppsa
        CommandGroup(replacing: .appInfo) {
            Button("About Koppsa") { openWindow(id: AboutCommand.windowID) }
        }
        CommandGroup(after: .appInfo) {
            ForEach(KoppsaMenus.updateItems(available: updates?.showsPill ?? false), id: \.self) {
                item($0, title: CommandPaletteModel.title(of: $0))
            }
        }
        CommandGroup(replacing: .systemServices) {}
        CommandGroup(replacing: .appVisibility) {
            Button("Hide Koppsa") { NSApp.hide(nil) }.keyboardShortcut("h", modifiers: .command)
            Button("Hide others") { NSApp.hideOtherApplications(nil) }.keyboardShortcut("h", modifiers: [.option, .command])
        }
        // File
        CommandGroup(replacing: .newItem) {
            items(KoppsaMenus.file.items.prefix { $0.command != .saveVersion })
        }
        CommandGroup(replacing: .saveItem) {
            items(KoppsaMenus.file.items.drop { $0.command != .saveVersion })
        }
        CommandGroup(replacing: .importExport) {}
        CommandGroup(replacing: .printItem) {}
        // Edit: Undo and Redo move an open palette through its history and reach text fields otherwise.
        CommandGroup(replacing: .undoRedo) {
            // Audit 1, S11: the focused place's history (the window behind a wallpaper popover included), titled
            // with its action; a text field being edited keeps its own text undo.
            let _ = TextEditingWatch.shared.editing
            let target = CommandRouter.menuSession(session)
            let place = CommandRouter.textHasFocus ? nil : target?.undoPlace
            Button(place?.undoTitle ?? "Undo") { CommandRouter.undo(CommandRouter.menuSession(session)) }
                .keyboardShortcut(CommandID.undo)
                .disabled(target.map { !CommandState(session: $0).isEnabled(.undo) } ?? false)
            Button(place?.redoTitle ?? "Redo") { CommandRouter.redo(CommandRouter.menuSession(session)) }
                .keyboardShortcut(CommandID.redo)
                .disabled(target.map { !CommandState(session: $0).isEnabled(.redo) } ?? false)
        }

        // K5a: Edit's wallpaper items, after the system's Cut, Copy and Paste.
        CommandGroup(after: .pasteboard) {
            Divider()
            items(KoppsaMenus.edit.items[...])
        }
        // View
        CommandGroup(replacing: .toolbar) {}
        CommandGroup(replacing: .sidebar) { items(KoppsaMenus.view.items[...]) }
        // Palette (SwiftUI places it after View).
        CommandMenu("Palette") {
            items(KoppsaMenus.palette.items[...])
            if session.map({ CommandState(session: $0).inWallpapers }) == true {
                Divider()
                Text(KoppsaMenus.paletteNote)
            }
            if let curator, curator.isOn {
                Divider()
                ForEach(Self.curatorItems(curatorOn: true), id: \.self) { title in
                    Button(title) { session?.sendToCurator(curator) }
                        .disabled(session?.document == nil)
                }
            }
        }
        // Help
        CommandGroup(replacing: .help) { items(KoppsaMenus.help.items.filter { $0.command != nil }[...]) }
    }

    @ViewBuilder private func items(_ list: ArraySlice<KoppsaMenus.Item>) -> some View {
        let inWallpapers = session.map { CommandState(session: $0).inWallpapers } ?? false
        ForEach(Array(list.enumerated()), id: \.offset) { n, it in
            if it.command.map({ KoppsaMenus.visible($0, inWallpapers: inWallpapers) }) ?? true {
                if it.dividerAbove, n > 0 { Divider() }
                if let id = it.command { item(id, title: it.title) }
            }
        }
    }

    @ViewBuilder private func item(_ id: CommandID, title: String? = nil) -> some View {
        let title = title ?? KoppsaMenus.title(of: id) ?? id.rawValue
        let enabled = session.map { CommandState(session: $0).isEnabled(id) } ?? Self.enabledWithoutWindow(id)
        switch id {
        case .openRecent:
            Menu(title) {
                ForEach(session?.recentPalettes ?? []) { p in
                    Button(p.name) { session?.destination = .palette(p.id) }
                }
            }
            .disabled(!enabled)
            .help(unavailableReason(id) ?? "")
        case .showSidebar, .showInspector, .showHistory, .toneByTone:
            Toggle(title, isOn: Binding(get: { isOn(id) }, set: { _ in run(id) }))
                .keyboardShortcut(id)
                .disabled(!enabled)
                .help(unavailableReason(id) ?? "")
        case .fullScreen:
            Button(KoppsaMenus.fullScreenTitle(isFullScreen: session?.isFullScreen
                    ?? NSApp?.keyWindow?.styleMask.contains(.fullScreen) ?? false)) { run(id) }
                .keyboardShortcut(id)
                .disabled(!enabled)
        case .toggleHandles:
            Button(session?.wallpaperEditor?.handlesVisible == true ? "Hide handles" : title) { run(id) }
                .keyboardShortcut(id)
                .disabled(!enabled)
                .help(unavailableReason(id) ?? "")
        default:
            // K5a: every item that is off says why; a key another command shares stays with the one that works.
            Button(title) { run(id) }
                .keyboardShortcut(enabled || !Shortcuts.sharesKey(id) ? id : nil)
                .disabled(!enabled)
                .help(unavailableReason(id) ?? "")
        }
    }

    private func unavailableReason(_ id: CommandID) -> String? {
        guard let session else { return Self.enabledWithoutWindow(id) ? nil : "Open a Koppsa window first" }
        return CommandState(session: session).reason(id)
    }

    private func isOn(_ id: CommandID) -> Bool {
        switch id {
        case .showSidebar: session?.sidebarVisible ?? false
        case .showInspector: session?.inspectorVisible ?? false
        case .showHistory: session?.historyOpen ?? false
        case .toneByTone: session?.showsToneAlternatives ?? false
        default: false
        }
    }

    private func run(_ id: CommandID) {
        if let session {
            CommandRouter.perform(id, session: session, env: env)
        } else {
            switch id {
            case .koppsaGuide: env.openURL(KoppsaMenus.guideURL)
            case .sendFeedback: env.openURL(KoppsaMenus.feedbackURL)
            case .close: NSApp.keyWindow?.performClose(nil)
            case .fullScreen: NSApp.keyWindow?.toggleFullScreen(nil)
            case .newWindow: env.newWindow(.window)
            case .newTab: env.newWindow(.tab)
            default: break
            }
        }
    }

    /// With no Koppsa window in front (Settings or About is), only the items that need none.
    static func enabledWithoutWindow(_ id: CommandID) -> Bool {
        [.koppsaGuide, .sendFeedback, .close, .fullScreen, .newWindow, .newTab].contains(id)
    }
}

extension FocusedValues {
    /// The front window's session, for the menu commands.
    @Entry var paletteSession: PaletteSession?
}

extension KoppsaMenus {
    /// Audit 2, I60: the Image door's selected tone, which L, Delete and ⌘C act on there.
    @MainActor static func imageTone(_ session: PaletteSession) -> ImageToneDetail? {
        session.destination == .image ? session.imageModel?.detail : nil
    }
}

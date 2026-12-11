import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import Testing
@testable import Koppsa

/// H15b: the appearance default, the menu bar (screen 71), the shared shortcut table and its sheet (screen 37), and the
/// command palette (screen 24).
@MainActor @Suite(.serialized) struct CommandTests {
    typealias F = OpenPaletteTests
    typealias K = KeyCombo

    // MARK: a) Appearance

    @Test func appearanceFollowsTheMacUnlessAChoiceWasSaved() throws {
        let d = try SettingsTests.defaults()
        #expect(AppSettings(defaults: d).appearance == .system)
        AppSettings(defaults: d).appearance = .dark
        #expect(AppSettings(defaults: d).appearance == .dark)
        AppSettings(defaults: d).appearance = .light
        #expect(AppSettings(defaults: d).appearance == .light)
        d.set("purple", forKey: AppSettings.Key.appearance)
        #expect(AppSettings(defaults: d).appearance == .system)
    }

    // MARK: b) The shortcut table

    /// Doc 07 section 7, row by row: the keys and the context they work in.
    static let docSeven: [(KeyCombo, ShortcutContext)] = [
        (K("k", .command), .anywhere), (K("/", .command), .anywhere), (K(",", .command), .anywhere),
        (K("z", .command), .anywhere), (K("z", [.shift, .command]), .anywhere), (K("y", .command), .anywhere),
        (K("s", .command), .anywhere), (K("n", .command), .anywhere), (K("t", .command), .anywhere),
        (K("d", .command), .anywhere), (K("w", .command), .anywhere),
        (K("t", [.option, .command]), .anywhere), (K("l", [.option, .command]), .anywhere),
        (K("i", [.option, .command]), .anywhere), (K("s", [.option, .command]), .anywhere),
        (K("r", [.option, .command]), .anywhere), (K("i"), .anywhere),
        (K("1", .command), .anywhere), (K("2", .command), .anywhere), (K("3", .command), .anywhere),
        (K("4", .command), .anywhere), (K("e", [.shift, .command]), .anywhere),
        (K("s", [.control, .command]), .anywhere), (K("0", [.option, .command]), .anywhere),
        (K("f", [.control, .command]), .anywhere), (K(.escape), .anywhere),
        // 7.2 Iterate
        (K(.space), .anywhere), (K(.space, .shift), .anywhere), (K(.space, .option), .anywhere),
        (K(.digits), .iterate), (K(.leftRight), .iterate), (K("l"), .anywhere), (K("w"), .anywhere),
        (K("b"), .anywhere), (K("=", .command), .anywhere), (K(.delete), .anywhere), (K("c", .command), .iterate),
        (K("c", [.option, .command]), .iterate),
        // 7.3
        (K("r"), .topic), (K("r", .shift), .topic), (K("e"), .topic), (K("r", .shift), .apply), (K("d"), .anywhere),
        (K("p"), .systemize), (K("f"), .systemize), (K(.returnKey), .libraries), (K(.delete, .command), .libraries),
        (K(.returnKey, .command), .curator),
        // K3 (doc 10 10): Wallpapers anywhere, the editor's forms.
        (K("w", [.option, .command]), .anywhere), (K("]", .command), .wallpaper), (K("[", .command), .wallpaper),
        // K3b: doc 10 5.5's H, 1 to 9 and Return in the wallpaper editor.
        (K("h"), .wallpaper), (K(.digits), .wallpaper), (K(.returnKey), .wallpaper),
        // K4b: ⌘E exports the open wallpaper (doc 10 5.2).
        (K("e", .command), .wallpaper),
        // K5a (doc 06 6.7, doc 10 5.5): ⌘N on home, Space, ⇧Space, Tab, ⇧Tab, the arrows (⇧ 10 pt), ⌫, ⇧⌘E, ⌘D and
        // ⌘⌫ on home.
        (K("n", .command), .wallpaper), (K(.space), .wallpaper), (K(.space, .shift), .wallpaper), (K(.tab), .wallpaper),
        (K(.tab, .shift), .wallpaper), (K(.arrows), .wallpaper), (K(.arrows, .shift), .wallpaper),
        (K(.delete), .wallpaper), (K("e", [.shift, .command]), .wallpaper), (K("d", .command), .wallpaper),
        (K(.delete, .command), .wallpaper),
        // K6 (doc 10 5.6): ⌘J, Describe it.
        (K("j", .command), .wallpaper),
    ]

    @Test func everyDocSevenShortcutIsBoundExactlyOnce() {
        for (keys, context) in Self.docSeven {
            let matches = Shortcuts.table.filter { $0.keys == keys && $0.context == context }
            #expect(matches.count == 1, "\(keys.display) in \(context)")
        }
        #expect(Shortcuts.table.count == Self.docSeven.count)
        // Menu-bound commands sit in exactly one menu item, which shows the table's keys.
        let items = KoppsaMenus.menus.flatMap(\.items).compactMap(\.command)
        for s in Shortcuts.table where s.binding == .menu {
            #expect(items.filter { $0 == s.command }.count == 1, "\(s.command)")
        }
        for id in items {
            let s = Shortcuts.entry(id)
            if let s { #expect(s.binding == .menu, "\(id) is in a menu but bound elsewhere") }
        }
    }

    @Test func noTwoCommandsShareAShortcutInOneContextAndHideIsNeverUsed() {
        let t = Shortcuts.table
        for (i, a) in t.enumerated() {
            for b in t[(i + 1)...] where a.keys == b.keys {
                // K5a: a wallpaper command may share an anywhere command's key when it comes through that command's
                // menu item (⌘N, ⇧⌘E) or takes it over while Wallpapers is open (Space, ⇧Space, ⌫, ⌘D).
                let linked = a.binding == .through(b.command) || b.binding == .through(a.command)
                    || a.over == b.command || b.over == a.command
                #expect(linked || (a.context != b.context && a.context != .anywhere && b.context != .anywhere),
                        "\(a.command) and \(b.command) share \(a.keys.display)")
            }
        }
        // Each one taken over is a menu item the wallpaper context turns off (with its reason) and that gives up its
        // key there.
        for (over, by) in Shortcuts.overridden {
            #expect(Shortcuts.entry(over)?.binding == .menu && Shortcuts.entry(by)?.context == .wallpaper, "\(over)")
            #expect(Shortcuts.sharesKey(over) && Shortcuts.sharesKey(by))
            #expect(CommandState.paletteOnly.contains(over), "\(over) is off in Wallpapers")
        }
        #expect(!t.contains { $0.keys == K("h", .command) || $0.keys == K("h", [.option, .command]) })
        #expect(Set(t.map(\.command)).count == t.count)
    }

    @Test func keysDisplayAsDrawn() {
        #expect(K("t", [.option, .command]).display == "⌥⌘T")
        #expect(K("s", [.control, .command]).display == "⌃⌘S")
        #expect(K(.space, .shift).display == "⇧Space")
        #expect(K(.digits).display == "1 … 9" && K(.leftRight).display == "← →" && K(.escape).display == "esc")
        #expect(K(.delete, .command).display == "⌘⌫" && K(.returnKey).display == "↵")
        #expect(K("s", [.control, .command]).glyphs == ["⌃"] && K("s", [.control, .command]).icons == [.command])
        #expect(K("e", [.shift, .command]).icons == [.arrowBigUp, .command])
        #expect(K("l").matches(characters: "l", modifiers: []) && K("l").matches(characters: "L", modifiers: []))
        #expect(!K("l").matches(characters: "l", modifiers: .command))
        #expect(K(.space, .option).matches(characters: " ", modifiers: .option))
        #expect(K(.digits).digit(characters: "7", modifiers: []) == 7 && K(.digits).digit(characters: "0", modifiers: []) == nil)
        // The handlers read the table.
        #expect(IterateKey.action(characters: " ", modifiers: [.shift]) == .shuffleOne)
        #expect(IterateKey.action(characters: "4", modifiers: []) == .select(4))
        #expect(ApplyKey.action(characters: "R", modifiers: .shift) == .roleShuffle)
        #expect(SystemizeKey.action(characters: "p", modifiers: []) == .pin)
        #expect(TopicKey.action(characters: "r", modifiers: .shift) == .moreLike)
        #expect(TopicKey.action(characters: "e", modifiers: []) == .explain)
    }

    // MARK: c) The sheet

    @Test func theSheetIsTheTable() {
        let sheet = ShortcutSheet.columns.flatMap { $0 }.flatMap(\.rows)
        let commands = sheet.flatMap(\.commands)
        #expect(commands == Shortcuts.table.filter(\.inSheet).map(\.command))
        #expect(Set(commands).count == commands.count)
        for row in sheet { #expect(row.keys == row.commands.map { Shortcuts.entry($0)!.keys }) }
        #expect(ShortcutSheet.columns.map { $0.map(\.title) }
                == [["Anywhere", "Libraries"], ["Doors", "Stages"], ["Iterate"], ["Topic", "Apply and Systemize", "Window"],
                    ["Wallpapers"]])
        #expect(sheet.first?.title == "Search or run a command" && sheet.last?.title == "Describe it")
        let undo = sheet.first { $0.title == "Undo, redo" }
        #expect(undo?.keys == [K("z", .command), K("z", [.shift, .command])])
        // Curator mode's ⌘↵ stays off the sheet (curator mode is hidden); K5a puts the wallpaper keys on it, and 37
        // draws Elements with Tab alone and no Delete row.
        #expect(Shortcuts.table.filter { !$0.inSheet }.map(\.command) == [.markReady, .previousElement, .deleteWallpaper])
        // Find a shortcut: by title or by key.
        #expect(ShortcutSheet.filter("history").flatMap { $0 }.flatMap(\.rows).map(\.title) == ["History"])
        #expect(ShortcutSheet.filter("⌥⌘T").flatMap { $0 }.flatMap(\.rows).map(\.title) == ["Topic"])
        #expect(ShortcutSheet.filter("").flatMap { $0 }.flatMap(\.rows).count == sheet.count)
    }

    // MARK: d) Enabled exactly when the action can run

    @Test func menuItemsAreEnabledOnlyWhenTheirActionCanRun() async throws {
        let empty = CommandState(session: PaletteSession())
        for id in [CommandID.shuffleUnlocked, .shuffleOne, .lockTone, .splitTone, .removeTone, .whatsMissing,
                   .newBranch, .compareBranches, .iterate, .apply, .lightPreview, .showHistory, .duplicate,
                   .exportAgain, .export] {
            #expect(!empty.isEnabled(id), "\(id) without a palette")
        }
        for id in [CommandID.topic, .image, .seed, .harmony, .library, .pickFromScreen, .showSidebar, .showInspector,
                   .close, .search, .shortcuts, .settings, .koppsaGuide, .sendFeedback, .newWindow, .newTab] {
            #expect(empty.isEnabled(id), "\(id) without a palette")
        }
        // Save version, Find similar: no palette. Check for updates and Download update: no update checker in a
        // session made without the app (UpdateCheckTests covers them with one).
        for id in [CommandID.saveVersion, .checkForUpdates, .downloadUpdate, .addTone, .findSimilar] {
            #expect(!empty.isEnabled(id), "\(id) needs a palette or the app’s update check")
        }

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tones = session.shown.tones
        var s = CommandState(session: session)
        #expect(s.isEnabled(.shuffleUnlocked) && s.isEnabled(.whatsMissing))
        // A fresh palette has no change to branch from yet; the reason says so (D2).
        #expect(!s.isEnabled(.newBranch) && session.branchUnavailableReason != nil)
        #expect(!s.isEnabled(.splitTone) && !s.isEnabled(.removeTone) && !s.isEnabled(.lockTone) && !s.isEnabled(.shuffleOne))
        #expect(!s.isEnabled(.compareBranches) && !s.isEnabled(.lightPreview) && s.isEnabled(.apply))

        let unlocked = try #require(tones.first { !$0.locked })
        session.select(unlocked.id)
        s = CommandState(session: session)
        #expect(s.isEnabled(.splitTone) && s.isEnabled(.removeTone) && s.isEnabled(.lockTone) && s.isEnabled(.shuffleOne))

        let other = try #require(tones.first { $0.id != unlocked.id })
        session.select(other.id, adding: true)
        s = CommandState(session: session)
        #expect(!s.isEnabled(.splitTone) && s.isEnabled(.removeTone))

        let locked = try #require(tones.first { $0.locked })
        session.select(locked.id)
        #expect(!CommandState(session: session).isEnabled(.splitTone))

        // Light preview belongs to Apply and Systemize.
        #expect(session.show(.apply))
        #expect(CommandState(session: session).isEnabled(.lightPreview))
        #expect(!CommandState(session: session).isEnabled(.shuffleUnlocked))
        #expect(session.show(.iterate))

        // Running a menu command calls the session's own action.
        session.clearSelection()
        #expect(!session.whatsMissingOpen)
        CommandRouter.perform(.whatsMissing, session: session)
        #expect(session.whatsMissingOpen)
        CommandRouter.perform(.apply, session: session)
        #expect(session.stage == .apply)
        let dark = session.applyDark
        CommandRouter.perform(.lightPreview, session: session)
        #expect(session.applyDark != dark)
    }

    @Test func theMenusAreTheDrawnOnes() {
        #expect(KoppsaMenus.menus.map(\.title) == ["Koppsa", "File", "Edit", "Palette", "View", "Help"])
        let titles = KoppsaMenus.menus.map { $0.items.map(\.title) }
        #expect(titles[0] == ["About Koppsa", "Check for updates…", "Settings…", "Hide Koppsa", "Hide others", "Quit Koppsa"])
        // Screen 71b: New wallpaper from this palette after New from harmony.
        #expect(titles[1] == ["New from topic", "New from image…", "New from seed colour", "New from harmony",
                              "New wallpaper from this palette", "New window", "New tab", "Open recent", "Save version",
                              "Duplicate",
                              "Export again", "Export…", "Export wallpaper…", "Set as desktop picture", "Close"])
        // K5a: Edit's wallpaper items (after the system's Undo, Redo, Cut, Copy and Paste).
        #expect(titles[2] == ["Rename wallpaper", "Duplicate wallpaper", "Delete wallpaper"])
        #expect(titles[3] == ["Shuffle unlocked tones", "Shuffle one tone", "Shuffle within mood", "Lock tone", "Split tone",
                              "Add tone", "Remove tone", "What’s missing", "New branch", "Compare branches",
                              "Pick from screen", "Find similar in library", "New token…", "Make a wallpaper"])
        #expect(titles[4] == ["Iterate", "Apply", "Systemize", "Export", "Wallpapers", "Show handles",
                              "Next form", "Previous form", "Describe it", "Light preview", "Show sidebar", "Show inspector", "Show history",
                              "Enter full screen"])
        #expect(titles[5] == ["Search", "Keyboard shortcuts", "Koppsa guide", "Send feedback"])
        #expect(KoppsaMenus.guideURL.absoluteString == "https://koppsa.com/guide")
        #expect(KoppsaMenus.feedbackURL.absoluteString == "https://koppsa.com/feedback")
        let all = titles.flatMap { $0 }
        for t in all { #expect(!t.lowercased().contains("github") && !t.lowercased().contains("oklch")) }
    }

    // MARK: e) Command palette

    static func sources(hasPalette: Bool = true) -> CommandPaletteSources {
        CommandPaletteSources(
            actions: [
                .init(command: .shuffleUnlocked, detail: "4 unlocked"), .init(command: .shuffleOne),
                .init(command: .roleShuffle), .init(command: .shuffleWithinMood), .init(command: .whatsMissing),
                .init(command: .showSidebar),
            ],
            yourPalettes: [.init(id: "own-1", title: "Shuffle board", detail: "Your library", hex: ["#ffffff"]),
                           .init(id: "own-2", title: "Fuji dawn", detail: "Your library", hex: ["#efeeff"])],
            libraryPalettes: [.init(id: "lib-1", title: "Saffron market", detail: "Library · Material", hex: ["#fbf3e2"]),
                              .init(id: "lib-2", title: "Still water", detail: "Library · Lakes", hex: ["#eaeff5"]),
                              .init(id: "lib-3", title: "Réunion shuffle", detail: "Library · Islands", hex: ["#000000"])],
            collections: [.init(id: "editorial:slow", title: "Slow mornings", detail: "Library · 12 palettes"),
                          .init(id: "facet:material:wool", title: "Wool", detail: "Library · Material")],
            hasPalette: hasPalette)
    }

    @Test func aColourOffersTheThreeColourActions() {
        let m = CommandPaletteModel(sources: Self.sources())
        m.query = "#1f40b6"
        #expect(m.items.map(\.title) == ["Use as seed", "Find in library", "Add as tone"])
        #expect(m.items.allSatisfy { $0.group == .actions })
        m.query = "#fff"
        #expect(m.items.count == 3)
        m.query = "oklch(43% 0.19 266)"
        #expect(m.items.map(\.title) == ["Use as seed", "Find in library", "Add as tone"])
        if case .useAsSeed(let c) = m.items[0].action { #expect(abs(c.L - 0.43) < 1e-9 && abs(c.h - 266) < 1e-9) } else {
            Issue.record("Use as seed carries the colour")
        }
        // Add as tone only with an open palette.
        let none = CommandPaletteModel(sources: Self.sources(hasPalette: false))
        none.query = "#1f40b6"
        #expect(none.items.map(\.title) == ["Use as seed", "Find in library"])
    }

    @Test func aWordFindsActionsPalettesCollectionsAndTheTopic() {
        let m = CommandPaletteModel(sources: Self.sources())
        m.query = "shuf"
        #expect(m.items.map(\.title) == ["Shuffle unlocked tones", "Shuffle one tone", "Shuffle roles in Apply",
                                         "Shuffle within this mood", "Shuffle board", "Réunion shuffle",
                                         "Search topic “shuf”"])
        #expect(m.items.map(\.group) == [.actions, .actions, .actions, .actions, .palettes, .palettes, .topic])
        #expect(m.items[0].detail == "4 unlocked" && m.items[0].keys == K(.space))
        #expect(m.items[0].highlight == 0..<4)
        #expect(m.resultLine == "7 results")

        // Case and accents fold; prefix before word before contains; ties keep their source order.
        m.query = "REUNION"
        #expect(m.items.map(\.title) == ["Réunion shuffle", "Search topic “REUNION”"])
        m.query = "water"
        #expect(m.items.first?.title == "Still water" && m.items.first?.detail == "Library · Lakes")
        m.query = "ill"
        #expect(m.items.map(\.title) == ["Still water", "Search topic “ill”"])
        m.query = "s"
        let s = m.items.filter { $0.group == .actions }.map(\.title)
        #expect(s == ["Shuffle unlocked tones", "Shuffle one tone", "Shuffle roles in Apply", "Shuffle within this mood",
                      "Show sidebar", "What’s missing"])
        m.query = "wool"
        #expect(m.items.map(\.group) == [.collections, .topic])
        #expect(CommandPaletteModel.rank("Shuffle one tone", "shuf") == 0)
        #expect(CommandPaletteModel.rank("Still water", "wat") == 1)
        #expect(CommandPaletteModel.rank("Still water", "ill") == 2)
        #expect(CommandPaletteModel.rank("Still water", "xyz") == nil)
        #expect(CommandPaletteModel.groupTitles == ["Actions", "Palettes", "Collections", "Topic"])
    }

    @Test func arrowsMoveAndReturnRunsTheSelectedOne() {
        let m = CommandPaletteModel(sources: Self.sources())
        var ran: [CommandPaletteAction] = []
        m.perform = { ran.append($0) }
        m.isOpen = true
        m.query = "shuf"
        #expect(m.selection == 0)
        m.move(-1)
        #expect(m.selection == 0)
        m.move(1)
        m.move(1)
        #expect(m.selection == 2)
        m.move(10)
        #expect(m.selection == 6)
        m.run()
        #expect(ran == [.searchTopic("shuf")] && !m.isOpen)

        m.isOpen = true
        m.query = "shuffle one"
        #expect(m.selection == 0)
        m.run(keepOpen: true)
        #expect(ran.last == .command(.shuffleOne) && m.isOpen)
        m.close()
        #expect(!m.isOpen && m.query.isEmpty)
    }

    @Test func runningPaletteActionsReachesTheSession() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let count = session.shown.tones.count
        let colour = OKLCH(L: 0.5, C: 0.1, h: 30)
        CommandRouter.perform(.addAsTone(colour), session: session)
        #expect(session.shown.tones.count == count + 1)
        #expect(session.shown.tones.contains { abs($0.color.L - 0.5) < 1e-9 && abs($0.color.h - 30) < 1e-9 })

        CommandRouter.perform(.searchTopic("misty harbour"), session: session)
        #expect(session.destination == .topic && session.pendingTopicText == "misty harbour")
        CommandRouter.perform(.useAsSeed(colour), session: session)
        #expect(session.destination == .seed && session.pendingSeedColor == colour)
        CommandRouter.perform(.findInLibrary("#1f40b6"), session: session)
        #expect(session.destination == .library && session.pendingLibraryQuery == "#1f40b6")
        CommandRouter.perform(.openPalette(f.id.uuidString), session: session)
        #expect(session.destination == .palette(f.id))
    }
}

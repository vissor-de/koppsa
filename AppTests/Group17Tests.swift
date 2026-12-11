import AppKit
import Foundation
import KoppsaStore
import Testing
@testable import Koppsa

/// Group 17 of the interaction audit: the shell (A16, A21, A24, A29, A51, A62, A63, A64, A68, A74, A85, A87).
/// Logic, offscreen and source tests only: no window is made.
@MainActor @Suite(.serialized) struct Group17Tests {
    typealias F = OpenPaletteTests
    typealias S = KMetrics.Shell

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: A21 the title bar container leaves the toolbar's buttons free

    @Test func a21TheTitleBarContainerEndsBeforeTheToolbarButtons() throws {
        let window = NSSize(width: 1200, height: 760)
        let full = NSRect(x: 0, y: 704, width: 1200, height: 56)
        let frame = WindowChrome.titlebarContainerFrame(current: full, windowSize: window, tabBarShown: false)
        #expect(frame.minY == window.height - S.toolbarHeight && frame.height == S.toolbarHeight)
        // The lights (first at 20, three 12 px lights 8 apart) are inside it.
        let lightsEnd = S.toolbarLeading + 3 * S.trafficLight + 2 * S.trafficLightGap
        #expect(frame.maxX >= lightsEnd)
        // The toolbar's first button (the sidebar toggle) starts where it ends: nothing of it is covered, nor
        // anything to its right (stage switcher, undo, redo, history, search, inspector).
        #expect(frame.maxX <= WindowChrome.toolbarButtonsMinX)
        #expect(WindowChrome.toolbarButtonsMinX == lightsEnd + S.toolbarLeftGap)
        // Before the fix the container spanned the row: it covered every button.
        #expect(full.maxX > WindowChrome.toolbarButtonsMinX)
        // With the tab bar showing (it lives in the container) the container keeps the window's width.
        let tabs = WindowChrome.titlebarContainerFrame(current: frame, windowSize: window, tabBarShown: true)
        #expect(tabs.width == window.width)
        let chrome = try Self.source("App/Shell/WindowChrome.swift")
        #expect(chrome.contains("let frame = WindowChrome.titlebarContainerFrame(current: container.frame"))
    }

    // MARK: A16 a palette that cannot be read says so

    @Test func a16AnUnreadablePaletteShowsAMessage() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let file = f.root.appendingPathComponent("Palettes/\(f.id.uuidString)/palette.json")
        #expect(FileManager.default.fileExists(atPath: file.path))
        try Data("not a palette".utf8).write(to: file)
        let session = PaletteSession()
        session.attach(f.environment)
        session.destination = .palette(f.id)
        await session.settled()
        #expect(session.document == nil)
        #expect(session.destination == .palette(f.id))
        #expect(session.openFailed == f.id)
        #expect(MainArea.openFailedText.title == "This palette couldn’t be opened")
        // Leaving clears it.
        session.destination = .start
        await session.settled()
        #expect(session.openFailed == nil)
        let main = try Self.source("App/Shell/MainArea.swift")
        #expect(main.contains("case .palette(let id) where session.document == nil && session.openFailed == id:"))
    }

    // MARK: A24 the toolbar's name renames the palette

    @Test func a24TheToolbarNameRenamesThePalette() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let before = try #require(session.document?.name)
        #expect(await ToolbarPaletteName.rename(session, to: before) == nil)
        #expect(await ToolbarPaletteName.rename(session, to: "Harbour at dusk") == nil)
        #expect(session.document?.name == "Harbour at dusk")
        #expect(try await f.store.load(f.id).name == "Harbour at dusk")
        // A refused name says why, and the old one stays.
        let refused = await ToolbarPaletteName.rename(session, to: String(repeating: "x", count: 41))
        #expect(refused != nil)
        #expect(session.document?.name == "Harbour at dusk")
        let toolbar = try Self.source("App/Shell/ToolbarView.swift")
        #expect(toolbar.contains("YourLibraryRenameField(text: $draft, style: KType.buttonPrimary"))
        #expect(toolbar.contains("cancel: { renaming = false }, end: { commit(closing: true) })"))
        #expect(toolbar.contains("session.toastCenter.push(.message(error), kind: .error)"))
        #expect(toolbar.contains(".help(Self.renameHelp(session.document?.name))"))
    }

    // MARK: A29 History's on-state shows

    @Test func a29HistoryOnHasAFill() throws {
        for scheme in [KInteraction.Scheme.dark, .light] {
            #expect(KInteraction.iconPlainFill(.rest, scheme: scheme) == nil)
            let on = try #require(KInteraction.iconPlainFill(.rest, scheme: scheme, on: true))
            #expect(on == KInteraction.iconPlainFill(.hover, scheme: scheme))
            #expect(KInteraction.iconPlainFill(.hover, scheme: scheme, on: true)
                    == KInteraction.iconPlainFill(.pressed, scheme: scheme))
            #expect(KInteraction.iconPlainFill(.rest, scheme: scheme, enabled: false, on: true) == nil)
        }
        let toolbar = try Self.source("App/Shell/ToolbarView.swift")
        #expect(toolbar.contains("KIconButton(icon: .history, label: \"History\", isOn: session.historyOpen)"))
    }

    // MARK: A51 the command palette offers the screens' actions

    @Test func a51TheScreensActionsAreInTheCommandPalette() async throws {
        for id in [CommandID.newSet, .moreLike, .explain, .copyHex, .copyLCH, .pin, .nextFailure, .toneByTone] {
            #expect(CommandPaletteModel.actionOrder.contains(id), "\(id)")
        }
        #expect(Set(CommandPaletteModel.actionOrder).count == CommandPaletteModel.actionOrder.count)
        #expect(CommandPaletteModel.title(of: .nextFailure) == "Next failing token")
        #expect(CommandPaletteModel.title(of: .copyHex) == "Copy hex")

        // Iterate: Copy hex with a tone selected, copied through the router.
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let pasteboard = NSPasteboard.withUniqueName()
        session.pasteboard = pasteboard
        #expect(!CommandPaletteSources(session: session).actions.contains { $0.command == .copyHex })
        let tone = try #require(session.shown.tones.first)
        session.selection = [tone.id]
        #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .copyHex })
        CommandRouter.perform(CommandPaletteAction.command(.copyHex), session: session)
        #expect(pasteboard.string(forType: .string)?.hasPrefix("#") == true)

        // Systemize: Next failing token and Pin are offered and run.
        session.show(.systemize)
        let actions = CommandPaletteSources(session: session).actions.map(\.command)
        #expect(actions.contains(.pin) && actions.contains(.nextFailure))
        CommandRouter.perform(CommandPaletteAction.command(.nextFailure), session: session)
        #expect(session.systemizeSelection != nil || session.systemizeFailures.isEmpty)

        // Topic: New set and Explain once there are proposals.
        let t = try await TopicTests.fixture()
        defer { t.cleanUp() }
        let topic = TopicModel(service: TopicTests.service(t), defaults: t.defaults)
        let door = PaletteSession(destination: .topic)
        door.topicModel = topic
        #expect(!CommandState(session: door).isEnabled(.explain))
        await topic.run("calm mount fuji at dawn")
        #expect(CommandState(session: door).isEnabled(.newSet) && CommandState(session: door).isEnabled(.explain))
        CommandRouter.perform(CommandPaletteAction.command(.explain), session: door)
        #expect(topic.explaining && door.inspectorVisible)
    }

    // MARK: A62 View's full screen item says what it will do

    @Test func a62FullScreenTitleFollowsTheWindow() throws {
        #expect(KoppsaMenus.fullScreenTitle(isFullScreen: false) == "Enter full screen")
        #expect(KoppsaMenus.fullScreenTitle(isFullScreen: true) == "Exit full screen")
        let menus = try Self.source("App/Commands/KoppsaMenus.swift")
        #expect(menus.contains("Button(KoppsaMenus.fullScreenTitle(isFullScreen: session?.isFullScreen"))
        let chrome = try Self.source("App/Shell/WindowChrome.swift")
        #expect(chrome.contains("self.session?.isFullScreen = window.styleMask.contains(.fullScreen)"))
        #expect(chrome.contains("NSWindow.didEnterFullScreenNotification"))
    }

    // MARK: A63 View has no Tone by tone

    @Test func a63ViewIsAsDrawn() {
        // K5a adds Wallpapers and its editor's items after the stages; Light preview sits with the sidebar (71, 71b).
        #expect(KoppsaMenus.view.items.map(\.title) == [
            "Iterate", "Apply", "Systemize", "Export", "Wallpapers", "Show handles", "Next form",
            "Previous form", "Describe it", "Light preview", "Show sidebar", "Show inspector", "Show history", "Enter full screen",
        ])
        #expect(!KoppsaMenus.view.items.map(\.title).contains("Tone by tone"))
    }

    // MARK: A64, A68 menu order and no repeated system items

    static func bar(_ menus: [(String, [NSMenuItem])]) -> NSMenu {
        let bar = NSMenu(title: "Main")
        for (title, items) in menus {
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            top.submenu = menu
            bar.addItem(top)
        }
        return bar
    }

    static func koppsa(_ title: String) -> NSMenuItem {
        NSMenuItem(title: title, action: #selector(NSObject.copy), keyEquivalent: "")
    }

    static func system(_ title: String, _ selector: String) -> NSMenuItem {
        NSMenuItem(title: title, action: NSSelectorFromString(selector), keyEquivalent: "")
    }

    @Test func a64AndA68TheMenuBarIsTidied() {
        // As SwiftUI and AppKit build it: Palette after View, the system's Enter Full Screen and Close beside
        // Koppsa's, Show Tab Bar twice.
        let bar = Self.bar([
            ("Koppsa", [Self.koppsa("About Koppsa")]),
            ("File", [Self.koppsa("New window"), .separator(), Self.koppsa("Close"), Self.system("Close", "performClose:")]),
            ("Edit", [Self.koppsa("Undo")]),
            ("View", [Self.koppsa("Iterate"), .separator(), Self.koppsa("Enter full screen"), .separator(),
                      Self.system("Show Tab Bar", "toggleTabBar:"), Self.system("Enter Full Screen", "toggleFullScreen:")]),
            ("Palette", [Self.koppsa("Shuffle unlocked tones")]),
            ("Window", [Self.system("Show Tab Bar", "toggleTabBar:"), Self.system("Show All Tabs", "toggleTabOverview:")]),
            ("Help", [Self.koppsa("Keyboard shortcuts")]),
        ])
        #expect(MenuBarTidy.tidy(bar))
        #expect(bar.items.map(\.title) == ["Koppsa", "File", "Edit", "Palette", "View", "Window", "Help"])
        func titles(_ m: String) -> [String] {
            bar.items.first { $0.title == m }?.submenu?.items.map { $0.isSeparatorItem ? "—" : $0.title } ?? []
        }
        #expect(titles("File") == ["New window", "—", "Close"])
        #expect(titles("View") == ["Iterate", "—", "Enter full screen", "—", "Show Tab Bar"])
        #expect(titles("Window") == ["Show All Tabs"])
        // A second pass changes nothing (the live tidy runs after every addition).
        #expect(!MenuBarTidy.tidy(bar))
        #expect(MenuBarTidy.key("Exit Full Screen") == MenuBarTidy.key("Enter full screen"))
        #expect(MenuBarTidy.key("Export…") == "export")
        let app = try? Self.source("App/KoppsaApp.swift")
        #expect(app?.contains("MenuBarTidy.install()") == true)
    }

    // MARK: A74 a single key forwarded to a text field types as typed

    static func key(_ characters: String, ignoring: String, flags: NSEvent.ModifierFlags = [], code: UInt16) -> NSEvent? {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                         context: nil, characters: characters, charactersIgnoringModifiers: ignoring,
                         isARepeat: false, keyCode: code)
    }

    @Test func a74AForwardedKeyKeepsCapsLock() throws {
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 20))
        // Caps Lock on: "L" as typed, not the table's "l".
        let capital = try #require(Self.key("L", ignoring: "l", flags: .capsLock, code: 37))
        #expect(CommandRouter.forward(capital, to: text))
        let space = try #require(Self.key(" ", ignoring: " ", code: 49))
        #expect(CommandRouter.forward(space, to: text))
        let plain = try #require(Self.key("w", ignoring: "w", code: 13))
        #expect(CommandRouter.forward(plain, to: text))
        #expect(text.string == "L w")
        // A key with ⌘ is a command, never typed.
        let command = try #require(Self.key("l", ignoring: "l", flags: .command, code: 37))
        #expect(!CommandRouter.forward(command, to: text))
        #expect(text.string == "L w")
        let menus = try Self.source("App/Commands/KoppsaMenus.swift")
        #expect(menus.contains("text.interpretKeyEvents([event])"))
        #expect(!menus.contains("c.uppercased()"))
    }

    // MARK: A85 the tab bar's + is answered in the window's chain

    @Test func a85TheNewTabResponderAnswersThePlusButton() {
        var opened = 0
        let first = NSResponder(), last = NSResponder()
        first.nextResponder = last
        let responder = NewTabResponder { opened += 1 }
        responder.insert(into: first)
        responder.insert(into: first)
        #expect(first.nextResponder === responder && responder.nextResponder === last)
        #expect(responder.responds(to: #selector(NSResponder.newWindowForTab(_:))))
        #expect(first.tryToPerform(#selector(NSResponder.newWindowForTab(_:)), with: nil))
        #expect(opened == 1)
        // The adaptor's own method is still there for the app's chain.
        #expect(AppDelegate().responds(to: #selector(NSResponder.newWindowForTab(_:))))
        let chrome = try? Self.source("App/Shell/WindowChrome.swift")
        #expect(chrome?.contains("WindowOpener.shared.request(.tab, from: window)") == true)
    }

    // MARK: A87 one palette per tab, whichever came first

    @Test func a87BringToFrontIsSetWhenTheSessionComesLate() async throws {
        // The session arrives after the view (updateNSView after viewDidMoveToWindow): still connected.
        let view = WindowChrome.ChromeView()
        let late = PaletteSession()
        #expect(late.bringToFront == nil)
        view.session = late
        #expect(late.bringToFront != nil)
        late.bringToFront?()

        // Two sessions: opening the palette the first holds brings the first to the front and reverts.
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let registry = OpenSessions()
        let a = await F.open(f)
        registry.register(a)
        var fronted = 0
        a.bringToFront = { fronted += 1 }
        let b = PaletteSession()
        b.attach(f.environment)
        registry.register(b)
        b.destination = .library
        b.destination = .palette(f.id)
        await b.settled()
        #expect(fronted == 1 && b.destination == .library && b.document == nil)
    }
}

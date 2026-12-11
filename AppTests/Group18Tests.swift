import AppKit
import Foundation
import KoppsaStore
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// Group 18 of the interaction audit: the rest of the shell (A88, A95, A99, A13, A19, A53, F48, F55, F39).
/// Logic, offscreen measurement and source tests only: no window is made.
@MainActor @Suite(.serialized) struct Group18Tests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: A88 restored windows keep their own grouping

    @Test func a88RestoredWindowsFollowTheMacsSetting() throws {
        #expect(WindowOpener.tabbingMode(for: nil) == .automatic)
        #expect(WindowOpener.tabbingMode(for: .tab) == .preferred)
        #expect(WindowOpener.tabbingMode(for: .window) == .disallowed)
        let opener = try Self.source("App/Shell/WindowOpener.swift")
        #expect(opener.contains("window.tabbingMode = Self.tabbingMode(for: nil)\n            return false"))
    }

    // MARK: A99 hex case and LCH reach the palette's pages

    @Test func a99HexCaseAndLCHReachEveryPage() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        let tone = try #require(session.shown.tones.first)
        session.select(tone.id)
        session.settings.hexCase = .uppercase
        #expect(session.displayHex("#a1b2c3") == "#A1B2C3")
        #expect(session.toneInspector?.hex == tone.hex.uppercased())
        session.settings.hexCase = .lowercase
        #expect(session.toneInspector?.hex == tone.hex.lowercased())
        #expect(session.displayHex(tone.color) == NumberFormat.hex(tone.color))
        let inspector = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(inspector.contains("if session.settings.showLCH { valueRow(\"lch\", model.lch, copy: model.lch) }"))
        let compare = try Self.source("App/Iterate/CompareView.swift")
        #expect(compare.contains("Text(session.displayHex(cards[i].hex))"))
        let history = try Self.source("App/Iterate/IterateView.swift")
        #expect(history.contains("HistoryDeltaCard(model: preview, uppercaseHex: session.settings.hexCase == .uppercase)"))
        for file in ["App/Session/PaletteSession+Missing.swift", "App/Session/PaletteSession+Systemize.swift"] {
            #expect(try Self.source(file).contains("hex: displayHex("), "\(file)")
        }
    }

    // MARK: A13, A19 the sidebar scrolls as one; no inner box

    /// Whether the hosting view holds a scroll view (FitOrScroll chose its scrolling form).
    static func scrolls(_ view: NSView) -> Bool {
        if view is NSScrollView { return true }
        return view.subviews.contains(where: scrolls)
    }

    static func host<V: View>(_ view: V, height: CGFloat) -> NSHostingView<V> {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: KMetrics.Shell.sidebarWidth, height: height)
        host.layoutSubtreeIfNeeded()
        return host
    }

    @Test func a13AndA19ASidebarTallerThanTheWindowScrollsAsOne() throws {
        // Offscreen: a column taller than the space it gets scrolls; one that fits does not.
        let tall = Self.host(FitOrScroll { Color.clear.frame(height: 900) }, height: 668)
        #expect(Self.scrolls(tall))
        // Audit 2, I27: FitOrScroll is one scroll view always; a column that fits is laid out at the viewport's
        // height (nothing to scroll), one that does not at its own. Measured in the layout pass, offscreen.
        func laidOut(_ content: CGFloat) -> CGFloat {
            NSHostingView(rootView: FitOrScrollLayout {
                Color.clear.frame(height: 668)
                Color.clear.frame(minHeight: content, maxHeight: .infinity)
            }.frame(width: KMetrics.Shell.sidebarWidth).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        }
        #expect(laidOut(400) == 668 && laidOut(900) == 900)
        // Its least height is the content's, as the single-copy form had it.
        #expect(PanelFitTests.height(FitOrScroll { Color.clear.frame(height: 400) }, width: KMetrics.Shell.sidebarWidth,
                                     try PanelFitTests.services()) == 400)
        let sidebar = try Self.source("App/Shell/SidebarView.swift")
        #expect(sidebar.contains("FitOrScroll { standardColumn(selected: selected) }"))
        #expect(sidebar.contains("// A19: the collections are part of the sidebar, which scrolls as one"))
        let collections = try Self.source("App/Library/LibraryInspector.swift")
        let list = try #require(collections.range(of: "struct LibraryCollectionsList"))
        let body = collections[list.lowerBound...].prefix(1400)
        #expect(!body.contains("ScrollView"))
    }

    // MARK: A53 the command palette fits the window

    @Test func a53TheCommandPaletteFitsAt760() {
        typealias M = KMetrics.CommandPalette
        for height: CGFloat in [760, 900, 1480] {
            let list = CommandPaletteView.maxList(windowHeight: height)
            // Field, list and footer (a row's height) inside the padding, from 120 down: within the window.
            let panel = 2 * M.padding + M.fieldHeight + M.fieldBottom + list + M.rowHeight + 2 * M.gap
            #expect(M.top + panel <= height, "\(height)")
            #expect(list >= M.rowHeight)
        }
        // At 760 the list shows at least eight rows before it scrolls.
        #expect(CommandPaletteView.maxList(windowHeight: 760) >= 8 * M.rowHeight)
    }

    // MARK: F48 esc closes Export done

    @Test func f48EscClosesExportDone() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.exportFlow = .done(Group13Tests.doneModel())
        // The window's Esc monitor runs the router: no focus inside the dialog is needed.
        #expect(EscapeRouter.escape(session))
        #expect(session.exportFlow == nil)
    }

    // MARK: F55 one overlay at a time

    @Test func f55AnOpenDialogBlocksTheOtherOverlays() async throws {
        let s = try await YourLibraryTests.setup()
        defer { s.cleanUp() }
        let session = PaletteSession(destination: .yourLibrary)
        session.yourLibraryModel = s.model
        #expect(CommandState(session: session).isEnabled(.search))
        await s.model.askDelete(try #require(s.ids["Fuji dawn"]))
        #expect(s.model.deleteDialog != nil)
        let state = CommandState(session: session)
        #expect(!state.isEnabled(.search) && !state.isEnabled(.shortcuts))
        CommandRouter.perform(.search, session: session, forwardKeys: false)
        #expect(!session.commandPaletteOpen)
        s.model.cancelDelete()

        // The command palette open: the shortcuts sheet cannot open over it.
        CommandRouter.perform(.search, session: session, forwardKeys: false)
        #expect(session.commandPaletteOpen)
        #expect(!CommandState(session: session).isEnabled(.shortcuts))
        CommandRouter.perform(.shortcuts, session: session, forwardKeys: false)
        #expect(!session.shortcutsSheetOpen)
        let toolbar = try Self.source("App/Shell/ToolbarView.swift")
        #expect(toolbar.contains("KSearchPill { CommandRouter.perform(.search, session: session, forwardKeys: false) }"))
    }

    // MARK: F39 the 30-day purge runs at launch

    @Test func f39RecentlyDeletedIsPurgedAtLaunch() throws {
        #expect(PaletteStore.trashDays == 30)
        let services = try Self.source("App/Services/AppServices.swift")
        // Audit 1, S35: at launch, and again when the app becomes active (at most hourly).
        #expect(services.contains("removed += try await store.purgeExpired().count"))
        #expect(services.contains("loaded = true\n        await purgeTrash()"))
    }
}

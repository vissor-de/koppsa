import AppKit
import Foundation
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Group 14 of docs/notes/interaction-audit.md: Your library and Recently deleted. Logic, offscreen measurement and
/// source tests only; nothing is put on screen.
@MainActor @Suite(.serialized) struct Group14Tests {
    typealias Y = YourLibraryTests
    typealias M = YourLibraryModel

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The text of `file` from `start` up to `end`.
    static func slice(_ file: String, from start: String, to end: String) throws -> String {
        let s = try source(file)
        let a = try #require(s.range(of: start))
        let b = try #require(s.range(of: end, range: a.upperBound..<s.endIndex))
        return String(s[a.lowerBound..<b.lowerBound])
    }

    static let view = "App/YourLibrary/YourLibraryView.swift"

    // MARK: F5: Find similar inside Your library

    @Test func findSimilarRunsOnTheSelectedCardInYourLibrary() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        let session = PaletteSession(destination: .yourLibrary)
        session.yourLibraryModel = s.model
        #expect(!CommandState(session: session).isEnabled(.findSimilar))
        s.model.selection = fuji
        #expect(CommandState(session: session).isEnabled(.findSimilar))
        CommandRouter.perform(.findSimilar, session: session)
        for _ in 0..<50 where s.model.similarTitle == nil { await Task.yield() }
        #expect(session.destination == .yourLibrary)
        #expect(s.model.similarTitle == "Similar to Fuji dawn")
        #expect(s.model.isSearching && !Y.names(s.model).contains("Fuji dawn") && s.model.palettes.count == 4)
        // Esc ends it, as it ends a search.
        #expect(EscapeRouter.escape(session))
        for _ in 0..<50 where s.model.isSearching { await Task.yield() }
        #expect(s.model.similarTitle == nil && s.model.palettes.count == 5)
        // The header shows the title in place of the count.
        #expect(try Self.source(Self.view).contains("model.similarTitle ?? model.subtitle"))
    }

    // MARK: F8: a single click selects at once

    @Test func oneClickSelectsAtOnceAndTheSecondOpens() throws {
        #expect(!YourLibraryView.opens(clickCount: 1))
        #expect(YourLibraryView.opens(clickCount: 2) && YourLibraryView.opens(clickCount: 3))
        let card = try Self.slice(Self.view, from: "private func card(_ c: YourLibraryCard)", to: "// MARK: Palette menu")
        #expect(!card.contains("onTapGesture(count: 2)"), "a double-tap gesture holds back single clicks")
        // One click handler, acting on the first click with the event's click count (KClick).
        #expect(card.components(separatedBy: ".onClick { n in").count == 2 && card.contains("opens(clickCount: n)"))
        let trash = try Self.slice(Self.view, from: "struct RecentlyDeletedView", to: "struct YourLibraryTrashConfirmView")
        #expect(!trash.contains("onTapGesture(count: 2)"))
    }

    // MARK: F9: arrow keys move through the grid

    @Test func arrowsWalkTheGridSectionBySection() {
        let a = (0..<6).map { _ in UUID() }, b = (0..<3).map { _ in UUID() }
        let grid = [a, b]
        func go(_ from: UUID?, _ arrow: M.Arrow) -> UUID? { M.step(grid, columns: 4, from: from, arrow) }
        #expect(go(nil, .down) == a[0])
        #expect(go(a[0], .right) == a[1] && go(a[0], .left) == a[0])
        #expect(go(a[5], .right) == b[0] && go(b[0], .left) == a[5])
        #expect(go(a[1], .down) == a[5])          // second row is shorter: its last card
        #expect(go(a[0], .down) == a[4])
        #expect(go(a[4], .down) == b[0] && go(a[5], .down) == b[1])
        #expect(go(b[2], .up) == a[5])            // into the section above, its last row, clamped
        #expect(go(b[1], .up) == a[5] && go(b[0], .up) == a[4])
        #expect(go(a[5], .up) == a[1] && go(a[1], .up) == a[1])
        #expect(go(b[2], .down) == b[2] && go(b[2], .right) == b[2])
        #expect(M.step([], columns: 4, from: nil, .down) == nil)
        #expect(YourLibraryView.arrow(.leftArrow) == .left && YourLibraryView.arrow(.downArrow) == .down)
        #expect(YourLibraryView.arrow(.return) == nil)
    }

    @Test func theModelMovesTheSelectionWithTheArrows() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        s.model.moveSelection(.right, columns: KMetrics.YourLibrary.columns)
        #expect(s.model.selection == s.model.gridIDs[0][0])
        s.model.moveSelection(.right, columns: KMetrics.YourLibrary.columns)
        #expect(s.model.selection == s.model.gridIDs[0][1])
        s.model.moveSelection(.down, columns: KMetrics.YourLibrary.columns)
        #expect(s.model.selection == s.model.gridIDs[0][4])
        let key = try Self.slice(Self.view, from: "private func key(_ press: KeyPress)", to: "// MARK: Header")
        #expect(key.contains("Self.arrow(press.key)") && key.contains("moveSelection"))
    }

    // MARK: F12: ⇧⌘E from the grid

    @Test func exportAgainRunsOnTheSelectedCardInYourLibrary() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!
        try await s.store.addPreset(ExportPreset(id: UUID(), name: "Website", formats: [], lastExport: Y.start), to: fuji)
        await s.model.reload()
        let session = PaletteSession(destination: .yourLibrary)
        session.yourLibraryModel = s.model
        #expect(!CommandState(session: session).isEnabled(.exportAgain))
        s.model.selection = glacier
        #expect(!CommandState(session: session).isEnabled(.exportAgain), "never exported: nothing to repeat")
        s.model.selection = fuji
        #expect(s.model.canExportAgainSelection && CommandState(session: session).isEnabled(.exportAgain))
        // Run: the palette opens in this window first, as Export again in the card menu does.
        CommandRouter.perform(.exportAgain, session: session)
        for _ in 0..<50 where session.destination == .yourLibrary { await Task.yield() }
        #expect(session.destination == .palette(fuji))
        // Elsewhere without a palette it stays off.
        #expect(!CommandState(session: PaletteSession(destination: .start)).isEnabled(.exportAgain))
    }

    // MARK: F18: the name selected when rename opens

    @Test func renameSelectsTheWholeName() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let field = NSTextField(string: "Fuji dawn")
        field.frame = NSRect(x: 0, y: 0, width: 200, height: 24)
        window.contentView?.addSubview(field)
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor())
        editor.selectedRange = NSRange(location: 9, length: 0)
        FieldSelection.selectAll(in: window)
        #expect(editor.selectedRange == NSRange(location: 0, length: 9))
        #expect(!window.isVisible)
        let rename = try Self.slice(Self.view, from: "struct YourLibraryRenameField", to: "enum FieldSelection")
        #expect(rename.contains("FieldSelection.selectAll"))
    }

    // MARK: F22: reorder palettes in a project

    @Test func dropReordersAProjectAsOneUndoableChange() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!, cobalt = s.ids["Cobalt bay"]!
        let velvet = s.ids["Velvet night"]!
        let p = try #require(await s.model.createProject())
        await s.model.commitProjectRename()
        for id in [fuji, glacier, cobalt] { await s.model.move(id, to: p) }
        #expect(s.model.collections[0].paletteIDs == [fuji, glacier, cobalt])
        #expect(M.reordered([fuji, glacier, cobalt], moving: cobalt, onto: fuji) == [cobalt, fuji, glacier])
        #expect(M.reordered([fuji, glacier, cobalt], moving: fuji, onto: cobalt) == [glacier, cobalt, fuji])
        #expect(M.reordered([fuji, glacier], moving: fuji, onto: fuji) == nil)

        #expect(await s.model.dropPalette(cobalt, onto: fuji))
        #expect(s.model.collections[0].paletteIDs == [cobalt, fuji, glacier])
        #expect(s.model.sort == .project && s.model.sections[0].cards.map(\.id) == [cobalt, fuji, glacier])
        // Not in the same project: nothing moves.
        #expect(!(await s.model.dropPalette(velvet, onto: fuji)))
        #expect(s.model.collections[0].paletteIDs == [cobalt, fuji, glacier])
        // ⌘Z puts the old order back.
        #expect(s.model.canUndo)
        #expect(await s.model.undo())
        #expect(s.model.collections[0].paletteIDs == [fuji, glacier, cobalt])
        let card = try Self.slice(Self.view, from: "private func card(_ c: YourLibraryCard)", to: "// MARK: Palette menu")
        #expect(card.contains(".draggable(YourLibraryPaletteDrag.text(c.id))") && card.contains("dropPalette"))
        #expect(YourLibraryPaletteDrag.id(YourLibraryPaletteDrag.text(fuji)) == fuji)
        #expect(YourLibraryPaletteDrag.id(YourLibraryProjectDrag.text(fuji)) == nil)
    }

    // MARK: F25: the empty state at the minimum window

    @Test func theEmptyStateFitsTheMinimumWindow() throws {
        let services = try PanelFitTests.services()
        let session = PaletteSession(destination: .yourLibrary)
        for window in PanelFitTests.windows {
            let box = ShellLayout.mainContentSize(window: window)
            let h = PanelFitTests.height(YourLibraryEmptyView(session: session, libraryCount: 150), width: box.width,
                                         services)
            let w = PanelFitTests.width(YourLibraryEmptyView(session: session, libraryCount: 150), services)
            #expect(h <= box.height, "at \(window): \(h) in \(box.height)")
            #expect(w <= box.width, "at \(window): \(w) wide in \(box.width)")
        }
        #expect(MainArea.pageScroll(PaletteSession(destination: .yourLibrary)) == .scroll)
    }

    // MARK: F29: store errors in the info toast

    @Test func storeErrorsGoToTheToast() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        var shown = [String]()
        s.model.onError = { shown.append($0) }
        #expect(await s.model.duplicate(UUID()) == nil)
        #expect(shown.count == 1 && !shown[0].isEmpty)
        #expect(s.model.quietLine == nil, "errors no longer wait under the last section")
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("model.onError = { [session] text in session.toastCenter.push(.message(text), kind: .error) }"))
    }

    // MARK: F33, F38: Recently deleted selects, restores with a button or ↵, deletes with ⌘⌫

    @Test func recentlyDeletedSelectsAndRestoresFromAButtonOrKeys() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!
        for id in [fuji, glacier] {
            await s.model.askDelete(id)
            await s.model.confirmDelete()
        }
        #expect(s.model.trash.count == 2 && s.model.trashSelection == nil)
        s.model.moveTrashSelection(.right, columns: KMetrics.YourLibrary.columns)
        let first = try #require(s.model.trashSelection)
        s.model.moveTrashSelection(.right, columns: KMetrics.YourLibrary.columns)
        let second = try #require(s.model.trashSelection)
        #expect(first != second && Set([first, second]) == [fuji, glacier])
        await s.model.restore(second)
        #expect(s.model.trashSelection == nil && s.model.trash.map(\.id) == [first])

        let page = try Self.slice(Self.view, from: "struct RecentlyDeletedView", to: "struct YourLibraryTrashConfirmView")
        #expect(page.contains("KSelected(is: { model.trashSelected.isSelected(t.id) })"))
        #expect(page.contains("model.trashSelection = t.id"))
        #expect(page.contains(".disabled(model.trashSelection == nil)") && page.contains("Self.restoreReason"))
        #expect(page.contains("Text(\"Restore\")"))
        #expect(page.contains("press.key == .return") && page.contains("await model.restore(id)"))
        #expect(page.contains("model.askDeleteNow(id)") && page.contains(".onKeyPress(phases: .down)"))
        #expect(RecentlyDeletedView.restoreReason == "Select a palette to restore it.")
    }

    // MARK: F35: ↵ never deletes for good

    @Test func returnNeverConfirmsAPermanentDelete() throws {
        #expect(!YourLibraryDeleteDialogView.returnConfirms(permanent: true))
        #expect(YourLibraryDeleteDialogView.returnConfirms(permanent: false))
        let confirm = try Self.slice(Self.view, from: "struct YourLibraryTrashConfirmView", to: "enum YourLibraryPaletteDrag")
        #expect(!confirm.contains(".defaultAction") && confirm.contains(".keyboardShortcut(.cancelAction)"))
        let page = try Self.slice(Self.view, from: "struct RecentlyDeletedView", to: "struct YourLibraryTrashConfirmView")
        #expect(!page.contains(".alert("), "a system alert gives ↵ to its first button")
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("YourLibraryTrashConfirmView(model: m, confirm: c)"))
        let dialog = try Self.slice(Self.view, from: "struct YourLibraryDeleteDialogView", to: "struct YourLibraryEmptyView")
        #expect(dialog.contains("returnConfirms(permanent: dialog.permanent) ? .defaultAction : nil"))
    }

    // MARK: F37: Recently deleted when it is empty

    @Test func emptyRecentlyDeletedSaysWhatItIsFor() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        #expect(s.model.trash.isEmpty)
        #expect(RecentlyDeletedView.emptyTitle == "Nothing in Recently deleted")
        #expect(RecentlyDeletedView.emptyText == "Palettes you delete wait here for 30 days, so you can bring them back.")
        let page = try Self.slice(Self.view, from: "struct RecentlyDeletedView", to: "struct YourLibraryTrashConfirmView")
        #expect(page.contains("if model.loaded && model.trash.isEmpty") && page.contains("Text(Self.emptyTitle)"))
        // It fits the minimum window.
        let services = try PanelFitTests.services()
        let box = ShellLayout.mainContentSize(window: PanelFitTests.minimum)
        let h = PanelFitTests.height(RecentlyDeletedView(model: s.model), width: box.width, services)
        #expect(h <= box.height, "\(h) in \(box.height)")
    }
}

import AppKit
import Foundation
import KoppsaLibrary
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Group 15 of docs/notes/interaction-audit.md: the Library door and the curator. Logic, offscreen and source tests
/// only; nothing is put on screen.
@MainActor @Suite(.serialized) struct Group15Tests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func slice(_ file: String, from start: String, to end: String) throws -> String {
        let s = try source(file)
        let a = try #require(s.range(of: start))
        let b = try #require(s.range(of: end, range: a.upperBound..<s.endIndex))
        return String(s[a.lowerBound..<b.lowerBound])
    }

    static let libraryView = "App/Library/LibraryView.swift"

    // MARK: B62: a click outside the Library page closes the filter menu

    @Test func aClickOutsideThePageClosesTheFilterMenu() throws {
        // Audit 2, I37: the menu opens in the panel host, whose rule is B62's: a mouse-down outside the panel (the
        // main window included) closes it, and the click still reaches what it was on.
        let menu = try Self.slice(Self.libraryView, from: "@ViewBuilder private func filterMenu", to: "struct LibraryCard")
        #expect(menu.contains(".wallpaperPanel(isPresented: filter != nil && rect != .zero"))
        #expect(menu.contains("onClose: { openFilter = nil }"))
        let center = try AuditInteraction2Tests.source("App/Wallpapers/WallpaperPopoverCenter.swift")
        #expect(center.contains("case clickOutside(eventNumber: Int)"))
    }

    // MARK: B63: "Or pick a range"

    @Test func aDragPicksAFreeTemperatureRange() async throws {
        let m = try await LibraryTests.model()
        // Snapped to 0.1, either direction, at least one step, on the scale.
        #expect(LibraryModel.freeRange(from: -0.93, to: -0.21) == -0.9 ... -0.2)
        #expect(LibraryModel.freeRange(from: -0.21, to: -1.2) == -1.0 ... -0.2)
        #expect(LibraryModel.freeRange(from: 0.98, to: 1.0) == 0.9 ... 1.0)
        #expect(LibraryModel.freeRange(from: 0.31, to: 0.33) == 0.3 ... 0.4)
        #expect(LibraryModel.rangeText(-1.0 ... -0.2) == "−1.0 to −0.2")
        #expect(abs(LibraryModel.trackValue(0, 200) - -1) < 1e-9 && abs(LibraryModel.trackValue(200, 200) - 1) < 1e-9)

        let all = m.catalog.ids(in: .all).count
        await m.setTemperatureRange(-1.0 ... -0.2)
        #expect(m.filters.temperatureRange == -1.0 ... -0.2 && m.filters.temperature == nil)
        #expect(m.valueTitle(for: .temperature) == "−1.0 to −0.2")
        #expect(m.shownTemperatureRange == -1.0 ... -0.2)
        #expect(m.activeFilterCount == 1)
        #expect(!m.items.isEmpty && m.items.count < all)
        #expect(m.items.allSatisfy { (-1.0 ... -0.2).contains(m.catalog.entry(id: $0.id)!.signature.temperature) })
        // The rows: none checked while a free range is set; a row (or a click on the track) replaces it.
        let rows = m.options(for: .temperature)
        #expect(!rows.contains { $0.selected })
        let warm = try #require(rows.first { $0.title == "Warm" })
        #expect(warm.filters.temperatureRange == nil && warm.filters.temperature == .warm)
        await m.setFilters(warm.filters)
        #expect(m.valueTitle(for: .temperature) == "Warm")
        await m.resetFilters()
        #expect(m.items.count == all)

        let range = try Self.slice(Self.libraryView, from: "private var range: some View", to: "struct LibraryCollectionChips")
        #expect(range.contains("DragGesture(minimumDistance: 0") && range.contains("setTemperatureRange"))
        #expect(range.contains("L.rangeDragMinimum"))
    }

    // MARK: B68, B69: the selection is brought into view; Space shuffles after the toggle

    @Test func arrowsAndShuffleBringTheSelectionIntoView() async throws {
        let m = try await LibraryTests.model()
        let first = try #require(m.selectedID)
        m.move(by: KMetrics.Library.columns * 5)
        #expect(m.selectedID != first)
        let session = PaletteSession(destination: .library)
        let shuffled = try #require(await m.shuffle(in: session, seed: 7))
        #expect(m.selectedID == shuffled)
        #expect(LibraryView.scrollID("kp-0001") == "library-card-kp-0001")

        let main = try Self.source("App/Shell/MainArea.swift")
        #expect(main.contains("ScrollViewReader { proxy in") && main.contains(".environment(\\.pageScrollProxy, proxy)"))
        let view = try Self.source(Self.libraryView)
        // Its own view follows the selection (so a click does not update the whole page): since Audit 2, I59, the
        // shared page follower, which reads the page's proxy.
        #expect(view.contains(".followsSelection({ model.selectedID }, scrollID: { Self.scrollID($0) })"))
        #expect(main.contains("struct PageSelectionFollower") && main.contains("@Environment(\\.pageScrollProxy) private var proxy")
                && main.contains("proxy?.scrollTo(target)"))
        #expect(view.contains(".id(Self.scrollID(item.id))"))
        #expect(MainArea.pageScroll(session) == .scroll)
    }

    @Test func spaceShufflesAgainAfterTheToggle() throws {
        let bar = try Self.slice(Self.libraryView, from: "struct LibraryFilterBar", to: "/// Audit 2, I7: what a key does")
        #expect(bar.contains("var returnFocus: () -> Void"))
        #expect(bar.contains("Task { await model.setFilters(f) }\n            returnFocus()"))
        let view = try Self.source(Self.libraryView)
        #expect(view.contains("wrapped: false) { gridFocused = true }") && view.contains("wrapped: true) { gridFocused = true }"))
        // A closed filter menu gives the keys back to the grid too.
        #expect(view.contains(".onChange(of: openFilter) { _, open in") && view.contains("if open == nil { gridFocused = true }"))
        // Space on the grid shuffles (doc 06 4.3: shows the next palette, selected and scrolled to).
        let key = try Self.slice(Self.libraryView, from: "private func key(_ press: KeyPress)", to: "// MARK: Browse")
        #expect(key.contains("case .space: Task { await model.shuffle(in: session) }"))
    }

    // MARK: B71: the heart

    @Test func theHeartAddsOnceAndSaysSo() async throws {
        let m = try await LibraryTests.model()
        let data = try AppServices.bundledTopicData()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-g15-\(UUID().uuidString)")
        let suite = "koppsa-g15-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = PaletteStore(root: root)
        let factory = PaletteFactory(store: store, catalog: m.catalog, naming: data.naming, defaults: defaults)
        let id = try #require(m.selectedID)
        let name = try #require(m.catalog.entry(id: id)).file.name
        await m.refreshSaved(store)
        #expect(!m.isSaved(id))

        let first = try await m.heart(id, factory: factory)
        #expect(first == .added(name) && m.isSaved(id))
        #expect(LibraryModel.heartText(first) == "Added \(name) to Your library")
        let second = try await m.heart(id, factory: factory)
        #expect(second == .alreadySaved(name))
        #expect(LibraryModel.heartText(second) == "\(name) is already in Your library")
        #expect(await store.list().summaries.filter { $0.libraryOrigin == id }.count == 1)
        // Read again from the store (another window, a relaunch).
        let other = try await LibraryTests.model()
        await other.refreshSaved(store)
        #expect(other.isSaved(id))

        let inspector = try Self.source("App/Library/LibraryInspector.swift")
        #expect(inspector.contains("saved ? KColor.textPrimary : KColor.textSecondary"))
        #expect(inspector.contains(".help(saved ? Self.savedLabel : Self.addLabel)"))
        #expect(inspector.contains("session.toastCenter.push(.message(LibraryModel.heartText(result)), kind: .info)"))
        #expect(inspector.contains(".task(id: services.storeRevision) { await model.refreshSaved(services.store) }"))
    }

    // MARK: B85: the Curate group on Library

    @Test func theLibrarySidebarKeepsTheCurateGroup() throws {
        let sidebar = try Self.slice("App/Shell/SidebarView.swift", from: "var body: some View",
                                     to: "private func standard(selected:")
        let curate = try #require(sidebar.range(of: "curateGroup(selected: selected)"))
        let collections = try #require(sidebar.range(of: "LibraryCollectionsList(model: library)"))
        #expect(curate.lowerBound < collections.lowerBound)
        let standard = try Self.slice("App/Shell/SidebarView.swift", from: "private func standard(selected:",
                                      to: "@ViewBuilder private func curateGroup")
        #expect(standard.contains("curateGroup(selected: selected)"))
        #expect(SidebarItem.curate(on: true).isEmpty == false && SidebarItem.curate(on: false).isEmpty)
    }

    // MARK: B97: Tab and Space reach the suggestions first

    @Test func tabAndSpaceGoToTheSuggestionsBeforeFocusMoves() throws {
        typealias K = CuratorKeyMonitor
        #expect(K.action(keyCode: 48, modifiers: [], typing: false) == .nextSuggestion)
        #expect(K.action(keyCode: 49, modifiers: [], typing: false) == .toggleSuggestion)
        #expect(K.action(keyCode: 48, modifiers: .shift, typing: false) == nil)
        #expect(K.action(keyCode: 48, modifiers: [], typing: true) == nil, "a text field keeps Tab")
        #expect(K.action(keyCode: 36, modifiers: [], typing: false) == nil)
        // The same actions as the view's own keys.
        #expect(CuratorKey.action(key: .tab, modifiers: []) == .nextSuggestion)
        #expect(CuratorKey.action(key: .space, modifiers: []) == .toggleSuggestion)
        let view = try Self.source("App/Curator/CuratorView.swift")
        #expect(view.contains(".background { CuratorKeyMonitor { action in run(action) } }"))
        let monitor = try Self.slice("App/Curator/CuratorView.swift", from: "final class MonitorView",
                                     to: "override func removeFromSuperview")
        #expect(monitor.contains("event.window === window") && monitor.contains("? nil : event"))
        let run = try Self.slice("App/Curator/CuratorView.swift", from: "@discardableResult private func run",
                                 to: "struct CuratorQueueView")
        // Audit 2, I22: the renaming check is part of CuratorKey.takes now.
        #expect(run.contains("guard CuratorKey.takes(action, renaming: renaming,"))
        #expect(!CuratorKey.takes(.toggleSuggestion, renaming: true, hasEditor: true, hasSuggestions: true,
                                  overlayOpen: false))
    }

    @Test func tabAndSpaceWorkTheSuggestions() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        let draft = service.add(palette: try CuratorTests.evenFuji(), name: "Fuji dawn")
        service.select(draft.id)
        let editor = try #require(service.editor(for: draft.id))
        let list = editor.suggestions
        try #require(!list.isEmpty)
        editor.nextSuggestion()
        #expect(editor.focusedSuggestion == list[0])
        let before = editor.tags(list[0].facet).contains(list[0].id)
        editor.toggleFocusedSuggestion()
        #expect(editor.tags(list[0].facet).contains(list[0].id) != before)
    }

    // MARK: B100: Reject is undoable

    @Test func rejectSaysSoAndUndoBringsItBack() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        var notices = [String]()
        service.onNotice = { notices.append($0) }
        let a = service.add(palette: try CuratorTests.evenFuji("One"), name: "One")
        let b = service.add(palette: try CuratorTests.evenFuji("Two"), name: "Two")
        let c = service.add(palette: try CuratorTests.evenFuji("Three"), name: "Three")
        service.select(b.id)
        #expect(service.reject()?.id == b.id)
        #expect(service.drafts.map(\.id) == [a.id, c.id] && service.canUndoReject)
        #expect(notices == ["Rejected Two. \u{2318}Z brings it back."])
        #expect(!CuratorDraftStore(folder: w.drafts).load().contains { $0.id == b.id })

        // ⌘Z on the curator screen.
        let session = PaletteSession(destination: .curator)
        session.curatorService = service
        #expect(session.curatorCanUndo && CommandState(session: session).isEnabled(.undo))
        CommandRouter.perform(.undo, session: session)
        #expect(service.drafts.map(\.id) == [a.id, b.id, c.id] && service.selectedID == b.id)
        #expect(!service.canUndoReject && !session.curatorCanUndo)
        #expect(CuratorDraftStore(folder: w.drafts).load().contains { $0.id == b.id })
        // Elsewhere ⌘Z does not reach the curator.
        service.reject()
        #expect(!PaletteSession(destination: .start).curatorCanUndo)
        let editorView = try Self.source("App/Curator/CuratorEditorView.swift")
        #expect(editorView.contains("Button { service.reject() }"))
        let view = try Self.source("App/Curator/CuratorView.swift")
        #expect(view.contains("service.onNotice = { [session] text in session.toastCenter.push(.message(text), kind: .info) }"))
    }

    // MARK: B103: "Open kp-0117"

    @Test func openShowsTheLibraryPaletteSelected() async throws {
        let m = try await LibraryTests.model()
        let ids = m.catalog.ids(in: .all)
        let target = try #require(ids.last)
        // Hidden by a search and a filter: the whole library shows with it selected.
        await m.setQuery("zzzz-nothing")
        await m.setFilters(LibraryFilters(uiReadyOnly: true))
        await m.reveal(target)
        #expect(m.selectedID == target && m.query.isEmpty && m.filters == LibraryFilters() && m.collection == .all)
        #expect(m.items.contains { $0.id == target })
        // Already shown: nothing else changes.
        await m.setFilters(LibraryFilters(toneCount: m.catalog.entry(id: target)!.flags.toneCount))
        let filters = m.filters
        await m.reveal(target)
        #expect(m.filters == filters && m.selectedID == target)

        let session = PaletteSession(destination: .curator)
        CuratorInspectorView.openLibraryPalette("kp-0117", in: session)
        #expect(session.destination == .library && session.pendingLibraryReveal == "kp-0117")
        let view = try Self.source("App/Curator/CuratorView.swift")
        #expect(view.contains("Self.openLibraryPalette(near.id, in: session)"))
        #expect(!view.contains("activateFileViewerSelecting"), "no longer the Finder")
        #expect(try Self.source(Self.libraryView).contains("await model.reveal(id)"))
        #expect(try Self.source("App/Shell/ShellView.swift").contains("CuratorInspectorView(session: session, service: curator)"))
    }

    // MARK: B111: a failed Save says so

    @Test func aFailedCollectionsSaveSaysSo() throws {
        struct Refused: LocalizedError { var errorDescription: String? { "The folder is read-only." } }
        var notices = [String]()
        var reloaded = false
        #expect(!CollectionsEditorView.save({ throw Refused() }, reload: { reloaded = true }, notice: { notices.append($0) }))
        #expect(notices == ["Collections not saved. The folder is read-only."] && !reloaded)
        #expect(CollectionsEditorView.save({}, reload: { reloaded = true }, notice: { notices.append($0) }))
        #expect(reloaded && notices.count == 1)

        // A real failure: the library folder cannot be written.
        let w = CuratorTests.World()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755],
                                                   ofItemAtPath: w.repo.appendingPathComponent("library").path)
            w.cleanUp()
        }
        let service = try CuratorTests.ready(w)
        let model = try #require(service.collectionsEditor())
        model.create(title: "Evening")
        let library = w.repo.appendingPathComponent("library")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.path)
        var shown = [String]()
        #expect(!CollectionsEditorView.save({ try model.save() }, reload: {}, notice: { shown.append($0) }))
        #expect(shown.count == 1 && shown[0].hasPrefix("Collections not saved."))
        #expect(model.hasChanges, "the edits stay for another Save")
        let main = try Self.source("App/Shell/MainArea.swift")
        #expect(main.contains("CollectionsEditorView(session: session, service: curator)"))
    }
}

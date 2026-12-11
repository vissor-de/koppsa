import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1, data loss (S5 to S10), in the app: one editor per document, delete closes editors first, Saved waits for
/// the last write, quit, close and sleep flush, reloads skip a window's own write, project undo never fails,
/// rejected curator drafts are kept, and Systemize names save on click-away. Logic and source only; no window
/// opens and the alerts are answered by the tests.
@MainActor @Suite(.serialized) struct AuditDataLossTests {
    typealias D = LibraryDataSafetyTests

    static func until(_ condition: () -> Bool) async {
        for _ in 0..<3000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        Issue.record("timed out")
    }

    static func source(_ path: String) throws -> String { try Group17Tests.source(path) }

    /// A saver the test drives: counts flushes, takes `delay` to flush and reports the events it is given.
    final class ScriptedSaver: @unchecked Sendable {
        private let lock = NSLock()
        private var _flushes = 0
        let delay: Duration
        let events: AsyncStream<AutosaveEvent>
        let continuation: AsyncStream<AutosaveEvent>.Continuation
        init(delay: Duration = .zero) {
            self.delay = delay
            (events, continuation) = AsyncStream.makeStream(of: AutosaveEvent.self)
        }
        var flushes: Int { lock.withLock { _flushes } }
        var handle: AutosaveHandle {
            AutosaveHandle(noteChange: { _, _ in }, flush: { [self] in
                lock.withLock { _flushes += 1 }
                if delay > .zero { try? await Task.sleep(for: delay) }
                return nil
            }, events: events)
        }
    }

    static func open(_ f: OpenPaletteTests.Fixture, _ saver: ScriptedSaver) async throws -> PaletteSession {
        let session = PaletteSession()
        session.attach(PaletteSession.Environment(store: f.store, naming: f.naming) { _ in saver.handle })
        session.destination = .palette(f.id)
        await session.settled()
        #expect(session.document != nil)
        return session
    }

    // MARK: S5 one place per document

    @Test func s5EveryOpenPathBringsTheHoldingWindowForward() async throws {
        let registry = OpenSessions()
        let a = PaletteSession(), b = PaletteSession()
        registry.register(a)
        registry.register(b)
        var raised = 0
        a.bringToFront = { raised += 1 }
        let wallpaper = UUID(), palette = UUID()
        a.destination = .wallpaper(wallpaper)
        b.destination = .wallpaper(wallpaper)
        #expect(b.destination == .start && a.destination == .wallpaper(wallpaper) && raised == 1)
        a.destination = .palette(palette)
        b.destination = .palette(palette)
        #expect(b.destination == .start && raised == 2)
        // Another document opens as usual.
        b.destination = .wallpaper(wallpaper)
        #expect(b.destination == .wallpaper(wallpaper) && raised == 2)

        // Every open path sets the window's destination, so the rule above covers it; the editors open only from
        // the destination.
        let paths: [(String, String)] = [
            ("App/Wallpapers/WallpapersHomeView.swift", "session.destination = .wallpaper(entry.id)"),
            ("App/Wallpapers/WallpapersHomeView.swift", "session.destination = .wallpaper(id)"),
            ("App/Wallpapers/WallpaperManageViews.swift", "session.destination = .wallpaper(id)"),
            ("App/Wallpapers/WallpaperManageViews.swift", "session.destination = .wallpaper(copy)"),
            ("App/Wallpapers/WallpaperPaletteMenu.swift", "session.destination = .wallpaper(id)"),
            ("App/Wallpapers/WallpapersModel+Manage.swift", "session.destination = .wallpaper(id)"),
            ("App/Wallpapers/WallpapersModel.swift", "session.destination = .wallpaper(id)"),
            ("App/Commands/KoppsaMenus.swift", "case .openWallpaper(let id): session.destination = .wallpaper(id)"),
            ("App/Commands/KoppsaMenus.swift", "session.destination = .palette(uuid)"),
            ("App/Commands/KoppsaMenus.swift", "session?.destination = .palette(p.id)"),
            ("App/Session/PaletteSession+Wallpapers.swift", "destination = .wallpaper(copy)"),
            ("App/YourLibrary/YourLibraryModel.swift", "session.destination = .palette(id)"),
            ("App/Shell/SidebarModel.swift", "session.destination = .palette(palette.id)"),
            ("App/Start/StartView.swift", "session.destination = .palette(p.id)"),
            ("App/Library/LibraryModel.swift", "session.destination = .palette(newID)"),
            ("App/Shell/ShellView.swift", "session.destination = .palette(newest.id)"),
            ("App/Shell/ShellView.swift", "session.destination = saved"),
        ]
        for (path, line) in paths { #expect(try Self.source(path).contains(line), "\(path): \(line)") }
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("await wallpapers.show(session.destination.wallpaperID"))
    }

    @Test func s5DeleteClosesEveryEditorFirstAndALateAutosaveIsDropped() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let palette = try await WallpaperTests.palette(env)
        let home = env.model(), other = env.model()
        let id = try #require(await home.create(form: .linear, from: .yours(palette)))

        // Another window has it open with an edit not yet written.
        let window = PaletteSession()
        OpenSessions.shared.register(window)
        window.wallpapersModel = other
        window.destination = .wallpaper(id)
        await other.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(other.editor)
        editor.rename("Edited last")

        await home.delete(id)
        #expect(other.editor == nil && window.destination == .wallpapers)
        let trashed = try #require(await env.wallpapers.trash().first { $0.id == id })
        #expect(trashed.document.recipe.name == "Edited last", "written before it moved")
        #expect(await !env.wallpapers.list().entries.contains { $0.id == id })

        // The closed editor writes nothing more, and its flush returns at once.
        editor.rename("After close")
        #expect(await editor.flush() == nil)
        #expect(await !env.wallpapers.list().entries.contains { $0.id == id })

        // Restore succeeds.
        await home.restore(id)
        #expect(home.selection == id)
        #expect(try await env.wallpapers.load(id).recipe.name == "Edited last")

        // An editor that missed a delete (made behind its back): its autosave is dropped, never written back.
        window.destination = .wallpapers
        await other.show(id, display: WallpaperDisplay.drawn)
        let late = try #require(other.editor)
        try await env.wallpapers.delete(id)
        late.rename("Too late")
        #expect(await late.flush() == nil)
        #expect(await !env.wallpapers.list().entries.contains { $0.id == id })
        let kept = try #require(await env.wallpapers.trash().first { $0.id == id })
        #expect(kept.document.recipe.name == "Edited last")
        await Self.until { late.saved }
        await home.restore(id)
        #expect(await env.wallpapers.list().entries.contains { $0.id == id })
    }

    // MARK: S6 saved means saved

    @Test func s6SavedOnlyAfterTheLastWrite() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let saver = ScriptedSaver()
        let session = try await Self.open(f, saver)
        let tone = try #require(session.document?.palette.tones.first)
        #expect(session.apply(.setLock(toneID: tone.id, locked: !tone.locked)))
        await session.noted()
        #expect(session.saveState == .unsaved && session.hasUnsavedChanges)
        // A write landed, but a newer change waits: still saving.
        saver.continuation.yield(.savedWithPending(Date()))
        try? await Task.sleep(for: .milliseconds(100))
        #expect(session.saveState == .unsaved && session.hasUnsavedChanges)
        // The last write: Saved.
        saver.continuation.yield(.saved(Date()))
        await Self.until { session.saveState == .saved }
        #expect(!session.hasUnsavedChanges)
    }

    @Test func s6QuitCloseAndSleepFlush() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let saver = ScriptedSaver()
        let session = try await Self.open(f, saver)
        let registry = OpenSessions()
        registry.register(session)

        // Quit flushes even when nothing says unsaved, and replies once it is done.
        #expect(!session.hasUnsavedChanges)
        var flushes = saver.flushes
        let quit: Bool = await withCheckedContinuation { c in
            #expect(registry.terminate { c.resume(returning: $0) } == .terminateLater)
        }
        #expect(quit && saver.flushes == flushes + 1)

        // Sleep.
        flushes = saver.flushes
        await registry.flushBeforeSleep()
        #expect(saver.flushes == flushes + 1)

        // Close: a pending change is flushed before the window closes.
        let tone = try #require(session.document?.palette.tones.first)
        #expect(session.apply(.setLock(toneID: tone.id, locked: !tone.locked)))
        let guardian = WindowCloseGuard(session: session)
        var closed = 0
        guardian.close = { closed += 1 }
        flushes = saver.flushes
        #expect(!guardian.shouldClose())
        await Self.until { closed == 1 }
        #expect(saver.flushes > flushes)
        let delegate = try Self.source("App/KoppsaApp.swift")
        #expect(delegate.contains("NSWorkspace.willSleepNotification") && delegate.contains("flushBeforeSleep()"))
    }

    @Test func s6ASlowOrFailingWriteBlocksQuitWithTheError() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        // Slow: past the cap, the save alert says so and Cancel keeps the app open.
        let slow = ScriptedSaver(delay: .seconds(2))
        let session = try await Self.open(f, slow)
        let registry = OpenSessions()
        registry.register(session)
        registry.quitCap = .milliseconds(100)
        let answers = D.Answers([.cancel])
        registry.presentSaveFailure = { answers.present($0) }
        let quit: Bool = await withCheckedContinuation { c in _ = registry.terminate { c.resume(returning: $0) } }
        #expect(!quit)
        #expect(answers.shown.first?.message.hasPrefix(OpenSessions.slowSaveMessage) == true)

        // Failing: the existing save error, and no quit.
        let g = try await OpenPaletteTests.fixture()
        defer { g.cleanUp() }
        let failing = D.FailingSaver()
        let broken = try await D.unsaved(g, failing)
        let sessions = OpenSessions()
        sessions.register(broken)
        let cancel = D.Answers([.cancel])
        sessions.presentSaveFailure = { cancel.present($0) }
        let refused: Bool = await withCheckedContinuation { c in _ = sessions.terminate { c.resume(returning: $0) } }
        #expect(!refused && cancel.shown.first?.message.hasPrefix("The disk is full.") == true)
    }

    // MARK: S7 reloads

    @Test func s7AWindowDoesNotReloadForItsOwnAutosave() async throws {
        let one = PaletteSession(), two = PaletteSession()
        let mine = ObjectIdentifier(one), theirs = ObjectIdentifier(two)
        #expect(!WallpaperReloadRule.reloads(writer: mine, window: mine))
        #expect(WallpaperReloadRule.reloads(writer: theirs, window: mine))
        #expect(WallpaperReloadRule.reloads(writer: nil, window: mine))
        #expect(WallpaperReloadRule.debounce > .zero)
        withExtendedLifetime((one, two)) {}

        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let palette = try await WallpaperTests.palette(env)
        let model = env.model()
        let id = try #require(await model.create(form: .linear, from: .yours(palette)))
        var changes = 0, autosaves = 0
        model.onChange = { changes += 1 }
        model.onAutosaved = { autosaves += 1 }
        await model.show(id, display: WallpaperDisplay.drawn)
        model.editor?.rename("Moved")
        _ = await model.editor?.flush()
        await Self.until { autosaves > 0 }
        #expect(changes == 0)
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("services.wallpapersChanged(by: ObjectIdentifier(session))"))
        #expect(shell.contains("WallpaperReloadRule.reloads(writer: writer, window: ObjectIdentifier(session))"))
    }

    // MARK: S8 project undo

    @Test func s8UndoOfDeleteProjectNeverFails() async throws {
        let s = try await YourLibraryTests.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        let p = try #require(await s.model.createProject())
        #expect(await s.model.renameProject(p, to: "Brand") == nil)
        await s.model.move(fuji, to: p)
        await s.model.deleteProject(p)
        // The name taken meanwhile (another window): no step of this window's history.
        _ = try await s.store.createCollection(name: "Brand")
        await s.model.reload()
        #expect(await s.model.undo())
        let back = try #require(s.model.collections.first { $0.id == p })
        #expect(back.name == "Brand 2" && back.paletteIDs == [fuji])
        #expect(s.model.selection == fuji)
        // Audit 1, S29: the move before the delete is the next step back.
        #expect(s.model.undoActionName == "Move palette")
    }

    // MARK: S9 rejected drafts

    @Test func s9ARejectedDraftIsKeptAndComesBack() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        let a = service.add(palette: try CuratorTests.evenFuji("One"), name: "One")
        let b = service.add(palette: try CuratorTests.evenFuji("Two"), name: "Two")
        service.select(b.id)
        #expect(service.reject()?.id == b.id)
        let store = CuratorDraftStore(folder: w.drafts)
        #expect(!store.load().contains { $0.id == b.id })
        #expect(store.rejected().map(\.id) == [b.id], "kept in the hidden trash")
        // In this session: ⌘Z.
        #expect(service.undoReject())
        #expect(service.drafts.map(\.id) == [a.id, b.id] && store.load().contains { $0.id == b.id })
        #expect(store.rejected().isEmpty)

        // Rejected, then a relaunch: the queue does not show it and ⌘Z has nothing (drafts are not in Recently
        // deleted), but the file is kept until the 30-day purge.
        service.select(b.id)
        service.reject()
        let relaunched = w.service()
        #expect(!relaunched.drafts.contains { $0.id == b.id } && !relaunched.canUndoReject)
        #expect(store.rejected().map(\.id) == [b.id])
        #expect(store.purgeRejected(now: Date().addingTimeInterval(29 * 86_400)) == 0)
        #expect(store.rejected().count == 1)
        #expect(store.purgeRejected(now: Date().addingTimeInterval(31 * 86_400)) == 1)
        #expect(store.rejected().isEmpty)
        #expect(try Self.source("App/Services/AppServices.swift").contains("curator.store.purgeRejected()"))
    }

    // MARK: S10 Systemize names

    @Test func s10SystemizeNamesSaveOnClickAwayAndEscRestores() throws {
        let view = try Self.source("App/Systemize/SystemizeInspectorView.swift")
        let field = try #require(view.range(of: "private struct NameField: View {")).lowerBound
        let body = String(view[field...].prefix(2600))
        #expect(body.contains(".onChange(of: focused) { _, now in if !now { commit() } }"))
        #expect(body.contains(".escapeLayer(.field, active: focused)") && body.contains("text = name"))
        #expect(body.contains("guard text != name else { return }"))
    }
}

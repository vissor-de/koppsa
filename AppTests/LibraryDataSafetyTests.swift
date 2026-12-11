import AppKit
import Foundation
import KoppsaLibrary
import KoppsaStore
import Testing
@testable import Koppsa

/// Group 5 of docs/notes/interaction-audit.md: Your library, data safety and curator. Logic only; nothing is put on
/// screen (the save-failure alert and the window are stood in for).
@MainActor @Suite(.serialized) struct LibraryDataSafetyTests {
    typealias Y = YourLibraryTests
    typealias C = CuratorTests

    // MARK: F54: a failed save stops quit and window close

    /// A saver whose saves fail while `failing` is set.
    final class FailingSaver: @unchecked Sendable {
        private let lock = NSLock()
        private var _failing = true
        private var _flushes = 0
        var failing: Bool {
            get { lock.withLock { _failing } }
            set { lock.withLock { _failing = newValue } }
        }
        var flushes: Int { lock.withLock { _flushes } }

        func flush() -> String? {
            lock.withLock {
                _flushes += 1
                return _failing ? "The disk is full." : nil
            }
        }

        var handle: AutosaveHandle {
            AutosaveHandle(noteChange: { _, _ in }, flush: { [self] in self.flush() }, events: AsyncStream { _ in })
        }
    }

    /// An open palette with one unsaved change, over a saver that fails.
    static func unsaved(_ f: OpenPaletteTests.Fixture, _ saver: FailingSaver) async throws -> PaletteSession {
        let session = PaletteSession()
        session.attach(PaletteSession.Environment(store: f.store, naming: f.naming) { _ in saver.handle })
        session.destination = .palette(f.id)
        await session.settled()
        let tone = try #require(session.document?.palette.tones.first)
        #expect(session.apply(.setLock(toneID: tone.id, locked: !tone.locked)))
        #expect(session.hasUnsavedChanges)
        return session
    }

    /// The alert, answered by the test: each answer in turn, every alert kept.
    final class Answers {
        var choices: [SaveFailureAlert.Choice]
        var shown: [SaveFailureAlert] = []
        var onShow: () -> Void = {}
        init(_ choices: [SaveFailureAlert.Choice]) { self.choices = choices }
        func present(_ alert: SaveFailureAlert) -> SaveFailureAlert.Choice {
            shown.append(alert)
            onShow()
            return choices.isEmpty ? .cancel : choices.removeFirst()
        }
    }

    @Test func aFailedSaveOnQuitCancelsTheQuitAndOffersTryAgain() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let saver = FailingSaver()
        let session = try await Self.unsaved(f, saver)
        let sessions = OpenSessions()
        sessions.register(session)

        // Cancel: the quit is cancelled, the change still waits.
        let cancel = Answers([.cancel])
        sessions.presentSaveFailure = { cancel.present($0) }
        let reply = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            #expect(sessions.terminate { c.resume(returning: $0) } == .terminateLater)
        }
        #expect(!reply)
        let alert = try #require(cancel.shown.first)
        #expect(cancel.shown.count == 1)
        #expect(alert.title == "Koppsa couldn\u{2019}t save Analogous")
        #expect(alert.message.hasPrefix("The disk is full."))
        #expect(alert.buttons == ["Try again", "Quit anyway", "Cancel"])
        #expect(session.saveState == .failed("The disk is full."))

        // Try again: the save is retried; it succeeds, so the app quits.
        let retry = Answers([.tryAgain])
        retry.onShow = { saver.failing = false }
        sessions.presentSaveFailure = { retry.present($0) }
        let flushes = saver.flushes
        let retried = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            _ = sessions.terminate { c.resume(returning: $0) }
        }
        #expect(retried && retry.shown.count == 1 && saver.flushes == flushes + 2)

        // Quit anyway: quits with the save still failing.
        saver.failing = true
        let anyway = Answers([.goAnyway])
        #expect(await OpenSessions.saveBeforeLeaving([session], closing: false) { anyway.present($0) })
        #expect(anyway.shown.count == 1)
        // Try again that fails again asks again, once per round.
        let twice = Answers([.tryAgain, .cancel])
        #expect(!(await OpenSessions.saveBeforeLeaving([session], closing: false) { twice.present($0) }))
        #expect(twice.shown.count == 2)
    }

    @Test func severalFailedPalettesAreNamedInOneAlert() {
        let alert = SaveFailureAlert(failures: [("Fuji dawn", "The disk is full."), ("Glacier", "Permission denied.")],
                                     closing: true)
        #expect(alert.title == "Koppsa couldn\u{2019}t save 2 palettes")
        #expect(alert.message.hasPrefix("Fuji dawn: The disk is full.\nGlacier: Permission denied."))
        #expect(alert.buttons == ["Try again", "Close anyway", "Cancel"])
    }

    @Test func closingAWindowAfterAFailedSaveAsksTheSameWay() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let saver = FailingSaver()
        let session = try await Self.unsaved(f, saver)
        let closeGuard = WindowCloseGuard(session: session)
        var closes = 0
        closeGuard.close = { closes += 1 }

        // Cancel: the window stays.
        let cancel = Answers([.cancel])
        closeGuard.present = { cancel.present($0) }
        #expect(!closeGuard.shouldClose())
        #expect(await OpenPaletteTests.eventually { !closeGuard.checking })
        #expect(closes == 0 && cancel.shown.count == 1 && cancel.shown[0].closing)

        // Try again succeeds: the window closes.
        let retry = Answers([.tryAgain])
        retry.onShow = { saver.failing = false }
        closeGuard.present = { retry.present($0) }
        #expect(!closeGuard.shouldClose())
        #expect(await OpenPaletteTests.eventually { closes == 1 })

        // Close anyway closes over a failing save.
        saver.failing = true
        #expect(session.apply(.setLock(toneID: session.document!.palette.tones[0].id,
                                       locked: !session.document!.palette.tones[0].locked)))
        let anyway = Answers([.goAnyway])
        closeGuard.present = { anyway.present($0) }
        #expect(!closeGuard.shouldClose())
        #expect(await OpenPaletteTests.eventually { closes == 2 })

        // Nothing unsaved: closes at once, no alert.
        let none = PaletteSession()
        #expect(WindowCloseGuard(session: none).shouldClose())
    }

    // MARK: F36: Empty and Delete now ask; Restore does not

    @Test func emptyAndDeleteNowDeleteOnlyAfterTheAlert() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!, velvet = s.ids["Velvet night"]!
        #expect(!s.model.canEmptyTrash)
        s.model.askEmptyTrash()
        #expect(s.model.trashConfirm == nil)
        for id in [fuji, glacier, velvet] {
            await s.model.askDelete(id)
            await s.model.confirmDelete()
        }
        #expect(s.model.trash.count == 3 && s.model.canEmptyTrash)

        // Restore: one click, no alert.
        await s.model.restore(velvet)
        let back = await s.store.contains(velvet)
        #expect(s.model.trashConfirm == nil && back)

        // Delete now: the alert names the palette; Cancel (or Esc) deletes nothing.
        s.model.askDeleteNow(fuji)
        let one = try #require(s.model.trashConfirm)
        #expect(one.title == "Delete Fuji dawn permanently?" && one.message == "This can\u{2019}t be undone.")
        #expect(one.confirmTitle == "Delete" && one.ids == [fuji] && !one.emptying)
        #expect(s.model.trash.count == 2)
        let session = PaletteSession(destination: .recentlyDeleted)
        session.yourLibraryModel = s.model
        #expect(EscapeRouter.escape(session))
        #expect(s.model.trashConfirm == nil && s.model.trash.count == 2)
        s.model.askDeleteNow(fuji)
        await s.model.confirmTrashDelete()
        #expect(s.model.trash.map(\.id) == [glacier])

        // Empty: "Delete 1 palette permanently?", then gone.
        s.model.askEmptyTrash()
        let all = try #require(s.model.trashConfirm)
        #expect(all.title == "Delete 1 palette permanently?" && all.emptying)
        #expect(s.model.trash.count == 1)
        s.model.cancelTrashConfirm()
        #expect(s.model.trash.count == 1)
        s.model.askEmptyTrash()
        await s.model.confirmTrashDelete(s.model.trashConfirm)
        let stored = await s.store.trash()
        #expect(s.model.trash.isEmpty && stored.isEmpty && !s.model.canEmptyTrash)
        #expect(YourLibraryTrashConfirm(ids: [fuji, glacier], emptying: true, title: "Delete 2 palettes permanently?")
            .title == "Delete 2 palettes permanently?")
    }

    // MARK: F20, F21: projects

    @Test func projectsRenameUniquelyReorderAndDeleteUndoably() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!
        let a = try #require(await s.model.createProject())
        await s.model.commitProjectRename()
        let b = try #require(await s.model.createProject())
        await s.model.commitProjectRename()
        let c = try #require(await s.model.createProject())
        await s.model.commitProjectRename()
        #expect(s.model.collections.map(\.name) == ["New project", "New project 2", "New project 3"])

        // Rename by double-click or the menu: the inline field; Return saves, Esc cancels.
        s.model.beginProjectRename(a)
        #expect(s.model.renamingProject == a && s.model.projectDraft == "New project")
        s.model.projectDraft = "Lake hours"
        await s.model.commitProjectRename()
        #expect(s.model.renamingProject == nil && s.model.collections[0].name == "Lake hours")
        s.model.beginProjectRename(b)
        s.model.projectDraft = "Something else"
        let session = PaletteSession(destination: .yourLibrary)
        session.yourLibraryModel = s.model
        #expect(EscapeRouter.escape(session))
        #expect(s.model.renamingProject == nil && s.model.collections[1].name == "New project 2")

        // Names: non-empty, unique in any case; a clash gets " 2".
        s.model.beginProjectRename(b)
        s.model.projectDraft = "   "
        await s.model.commitProjectRename()
        #expect(s.model.renamingProject == b && s.model.projectError != nil)
        s.model.projectDraft = "LAKE HOURS"
        await s.model.commitProjectRename()
        #expect(s.model.collections[1].name == "LAKE HOURS 2")
        #expect(s.model.uniqueProjectName("lake hours 2", except: c) == "lake hours 2 2")
        #expect(s.model.uniqueProjectName("Lake hours", except: a) == "Lake hours")

        // Reorder by dragging: kept in the store.
        await s.model.move(fuji, to: c)
        await s.model.move(glacier, to: c)
        await s.model.moveProject(c, to: 0)
        #expect(s.model.collections.map(\.id) == [c, a, b])
        await s.model.moveProject(c, to: 3)
        #expect(s.model.collections.map(\.id) == [a, b, c])
        await s.model.moveProject(a, to: 2)
        #expect(s.model.collections.map(\.id) == [b, a, c])
        let relaunched = s.relaunched()
        await relaunched.reload()
        #expect(relaunched.collections.map(\.id) == [b, a, c])

        // Delete project: the palettes stay; ⌘Z brings it back where it was, with its palettes.
        session.destination = .yourLibrary
        // Audit 1, S29: renames, moves and reorders are steps too.
        #expect(session.yourLibraryCanUndo && s.model.undoActionName == "Move project")
        await s.model.deleteProject(c)
        #expect(s.model.collections.map(\.id) == [b, a])
        let kept = await s.store.contains(fuji), kept2 = await s.store.contains(glacier)
        #expect(kept && kept2)
        #expect(s.model.projectID(of: fuji) == nil && s.model.palettes.count == 5)
        #expect(session.yourLibraryCanUndo && CommandState(session: session).isEnabled(.undo))
        #expect(await s.model.undo())
        #expect(s.model.collections.map(\.id) == [b, a, c])
        #expect(s.model.collections[2].paletteIDs == [fuji, glacier] && s.model.collections[2].name == "New project 3")
        // Then the last project move: back to the order before it.
        #expect(await s.model.undo())
        #expect(s.model.collections.map(\.id) == [a, b, c])
    }

    // MARK: F17: leaving a rename field closes it

    @Test func clickingAwayFromARenameFieldClosesIt() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        // A name the store takes is kept.
        s.model.beginRename(fuji)
        s.model.renameDraft = "Fuji at noon"
        await s.model.endRename()
        let renamed = try await s.store.load(fuji).name
        #expect(s.model.renaming == nil && renamed == "Fuji at noon")
        // One it refuses: the old name stays, and the field still closes.
        s.model.beginRename(fuji)
        s.model.renameDraft = ""
        await s.model.endRename()
        #expect(s.model.renaming == nil && s.model.renameError == nil)
        #expect(try await s.store.load(fuji).name == "Fuji at noon")
        // A project's field too.
        let p = try #require(await s.model.createProject())
        s.model.projectDraft = ""
        await s.model.endProjectRename()
        #expect(s.model.renamingProject == nil && s.model.collections.first { $0.id == p }?.name == "New project")
    }

    // MARK: B93: the id shown is the id written

    @Test func acceptWritesTheShownIDAndATakenIDIsReplacedWithANotice() throws {
        let w = C.World()
        defer { w.cleanUp() }
        // A draft that enters before the repo is chosen gets its id once the library is read.
        try C.makeRepo(w.repo)
        let service = w.service()
        let early = service.add(palette: try C.evenFuji("Early"), name: "Early")
        #expect(early.paletteID == nil && service.queueID(of: early) == "")
        #expect(service.setRepo(w.repo) == .ok)
        #expect(service.queueID(of: early) == "kp-0010")
        let a = try C.tagged(service, "Fuji dawn")
        let b = try C.tagged(service, "Lake hours")
        #expect(a.paletteID == "kp-0011" && b.paletteID == "kp-0012")
        service.select(b.id)
        #expect(service.editor?.queueID == "kp-0012" && service.editor?.fileName == "kp-0012.json")

        // Accepting out of order: each writes its own shown id.
        let url = try #require(try service.accept(today: "2026-12-08"))
        #expect(url.lastPathComponent == "kp-0012.json")
        #expect(try LibraryFolder.load(root: w.repo).palettes["kp-0012.json"]?.id == "kp-0012")
        #expect(service.idNotice == nil)
        // Rejecting a draft leaves its id unused; new drafts never reuse a given id.
        service.select(early.id)
        service.reject()
        let c = try C.tagged(service, "Velvet night")
        #expect(c.paletteID == "kp-0013")

        // Another accept took kp-0011 meanwhile: the next free id is used and named.
        var taken = C.olive
        taken.id = "kp-0011"
        taken.name = "Taken elsewhere"
        try PaletteFileWriter.encode(taken).write(to: w.repo.appendingPathComponent("library/palettes/kp-0011.json"))
        service.select(a.id)
        let moved = try #require(try service.accept(today: "2026-12-08"))
        #expect(moved.lastPathComponent == "kp-0014.json")
        #expect(service.idNotice == "kp-0011 was taken, so Fuji dawn was written as kp-0014.")
        #expect(try LibraryFolder.load(root: w.repo).palettes["kp-0014.json"]?.name == "Fuji dawn")
    }

    // MARK: B86, B110: without a repo, a way to choose it

    @Test func withoutARepoThePromptOffersTheFolderAgain() throws {
        let w = C.World()
        defer { w.cleanUp() }
        let service = w.service()
        #expect(service.needsRepo && service.collectionsEditor() == nil)
        #expect(service.repoPromptText.hasPrefix("Choose the Koppsa repo checkout."))
        // Under the test runner the panel is not shown, so choosing changes nothing.
        #expect(!service.chooseRepo())
        try C.makeRepo(w.repo)
        #expect(service.setRepo(w.repo) == .ok)
        #expect(!service.needsRepo && service.collectionsEditor() != nil)
    }

    // MARK: B104: Merge

    @Test func mergeAddsTheDraftsNewTagsToTheLibraryPalette() throws {
        let w = C.World()
        defer { w.cleanUp() }
        let service = try C.ready(w)
        let draft = service.add(palette: try C.olive.palette(), name: "Olive copy")
        let editor = try #require(service.editor(for: draft.id))
        editor.addTag(.mood, "calm")
        editor.addTag(.season, "autumn")
        service.select(draft.id)
        #expect(service.dashboard?.nearDuplicate?.id == "kp-0005")
        let notice = try service.merge(draft.id)
        #expect(notice == "Olive copy merged into Olive grove, kp-0005: its tags were added.")
        #expect(service.drafts.isEmpty)
        let file = try #require(try LibraryFolder.load(root: w.repo).palettes["kp-0005.json"])
        #expect(file.tags.mood == ["earthy", "warm", "calm"] && file.tags.season == ["autumn"] && file.revision == 2)
        #expect(CuratorService.union(FileTags(mood: ["a"]), FileTags(mood: ["b", "a"])).mood == ["a", "b"])
    }
}

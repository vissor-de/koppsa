import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1, risks part 2 (S37, S38, S40 in the app; S33's trap is in KoppsaEngine's tests, S39 in the store's).
/// Offscreen; no window is shown, and the displays and the desktop picture are fakes.
@MainActor @Suite(.serialized) struct AuditRisks2Tests {
    typealias O = WallpaperOutputTests

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    // MARK: S37

    @Test func s37AFolderDeletedOutsideKoppsaIsSaidOnce() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        let name = try #require(session.document?.name)
        // Moved to the Trash in Finder (the folder goes), then an edit.
        try FileManager.default.removeItem(at: f.root.appendingPathComponent("Palettes/\(f.id.uuidString)"))
        session.apply(.setLock(toneID: session.shown.tones[1].id, locked: true))
        await session.noted()
        #expect(await OpenPaletteTests.eventually {
            if f.clock.sleeping > 0 { f.clock.advance(by: .milliseconds(500)) }
            return session.destination == .start
        })
        // Before the fix the window went to Start without a word.
        #expect(Self.messages(session) == ["\u{201C}\(name)\u{201D} was moved or deleted outside Koppsa."])
        #expect(session.toastCenter.toasts.first?.kind == .info)
    }

    // MARK: S38

    @Test func s38SetAsDesktopFromHomeKeepsAnotherWindowsEdits() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        // Window A holds the editor and has edited the wallpaper, not yet saved.
        let windowA = PaletteSession()
        windowA.wallpapersModel = s.model
        OpenSessions.shared.register(windowA)
        s.editor.apply { $0.name = "Harbour at dusk" }
        // Window B's home, its list read before the edit, sets it as desktop.
        let home = s.env.model()
        home.outputs = s.model.outputs
        await home.reload()
        await home.setDesktop(id, present: s.probe.present)
        #expect(s.probe.toasts.last?.0.title == "Set as desktop on 2 displays")
        await s.editor.flush()
        let stored = try await s.env.wallpapers.load(id).document
        // Before the fix one of the two was lost: the edit (home's stale copy saved) or the record (the editor's save).
        #expect(stored.recipe.name == "Harbour at dusk")
        #expect(stored.desktop.lastSet != nil && stored.desktop.displays == ["Built-in Retina", "Studio Display"])
        withExtendedLifetime(windowA) {}
    }

    @Test func s38WithNoEditorOnlyTheRecordIsWritten() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        s.editor.apply { $0.name = "Saved name" }
        await s.editor.flush()
        s.editor.close()
        s.model.editor = nil
        // Home's list is from before the rename.
        let home = s.env.model()
        home.outputs = s.model.outputs
        await home.reload()
        try await s.env.wallpapers.change(id) { $0.recipe.name = "Renamed elsewhere" }
        await home.setDesktop(id, present: s.probe.present)
        let stored = try await s.env.wallpapers.load(id).document
        #expect(stored.recipe.name == "Renamed elsewhere", "the stale list never writes its recipe")
        #expect(stored.desktop.lastSet != nil)
    }

    // MARK: S40

    @Test func s40AnImageDoorsCancellationsNeverDropACuratorImage() async throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let (extraction, gate) = AuditWrongBehaviourTests.gatedService()
        let service = CuratorService(defaults: w.defaults.store, draftsFolder: w.drafts, extraction: extraction)
        let folder = w.root.appendingPathComponent("import")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for i in 0 ..< 3 {
            let file = try ImageDoorFollowUpTests.bandsFile(shift: i * 9, name: "img\(i).png")
            try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("img\(i).png"))
        }
        let door = try ImageDoorTests.model(extraction)
        let importing = Task { await service.importImages([folder]) }
        await AuditWrongBehaviourTests.waitFor(gate, calls: 1)
        // The Image door, on the same extraction service, opens one photo and then another at once: its own first
        // request is cancelled while the curator's is running.
        let a = try ImageDoorFollowUpTests.bandsFile(shift: 50, name: "a.png")
        let b = try ImageDoorFollowUpTests.bandsFile(shift: 70, name: "b.png")
        let first = Task { await door.open(a) }
        await AuditWrongBehaviourTests.waitFor(gate, calls: 2)
        let second = Task { await door.open(b) }
        await AuditWrongBehaviourTests.waitFor(gate, calls: 3)
        await gate.release()
        await first.value
        await second.value
        let added = await importing.value
        #expect(added == 3 && service.drafts.count == 3, "every image of the import is kept")
        #expect(door.result?.url == b)
    }
}

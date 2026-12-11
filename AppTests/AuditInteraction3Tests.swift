import Foundation
import KoppsaLibrary
import Testing
@testable import Koppsa

/// Audit 2, broken part 3: I19 to I25, and the busy spinner left from I11. Offscreen; no window is shown.
@MainActor @Suite(.serialized) struct AuditInteraction3Tests {
    typealias F = OpenPaletteTests
    typealias C = CuratorTests

    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I11, the busy spinner

    @Test func i11BusyShowsOnlyPastTheDelay() async throws {
        #expect(KMetrics.Library.openingDelay == .milliseconds(150))
        // A quick open: the delay never runs out, so no spinner, ever.
        let quick = DelayedBusy<String>(delay: .milliseconds(150))
        quick.sleep = { _ in try? await Task.sleep(for: .seconds(60)) }
        let quickResult = await quick.run("kp-1") { () async -> Int in
            #expect(quick.running == "kp-1" && quick.shown == nil)
            return 1
        }
        #expect(quickResult == 1 && quick.shown == nil && quick.running == nil)

        // A slow open: past the delay, the spinner shows; a second open meanwhile does not start; gone after.
        let slow = DelayedBusy<String>(delay: .milliseconds(150))
        slow.sleep = { _ in }
        let slowResult = await slow.run("kp-2") { () async -> Bool in
            let shown = await F.eventually { slow.shown == "kp-2" }
            let second = await slow.run("kp-3") { true }
            return shown && second == nil
        }
        #expect(slowResult == true && slow.shown == nil && slow.running == nil)

        let inspector = try Self.source("App/Library/LibraryInspector.swift")
        #expect(inspector.contains("if model.busyID == id {\n                ProgressView().controlSize(.small)"))
    }

    // MARK: I19

    @Test func i19CopyPathSaysCopied() throws {
        #expect(CopiedLabel.title(copied: true, idle: "Copy path") == "Copied")
        #expect(CopiedLabel.title(copied: false, idle: "Copy path") == "Copy path")
        #expect(CopiedLabel.shown == .milliseconds(1500))
        let dialogs = try Self.source("App/Export/ExportDialogs.swift")
        #expect(dialogs.contains("Text(CopiedLabel.title(copied: pathCopied, idle: \"Copy path\"))"))
    }

    // MARK: I20

    @Test func i20AFailedPresetDeleteIsSaid() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        #expect(await session.saveExportPreset("Website tokens") == nil)
        let id = try #require(session.exportPresetID)
        // The store loses it first (another window), so the delete is refused.
        try await f.store.removePreset(id, from: f.id)
        #expect(await session.deleteExportPreset() != nil)
        let messages = session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
        #expect(messages.contains("Couldn’t delete the preset"))
    }

    // MARK: I21

    @Test func i21EscClosesTheWallpaperFolderErrorFirst() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model, _) = try await WallpaperTests.editing(env)
        model.folderError = WallpaperFolderError(path: "/Volumes/Locked", total: 1, denied: true)
        #expect(EscapeRouter.escape(session))
        #expect(model.folderError == nil)
    }

    // MARK: I22

    @Test func i22CuratorKeysOnlyWhenTheyDoSomething() throws {
        typealias K = CuratorKey
        // No draft, no suggestion, or something over the window: Tab and Space go on.
        #expect(!K.takes(.nextSuggestion, renaming: false, hasEditor: false, hasSuggestions: false, overlayOpen: false))
        #expect(!K.takes(.toggleSuggestion, renaming: false, hasEditor: true, hasSuggestions: false, overlayOpen: false))
        #expect(!K.takes(.nextSuggestion, renaming: false, hasEditor: true, hasSuggestions: true, overlayOpen: true))
        #expect(!K.takes(.accept, renaming: false, hasEditor: false, hasSuggestions: false, overlayOpen: false))
        #expect(!K.takes(.next, renaming: true, hasEditor: true, hasSuggestions: true, overlayOpen: false))
        #expect(K.takes(.nextSuggestion, renaming: false, hasEditor: true, hasSuggestions: true, overlayOpen: false))
        #expect(K.takes(.next, renaming: false, hasEditor: false, hasSuggestions: false, overlayOpen: false))
        let view = try Self.source("App/Curator/CuratorView.swift")
        #expect(view.contains("guard CuratorKey.takes(action, renaming: renaming, hasEditor: editor != nil,"))
    }

    // MARK: I23

    @Test func i23ARenameEndsOnEscOnAClickAwayAndOnAnotherDraft() throws {
        let card = try Self.source("App/Curator/CuratorEditorView.swift")
        #expect(card.contains(".escapeLayer(.field, active: renaming) {"))
        #expect(card.contains("if !now, renaming { renaming = false; onRenameDone() }"))
        #expect(card.contains("nameBefore = editor.name\n                            nameFocused = true"))
        let view = try Self.source("App/Curator/CuratorView.swift")
        #expect(view.contains(".onChange(of: service.selectedID) { if renaming { renaming = false; focused = true } }"))
    }

    // MARK: I24

    @Test func i24CuratorFailuresAreSaid() async throws {
        let w = C.World()
        defer { w.cleanUp() }
        try FileManager.default.createDirectory(at: w.images, withIntermediateDirectories: true)
        try Data("not an image".utf8).write(to: w.images.appendingPathComponent("notes.txt"))
        let service = w.service()
        var notices = [String]()
        // Audit 2, I66: failures go to the error toast.
        service.onError = { notices.append($0) }
        #expect(await service.importImages([w.images]) == 0)
        #expect(notices == ["Couldn’t find an image to import"])

        #expect(CuratorService.importNotice(added: 3, failed: 0, images: 3) == nil)
        #expect(CuratorService.importNotice(added: 2, failed: 1, images: 3) == "Imported 2 drafts. Couldn’t read 1 image.")
        #expect(CuratorService.importNotice(added: 0, failed: 2, images: 2) == "Couldn’t read 2 images.")
        let view = try Self.source("App/Curator/CuratorView.swift")
        for text in ["service.report(CuratorService.publishFailed, error)", "service.report(CuratorService.acceptFailed, error)",
                     "service.report(CuratorService.mergeFailed, error)"] {
            #expect(view.contains(text))
        }
        #expect(!view.contains("AppServices.log.error(\"Curator"))
    }

    // MARK: I25

    @Test func i25UnsavedCollectionsSurviveAVisitElsewhere() throws {
        let w = C.World()
        defer { w.cleanUp() }
        try C.makeRepo(w.repo)
        let service = w.service()
        #expect(service.setRepo(w.repo) == .ok)
        let first = try #require(service.openCollectionsEditor())
        // Nothing changed: coming back reads the file again.
        #expect(service.openCollectionsEditor() !== first)
        let editing = try #require(service.openCollectionsEditor())
        let id = editing.create(title: "Night walks")
        // Changed: coming back finds the same edits.
        let again = try #require(service.openCollectionsEditor())
        #expect(again === editing && again.collections.contains { $0.id == id })

        let view = try Self.source("App/Curator/CollectionsEditorView.swift")
        #expect(view.contains("if looked { CuratorRepoPrompt(service: service)"))
        #expect(view.contains("Button { created = model.create(title: \"New collection\") }"))
    }
}

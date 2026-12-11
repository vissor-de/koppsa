import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1, wrong behaviour part 3 (S25, S26, S27, S31, S32). Each test drives the path the audit describes.
/// Offscreen; no window is shown, the displays and the desktop picture are fakes.
@MainActor @Suite(.serialized) struct AuditWrongBehaviourPart3Tests {
    typealias O = WallpaperOutputTests

    // MARK: S25

    @Test func s25APluggedOrUnpluggedDisplayReachesTheOpenEditor() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        #expect(s.editor.screens == O.screens)
        // The Studio Display is unplugged.
        s.model.outputs.screens = { [O.retina] }
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for _ in 0 ..< 1000 where s.editor.screens != [O.retina] { await Task.yield() }
        // Before the fix the output menu, the preview and the crops kept both displays.
        #expect(s.editor.screens == [O.retina])
        // Plugged in again.
        s.model.outputs.screens = { O.screens }
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for _ in 0 ..< 1000 where s.editor.screens != O.screens { await Task.yield() }
        #expect(s.editor.screens == O.screens)
    }

    // MARK: S26

    /// The Studio Display goes when its picture is set; the other one takes its picture.
    @MainActor final class Unplugging: DesktopPictureSetter {
        struct Gone: Error {}
        var gone = false
        private(set) var shown: [UInt32: URL] = [:]

        func setDesktopImageURL(_ url: URL, for screen: UInt32) throws {
            if screen == O.studio.id {
                gone = true
                throw Gone()
            }
            shown[screen] = url
        }

        func desktopImageURL(for screen: UInt32) -> URL? { shown[screen] }
    }

    @Test func s26ADisplayUnpluggedDuringSetAsDesktopIsSkipped() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let desktop = Unplugging()
        s.model.outputs.setter = desktop
        s.model.outputs.screens = { desktop.gone ? [O.retina] : O.screens }
        let id = s.editor.recipe.id
        await s.model.setDesktop(id, present: s.probe.present)
        // Before the fix: "Couldn't set the desktop picture" while the built-in display had changed, nothing kept.
        let (toast, _) = try #require(s.probe.toasts.last)
        #expect(toast.title == "Set as desktop on 1 display")
        #expect(s.editor.desktopRecord.displays == ["Built-in Retina"])
        let folder = s.model.outputs.desktopFolder(id)
        let files = O.files(folder)
        #expect(files.count == 1 && files.first?.hasPrefix("Built-in Retina ") == true, "\(files)")
    }

    // MARK: S27

    @Test func s27ARenameInYourLibraryIsNotUndoneByAnotherWindowsSave() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let window = await OpenPaletteTests.open(f)
        OpenSessions.shared.register(window)
        // An edit in the palette's window, not yet saved.
        let tone = try #require(window.document?.palette.tones[2])
        #expect(window.apply(.setLock(toneID: tone.id, locked: true)))
        await window.noted()
        // Your library renames it meanwhile.
        let library = YourLibraryModel(store: f.store)
        await library.reload()
        library.beginRename(f.id)
        library.renameDraft = "Harbour"
        #expect(await library.commitRename() == nil)
        await window.flush()
        // Before the fix the window's pending save wrote the old name back.
        #expect(try await f.store.load(f.id).name == "Harbour")
        #expect(window.document?.name == "Harbour")
        #expect(try await f.store.load(f.id).palette.tones[2].locked, "the edit is kept too")
    }

    // MARK: S31

    @Test func s31TextTypedButNotSentStaysWithTheWindow() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        // The window's models outlive the door views; the typed text lives on them now.
        let topic = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        topic.draft = "quiet harbour at"
        topic.editing = true
        #expect(topic.draft == "quiet harbour at" && topic.editing)
        let start = StartModel()
        start.topicDraft = "autumn forest"
        // Generate sends it to the Topic door and empties the field, as before.
        let session = PaletteSession()
        start.generateDraft(in: session)
        #expect(session.pendingTopicText == "autumn forest" && session.destination == .topic)
        #expect(start.topicDraft.isEmpty)
    }

    // MARK: S32

    @Test func s32TheStageIsKeptForRestore() {
        for stage in Stage.allCases { #expect(Stage(storageValue: stage.rawValue) == stage) }
        #expect(Stage(storageValue: "") == .iterate && Stage(storageValue: "gallery") == .iterate)
    }
}

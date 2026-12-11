import AppKit
import Foundation
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, broken part 2: I11 to I18. Offscreen; no window is shown, and the clipboard is a private pasteboard.
@MainActor @Suite(.serialized) struct AuditInteraction2Tests {
    typealias F = OpenPaletteTests

    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    // MARK: I11

    @Test func i11AFailedLibraryOpenSaysSo() async throws {
        let model = try await LibraryTests.model()
        let session = PaletteSession()
        let collection = try #require(model.catalog.facetCollections().first?.collections.first)
        let id = try #require(model.catalog.ids(in: collection.ref).first)
        #expect(await model.openOrReport(id, factory: nil, session: session) == false)
        #expect(Self.messages(session) == [DoorFailure.open])
        // Every Open goes through it: the grid, the inspector and the command palette.
        for path in ["App/Library/LibraryView.swift", "App/Library/LibraryInspector.swift", "App/Shell/ShellView.swift"] {
            #expect(try Self.source(path).contains("openOrReport(id, factory: services.factory, session: session)"), "\(path)")
        }
    }

    // MARK: I12

    @Test func i12AFileTheDoorCannotReadShowsWhyAndAFolderIsTurnedAway() async throws {
        let model = try ImageDoorTests.model()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-i12-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(await model.dropped(URL(fileURLWithPath: folder.path, isDirectory: true)) == false)
        #expect(model.unreadable == nil && model.result == nil)
        let psd = folder.appendingPathComponent("Layers.psd")
        try Data("8BPS not really".utf8).write(to: psd)
        #expect(await model.dropped(psd))
        #expect(await F.eventually { model.unreadable != nil }, "screen 34, not nothing")
    }

    // MARK: I13

    @Test func i13ShowAllTipsBringsTheNoticeBackInOpenWindows() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let topic = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        topic.dismissNotice()
        #expect(topic.noticeDismissed)
        AppSettings(defaults: f.defaults).showAllTipsAgain()
        #expect(await F.eventually { !topic.noticeDismissed })
        // Another window's settings (other defaults) leave it alone.
        topic.dismissNotice()
        AppSettings(defaults: UserDefaults(suiteName: "koppsa-i13-\(UUID().uuidString)")!).showAllTipsAgain()
        try await Task.sleep(for: .milliseconds(50))
        #expect(topic.noticeDismissed)
        #expect(SettingsCopy.all.contains(SettingsCopy.tipsShownAgain))
    }

    // MARK: I14

    @Test func i14ATypedNameIsSavedWhenTheFieldGoes() throws {
        #expect(SystemizeNameLeave.saves(text: "text.quiet", name: "text.muted", committed: nil))
        #expect(!SystemizeNameLeave.saves(text: "text.muted", name: "text.muted", committed: nil), "nothing typed")
        #expect(!SystemizeNameLeave.saves(text: "text.quiet", name: "text.muted", committed: "text.quiet"), "saved once")
        #expect(!SystemizeNameLeave.saves(text: "  ", name: "text.muted", committed: nil))
        let view = try Self.source("App/Systemize/SystemizeInspectorView.swift")
        #expect(view.contains(".onDisappear { if editable, SystemizeNameLeave.saves(text: text, name: name, committed: committed) { _ = rename(text) } }"))
    }

    // MARK: I15

    @Test func i15TheRoleShuffleHeaderDoesNotClose() throws {
        let view = try Self.source("App/Apply/ApplyView.swift")
        let header = try #require(view.range(of: "RoleShuffleButton(title: \"Shuffle again\")"))
        let close = try #require(view.range(of: ".onTapGesture { session.closeRoleShuffle() }"))
        let between = String(view[header.upperBound..<close.lowerBound])
        #expect(between.contains(".contentShape(Rectangle())\n            .onTapGesture {}"))
    }

    // MARK: I16

    @Test func i16TheRoleUnderADragIsRinged() throws {
        #expect(RoleDropTarget.after(nil, role: .accent, isTargeted: true) == .accent)
        #expect(RoleDropTarget.after(.accent, role: .surface, isTargeted: true) == .surface)
        #expect(RoleDropTarget.after(.surface, role: .accent, isTargeted: false) == .surface, "a late leave")
        #expect(RoleDropTarget.after(.surface, role: .surface, isTargeted: false) == nil)
        #expect(try Self.source("App/Apply/ApplyView.swift").contains("} isTargeted: { over in"))
    }

    // MARK: I17

    @Test func i17ImageActionsSayWhyTheyDoNothing() async throws {
        let model = try ImageDoorTests.model()
        #expect(model.resampleUnavailableReason == "Open an image first" && !model.canResample)
        let board = NSPasteboard(name: NSPasteboard.Name("koppsa-i17-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("not a picture", forType: .string)
        var said = [String]()
        #expect(await model.paste(from: board) { said.append($0) } == false)
        #expect(said == [ImageDoorModel.noImageOnClipboard])
        #expect(ImageDoorModel.pasted(board) == .nothing)
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains(".disabled(!model.canResample)") && view.contains("case \"r\" where model.canResample:"))
    }

    @Test func i17EveryToneLockedMeansNoResample() async throws {
        let model = try ImageDoorTests.model()
        await model.open(try ImageDoorFollowUpTests.bandsFile(shift: 0, name: "i17.png"))
        #expect(await F.eventually { model.result != nil })
        #expect(model.canResample)
        for tone in model.tones where !tone.locked { await model.toggleLock(tone.id) }
        #expect(model.resampleUnavailableReason == "Every tone is locked")
    }

    // MARK: I18

    @Test func i18TwoExportsAtOnceWriteOnce() async throws {
        let s = try await ExportWriteTests.open()
        defer { s.cleanUp() }
        await s.session.chooseExportDestination()
        let before = s.bookmarks.starts
        await s.session.exportNow()
        let one = s.bookmarks.starts - before
        #expect(one > 0)
        s.session.closeExportFlow()
        let start = s.bookmarks.starts
        let session = s.session
        let first = Task { await session.exportNow() }
        let second = Task { await session.exportNow() }
        await first.value
        await second.value
        #expect(s.bookmarks.starts - start == one, "the second click waits for the first")
        #expect(!s.session.isExporting)
    }
}

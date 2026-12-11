import AppKit
import KoppsaTokens
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, broken part 1: I2, I3, I4, I6, I7, I8, I9, I10. Offscreen; no window is shown.
@MainActor @Suite(.serialized) struct AuditInteraction1Tests {
    typealias F = OpenPaletteTests

    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: I2

    @Test func i2NoErrorWhileTheWindowIsStillLoading() throws {
        #expect(MainArea.missingModelText("Library", ready: false) == nil, "the empty panel while loading")
        #expect(MainArea.missingModelText("Library", ready: true)?.title == "Library is not available")
        // The window says it is ready only once its models are built.
        let shell = try Self.source("App/Shell/ShellView.swift")
        let built = try #require(shell.range(of: "harmony = HarmonyDoorModel("))
        let ready = try #require(shell.range(of: "        ready = true\n"))
        #expect(built.upperBound < ready.lowerBound)
    }

    // MARK: I3, I4 (one rule: who has the single keys)

    @Test func i4AControlsOwnKeyRunKeepsTheKeys() {
        let keys = KControlKeys()
        keys.markHandled()
        // Tab to a dial, an arrow: its commit does not send the keys back to the page.
        #expect(!PageKeys.reclaims(textHasFocus: false, controlHasKeys: keys.controlHasKeys))
        // A key the control did not take moves them on.
        keys.observe(.keyDown)
        #expect(PageKeys.reclaims(textHasFocus: false, controlHasKeys: keys.controlHasKeys))
        #expect(!PageKeys.reclaims(textHasFocus: true, controlHasKeys: false))
    }

    @Test func i3AClickOrDragOnAControlHandsTheKeysBack() throws {
        let keys = KControlKeys()
        keys.markHandled()
        keys.observe(.leftMouseDown)
        #expect(PageKeys.reclaims(textHasFocus: false, controlHasKeys: keys.controlHasKeys))
        keys.markHandled()
        keys.observe(.scrollWheel)
        #expect(PageKeys.reclaims(textHasFocus: false, controlHasKeys: keys.controlHasKeys))
        // The wallpaper editor takes its keys back after a change, as Iterate does; every keyed control marks its run.
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains(".onChange(of: editor.cursor) {"))
        #expect(editor.contains("PageKeys.reclaims(textHasFocus: CommandRouter.textHasFocus) { focused = true }"))
        for control in ["Controls/KCompactRuler.swift", "Controls/KRuler.swift", "Controls/KDial.swift",
                        "Controls/KToneTrack.swift", "Wheels/KHarmonyWheel.swift", "Controls/KToggle.swift",
                        "Controls/KSegmented.swift"] {
            #expect(try Self.source("App/DesignSystem/" + control).contains("KControlKeys.mark()"), "\(control)")
        }
        #expect(try Self.source("App/Shell/ShellView.swift").contains("KControlKeys.shared.install()"))
    }

    // MARK: I6

    @Test func i6CompareClosesWhenTheStageChanges() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.compareOpen = true
        session.stage = .apply
        #expect(!session.compareOpen, "Apply draws its own inspector")
        session.stage = .iterate
        #expect(!session.compareOpen)
    }

    // MARK: I7

    @Test func i7KeysGoToAnOpenFilterMenu() {
        typealias K = LibraryMenuKeys
        #expect(K.route(.downArrow, row: nil, count: 4) == .highlight(0))
        #expect(K.route(.downArrow, row: 1, count: 4) == .highlight(2))
        #expect(K.route(.downArrow, row: 3, count: 4) == .highlight(3))
        #expect(K.route(.upArrow, row: 2, count: 4) == .highlight(1))
        #expect(K.route(.upArrow, row: 0, count: 4) == .highlight(0))
        #expect(K.route(.return, row: 2, count: 4) == .pick(2))
        // Nothing reaches the grid behind the menu.
        #expect(K.route(.space, row: 2, count: 4) == .swallow)
        #expect(K.route(.leftArrow, row: 2, count: 4) == .swallow)
        #expect(K.route(.return, row: nil, count: 4) == .swallow)
    }

    // MARK: I8

    @Test func i8UpAndDownMoveThroughTheTokens() async throws {
        let (f, session) = try await SystemizeTests.open()
        defer { f.cleanUp() }
        let system = try SystemizeTests.tokens(session)
        let tokens = system.semantic.map(\.id)
        session.selectToken(tokens[1])
        session.perform(.move(.down))
        #expect(session.systemizeSelection == .token(tokens[2]))
        session.perform(.move(.up))
        session.perform(.move(.up))
        #expect(session.systemizeSelection == .token(tokens[0]))
        session.perform(.move(.up))
        #expect(session.systemizeSelection == .token(tokens[0]))
        session.perform(.move(.right))
        #expect(session.systemizeSelection == .token(tokens[0]), "left and right have nowhere to go")
        session.selectRamp(system.ramps[1].id)
        session.perform(.move(.down))
        #expect(session.systemizeSelection == .step(StepRef(rampID: system.ramps[1].id, step: 0)))
    }

    // MARK: I9

    @Test func i9SystemizeTakesItsKeysBackWhenNewTokenCloses() throws {
        let view = try Self.source("App/Systemize/SystemizeView.swift")
        #expect(view.contains(".onChange(of: session.newTokenShown == nil) { _, closed in if closed { focused = true } }"))
    }

    // MARK: I10

    @Test func i10ReturnRestoresThePreviewOnEveryStage() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Group11Tests.changed(f)
        await session.openHistory()
        let earlier = try #require(session.historyPanel?.entries.first { !$0.isCurrent })
        session.previewHistory(earlier.id)
        for stage in Stage.allCases {
            session.stage = stage
            #expect(ReturnRouter.restoresPreview(session, textHasFocus: false), "\(stage)")
        }
        #expect(!ReturnRouter.restoresPreview(session, textHasFocus: true), "a field keeps its Return")
        session.commandPaletteOpen = true
        #expect(!ReturnRouter.restoresPreview(session, textHasFocus: false), "nothing behind a sheet")
        session.commandPaletteOpen = false
        session.stage = .apply
        #expect(ReturnRouter.handle(session))
        #expect(await OpenPaletteTests.eventually { session.historyPreviewID == nil })
    }
}

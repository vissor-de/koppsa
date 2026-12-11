import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, Visar's decisions part 1: I1, I5, I16, I20, I28, I35, I42 and I46. Offscreen; no window is shown,
/// nothing is rendered.
@MainActor @Suite(.serialized) struct AuditDecisions1Tests {
    typealias F = OpenPaletteTests
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I1

    @Test func i1AControlTakesOnlyAScrollThatBeganOverIt() {
        var claim = KScrollClaim()
        func take(_ phase: KScrollClaim.Phase, momentum: Bool, hovering: Bool, at time: TimeInterval) -> Bool {
            claim.take(phase, momentum: momentum, hovering: hovering, at: time)
        }
        // Scrolling the inspector: the gesture began elsewhere, so passing over the ruler never takes it.
        #expect(!take(.began, momentum: false, hovering: false, at: 0))
        #expect(!take(.changed, momentum: false, hovering: true, at: 0.1))
        #expect(!take(.ended, momentum: false, hovering: true, at: 0.2))
        // Momentum always scrolls the inspector.
        #expect(!take(.changed, momentum: true, hovering: true, at: 0.3))
        // A gesture that began on the ruler is the ruler's to its end, even if the pointer drifts off.
        #expect(take(.began, momentum: false, hovering: true, at: 1))
        #expect(take(.changed, momentum: false, hovering: false, at: 1.1))
        #expect(take(.ended, momentum: false, hovering: false, at: 1.2))
        #expect(!take(.changed, momentum: true, hovering: true, at: 1.3))
        #expect(!claim.owning)
        // A mouse wheel: notches close together are one gesture, owned by where the first one was.
        #expect(!take(.wheel, momentum: false, hovering: false, at: 5))
        #expect(!take(.wheel, momentum: false, hovering: true, at: 5.1))
        #expect(take(.wheel, momentum: false, hovering: true, at: 5.1 + KScrollClaim.wheelGap + 0.1))
    }

    // MARK: I5

    @Test func i5SeveralSelectedTonesShowThePaletteInspector() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        session.show(.iterate)
        let tones = session.shown.tones
        session.select(tones[0].id)
        session.select(tones[1].id, adding: true)
        #expect(session.selection.count == 2)
        #expect(session.toneInspector == nil && session.paletteInspector != nil)
        // Keep split selects only the first new tone, so the tone inspector shows it.
        session.select(tones[0].id)
        session.beginSplit()
        #expect(session.keepSplit())
        #expect(session.selection.count == 1 && session.toneInspector != nil)
    }

    // MARK: I16

    @Test func i16ARoleCardIsAButtonWhoseMenuOpensOnClick() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let menu = RoleMenu.make(session: session, role: .accent)
        let titles = menu.items.filter { !$0.isSeparatorItem }.map(\.title)
        #expect(titles == session.roleChoices(for: .accent).map(\.name) + ["Reset roles"])
        #expect(menu.items.filter { $0.state == .on }.count == 1)
        let view = try Self.source("App/Apply/ApplyView.swift")
        let bar = try #require(view.range(of: "struct RoleBar: View {"))
        let body = view[bar.lowerBound...].prefix(2400)
        #expect(!body.contains("Menu {") && body.contains("openMenu(item.role)"))
        #expect(body.contains(".draggable(session.roleDragText(item.role))"))
    }

    // MARK: I20

    @Test func i20CommandZBringsADeletedPresetBack() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        #expect(await session.saveExportPreset("Website tokens") == nil)
        let id = try #require(session.exportPresetID)
        #expect(await session.deleteExportPreset() == nil)
        #expect(session.exportPresetID == nil && session.exportUndoName == PaletteSession.deletePresetStep)
        #expect(try await f.store.load(f.id).presets.isEmpty)
        #expect(session.undoExportSettings())
        await session.exportSettled()
        #expect(try await f.store.load(f.id).presets.map(\.id) == [id])
        #expect(session.exportPresetID == id && session.exportScreen?.presetName == "Website tokens")
        // ⇧⌘Z deletes it again.
        #expect(session.redoExportSettings())
        await session.exportSettled()
        #expect(try await f.store.load(f.id).presets.isEmpty && session.exportPresetID == nil)
    }

    // MARK: I28

    @Test func i28TheLibraryInspectorStaysOnNoResults() async throws {
        let model = try await LibraryTests.model()
        await model.setQuery("zzzzzz")
        #expect(model.showsNoResults && model.selectedDetail == nil)
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("guard let library else { return true }\n            return library.similar == nil"))
        let inspector = try Self.source("App/Library/LibraryInspector.swift")
        #expect(inspector.contains("} else if model.showsNoResults {\n            LibraryNoResultsInspector("))
        #expect(LibraryNoResultsInspector.heading == "No palette selected")
        #expect(!LibraryNoResultsInspector.help.contains("\u{2014}"))
    }

    // MARK: I35

    @Test func i35TheSeedFieldAppliesWholeHexLiveAndTheRestAfterAPause() async throws {
        let model = SeedDoorModel()
        model.sleep = { _ in try await Task.sleep(for: .seconds(3600)) }
        let start = model.seed
        // On the way to #1f40b6, "#1f4" and "#1f40" are colours too, but nothing flashes.
        model.setText("#1f4")
        model.setText("#1f40")
        #expect(model.seed == start && model.error == nil)
        model.setText("#1f40b6")
        #expect(model.seed == OKLCH(RGB(hex: "#1f40b6")!))
        // Other forms wait for the pause, or Return.
        model.setText("oklch(60% 0.12 140)")
        #expect(model.seed == OKLCH(RGB(hex: "#1f40b6")!))
        model.commit()
        #expect(model.seed == OKLCH(L: 0.60, C: 0.12, h: 140))
        // Invalid text keeps the colour and marks the field once it settles.
        model.setText("not a colour")
        model.commit()
        #expect(model.error == SeedDoorModel.unreadable && model.seed == OKLCH(L: 0.60, C: 0.12, h: 140))
        // The pause itself applies.
        model.sleep = { _ in }
        model.setText("red")
        #expect(await OpenPaletteTests.eventually { model.seed != OKLCH(L: 0.60, C: 0.12, h: 140) })
        #expect(SeedDoorModel.settleDelay == .milliseconds(400))
        #expect(SeedDoorModel.appliesLive("1F40B6AA") && !SeedDoorModel.appliesLive("#1f4"))
    }

    // MARK: I42

    @Test func i42ProblemToastsStayUntilClosed() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await WallpaperTests.editing(env)
        editor.show(WallpaperToast(kind: .problem, title: "Use 4096 × 4096", button: "Use"))
        #expect(editor.toast != nil && !editor.toastTimer.isRunning)
        editor.show(WallpaperToast(kind: .done, title: "Exported"))
        #expect(editor.toastTimer.isRunning)
        editor.show(WallpaperToast(kind: .problem, title: "Open Desktop settings"))
        editor.closeToast()
        #expect(editor.toast == nil)
        let view = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(view.contains("close: shown.toast.kind == .problem ? { editor.closeToast() } : nil"))
        let toast = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        #expect(toast.contains("Button(action: close) { Icon(.x, size: KMetrics.Button.iconSize)"))
    }

    // MARK: I46

    @Test func i46ImageCoverageGoesUnderTheNameWhenItWouldCutIt() throws {
        #expect(!ImageCardText.mayStack(toneCount: 6) && ImageCardText.mayStack(toneCount: 7))
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains("cardRow(cards, text: .fitted)\n                            cardRow(cards, text: .stacked)"))
        #expect(view.contains("name.lineLimit(1).fixedSize()"))
    }
}

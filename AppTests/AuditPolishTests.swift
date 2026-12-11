import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, the last Polish entries: I73, I74, I77, I78, I79, I80, I81, I82, I83, I86, I87, I88, one test each.
/// Offscreen only: no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditPolishTests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I73

    @Test func i73AStepperAtItsLimitIsDisabled() throws {
        let ruler = try Self.source("App/DesignSystem/Controls/KRuler.swift")
        #expect(ruler.contains("button(.minus, decreaseLabel, decrease, enabled: canDecrease)"))
        #expect(ruler.contains(".disabled(!enabled)\n        .opacity(KMetrics.Control.opacity(enabled: enabled))"))
        #expect(ruler.contains("canDecrease: model.value > model.range.lowerBound"))
        let inspector = try Self.source("App/Wallpapers/WallpaperInspectorView.swift")
        #expect(inspector.contains("canDecrease: value > range.lowerBound, canIncrease: value < range.upperBound)"))
    }

    // MARK: I74

    @Test func i74AReleaseOutsideCancelsAndTheKnobSlidesOnSpace() throws {
        let size = CGSize(width: 40, height: 22)
        #expect(KPress.releasedInside(CGPoint(x: 20, y: 11), size: size))
        #expect(!KPress.releasedInside(CGPoint(x: 60, y: 11), size: size))
        #expect(!KPress.releasedInside(CGPoint(x: 20, y: -4), size: size))
        let segmented = try Self.source("App/DesignSystem/Controls/KSegmented.swift")
        #expect(segmented.contains("KPress.releasedInside(v.location, size: size) { choose() }"))
        let toggle = try Self.source("App/DesignSystem/Controls/KToggle.swift")
        #expect(toggle.contains("KPress.releasedInside(v.location, size: size) { configuration.isOn.toggle() }"))
        #expect(toggle.contains(".animation(KInteraction.motion(reduceMotion: reduceMotion), value: configuration.isOn)"))
    }

    // MARK: I77

    @Test func i77ThePaletteMenuRefreshesAndTakesTheKeys() throws {
        typealias P = WallpaperPaletteMenu
        #expect(P.moved(nil, by: 1, count: 4) == 0)
        #expect(P.moved(nil, by: -1, count: 4) == 3)
        #expect(P.moved(3, by: 1, count: 4) == 3)
        #expect(P.moved(0, by: -1, count: 4) == 0)
        #expect(P.moved(nil, by: 1, count: 0) == nil)
        var lists = WallpaperPaletteMenuLists()
        let a = WallpaperPaletteChoice(source: .yours(UUID()), name: "Dune", hex: [], detail: "this window")
        let b = WallpaperPaletteChoice(source: .yours(UUID()), name: "Moss", hex: [], detail: "2 h")
        lists.open = [a]
        lists.recent = [b]
        #expect(P.shownChoices(page: .main, query: "", lists: lists).map(\.name) == ["Dune", "Moss"])
        let menu = try Self.source("App/Wallpapers/WallpaperPaletteMenu.swift")
        // Read again just before it opens (the popover itself changes nothing after it shows).
        #expect(try Self.source("App/Wallpapers/WallpaperEditorView.swift").contains("model.openPaletteMenu(session: session) { paletteMenuOpen = true }"))
        #expect(try Self.source("App/Wallpapers/WallpapersHomeView.swift").contains("model.openPaletteMenu(session: session) { picking = true }"))
        #expect(menu.contains(".onSubmit { pickHighlighted() }"))
        #expect(menu.contains(".onKeyPress(.downArrow) { move(1); return .handled }"))
    }

    // MARK: I78

    @Test func i78SavedJustNowMovesOn() throws {
        let saved = Date(timeIntervalSinceReferenceDate: 1_000_000)
        #expect(PaletteInspectorView.savedText(saved: saved, now: saved.addingTimeInterval(20)) == "Saved just now")
        let later = PaletteInspectorView.savedText(saved: saved, now: saved.addingTimeInterval(180))
        #expect(later.hasPrefix("Saved ") && later != "Saved just now")
        #expect(PaletteInspectorView.savedRefresh == 30)
        #expect(try Self.source("App/Iterate/ToneSelectedViews.swift")
            .contains("TimelineView(.periodic(from: .now, by: Self.savedRefresh))"))
    }

    // MARK: I79

    @Test func i79TheColourMapDeselectsOnEmptySpaceAndShowsItsCursors() throws {
        let free = ColourMapDot(id: UUID(), centre: CGPoint(x: 50, y: 50), radius: 8, colour: OKLCH(L: 0.6, C: 0.1, h: 40))
        let held = ColourMapDot(id: UUID(), centre: CGPoint(x: 120, y: 50), radius: 8, colour: OKLCH(L: 0.6, C: 0.1, h: 200))
        let dots = [free, held]
        #expect(ColourMapCursor.at(CGPoint(x: 52, y: 50), dots: dots, locked: [held.id], dragging: nil) == .open)
        #expect(ColourMapCursor.at(CGPoint(x: 120, y: 52), dots: dots, locked: [held.id], dragging: nil) == .notAllowed)
        #expect(ColourMapCursor.at(CGPoint(x: 90, y: 90), dots: dots, locked: [held.id], dragging: nil) == .none)
        #expect(ColourMapCursor.at(.zero, dots: dots, locked: [], dragging: true) == .closed)
        #expect(ColourMapCursor.open.cursor == .openHand && ColourMapCursor.notAllowed.cursor == .operationNotAllowed)
        #expect(try Self.source("App/Iterate/ColourMap.swift").contains("session.clickEmptySpace()"))
    }

    // MARK: I80

    @Test func i80InlineRenamesFocusOnceTheFieldIsThere() throws {
        for (path, focus) in [("App/Iterate/CompareView.swift", "nameFocused"), ("App/Iterate/HistoryViews.swift", "nameFocused"),
                              ("App/Export/ExportInspectorView.swift", "focused")] {
            let file = try Self.source(path)
            #expect(file.contains(".onAppear { \(focus) = true }"), "\(path)")
        }
        let compare = try Self.source("App/Iterate/CompareView.swift")
        #expect(!compare.contains("renaming = b.head\n        nameFocused = true"))
        #expect(!(try Self.source("App/Iterate/HistoryViews.swift")).contains("rename.begin(v.id, name: v.name)\n                            nameFocused = true"))
        #expect(!(try Self.source("App/Export/ExportInspectorView.swift")).contains("editing = mode\n        focused = true"))
    }

    // MARK: I81

    @Test func i81TheAttributeFieldWritesOncePerEdit() throws {
        let field = try Self.source("App/Export/ExportInspectorView.swift")
        let body = field[field.range(of: "private struct SelectorField: View")!.lowerBound...].prefix(1800)
        #expect(!body.contains(".onChange(of: text) { if text != value { session.setExportDarkSelector(text) } }"))
        #expect(body.contains(".onSubmit(commit)"))
        #expect(body.contains(".onChange(of: focused) { was, now in if was, !now { commit() } }"))
        #expect(body.contains("if text != value { session.setExportDarkSelector(text) }"))
    }

    // MARK: I82

    @Test func i82TheHoverMaskIsSmoothAndFades() throws {
        #expect(ImageRegionMask.interpolation == .medium)
        let door = try Self.source("App/Image/ImageDoorView.swift")
        #expect(!door.contains(".interpolation(.none)"))
        #expect(door.contains(".transition(KMotion.transition)"))
        #expect(door.contains(".kValueMotion(value: model.hoveredRegionMask.map(ObjectIdentifier.init))"))
    }

    // MARK: I83

    @Test func i83DialogsTakeTheKeys() throws {
        let dialogs = try Self.source("App/Export/ExportDialogs.swift")
        #expect(dialogs.components(separatedBy: ".kDialogFocus()").count - 1 == 2)
        #expect(try Self.source("App/Systemize/SystemizeFailureViews.swift").contains(".kDialogFocus(takesFocus: false)"))
        let focus = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        #expect(focus.contains(".onAppear { held = true }\n                .onKeyPress(keys: KDialogKeys.tabs) { press in tab(press) }"))
    }

    // MARK: I86

    @Test func i86HarmonysWheelKeepsTheArrowKeys() throws {
        #expect(try Self.source("App/DesignSystem/Controls/KSegmented.swift").contains(".focusable(interactions: .activate)"))
        #expect(try Self.source("App/DesignSystem/Controls/KRuler.swift").contains("keyboardOnly: true))"))
        #expect(try Self.source("App/DesignSystem/Controls/KCompactRuler.swift").contains("keyboardOnly: true))"))
        let wheel = try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        #expect(wheel.contains("case nil:\n                    // Audit 2, I86: dragging the wheel gives it the keys, with its ring.\n                    wheelFocused = true"))
    }

    // MARK: I87

    @Test func i87TheCuratorDrawsItsDialogsAndShowsTheKeyThatWorks() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = w.service()
        #expect(service.notice == nil)
        service.mergeNotice = "Merged 2 tones."
        service.idNotice = "Written as kp-0120."
        #expect(service.notice == CuratorNotice(title: "Palette id changed", message: "Written as kp-0120."))
        service.dismissNotice()
        #expect(service.notice == CuratorNotice(title: "Merge", message: "Merged 2 tones."))
        service.dismissNotice()
        #expect(service.notice == nil)
        #expect(!(try Self.source("App/Curator/CuratorView.swift")).contains(".alert("))
        #expect(try Self.source("App/Shell/ShellView.swift").contains("CuratorNoticeDialog(notice: notice)"))
        #expect(CuratorKey.action(key: .return, modifiers: []) == .accept)
        #expect(try Self.source("App/Curator/CuratorEditorView.swift").contains("ShortcutGlyphs(modifiers: [], key: \"↵\")"))
    }

    // MARK: I88

    @Test func i88FailedPreviewsSaySoAndDropTargetsRing() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await WallpaperTests.editing(env)
        var said: [String] = []
        editor.onError = { said.append($0) }
        for _ in 0..<WallpaperEditorModel.previewFailureToastAfter + 2 { editor.notePreview(succeeded: false) }
        #expect(said == ["Couldn’t draw the preview"])
        editor.notePreview(succeeded: true)
        for _ in 0..<WallpaperEditorModel.previewFailureToastAfter { editor.notePreview(succeeded: false) }
        #expect(said.count == 2)
        let a = UUID(), b = UUID()
        #expect(YourLibraryDropTarget.after(nil, id: a, isTargeted: true) == a)
        #expect(YourLibraryDropTarget.after(a, id: b, isTargeted: false) == a)
        #expect(YourLibraryDropTarget.after(a, id: a, isTargeted: false) == nil)
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").components(separatedBy: "YourLibraryDropTarget.after(").count - 1 == 2)
    }
}

import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, Visar's decisions part 3 and the last inconsistency: I70, I71, I72, I75, I76, I84, I85, one test each.
/// Offscreen only: no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditDecisions3Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I70

    /// With no tone selected, the Image inspector says what to do, in the empty inspector's style.
    @Test func i70TheImageInspectorHasAnEmptyState() throws {
        #expect(ImageEmptyInspector.heading == "No tone selected")
        #expect(ImageEmptyInspector.line == "Select a tone, or Pick spot to add one.")
        let inspector = try Self.source("App/Image/ImageInspector.swift")
        #expect(inspector.contains("} else {\n            ImageEmptyInspector(fileName: model.result?.file.name)\n        }"))
        // The style: a caption in the hint colour over a heading, as WallpaperEmptyInspector.
        #expect(inspector.contains("Text(fileName ?? \"Image\").textStyle(KType.caption).foregroundStyle(KColor.textHint)"))
        #expect(inspector.contains("Text(Self.heading).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)"))
        // Deselecting keeps the inspector (no layout jump): it is shown whenever there is a result.
        #expect(try Self.source("App/Shell/ShellView.swift").contains("case .image: return image?.result != nil"))
    }

    // MARK: I71

    /// The code's order is the window's (the innermost layer first); the doc and the comment now say so.
    @Test func i71WallpapersEscClosesThePopoverThenTheSelection() throws {
        #expect(EscapeLevel.panel > EscapeLevel.selection)
        let doc = try Self.source("docs/10-wallpapers.md")
        #expect(doc.contains("Esc closes an open popover first, then clears the selection"))
        #expect(!doc.contains("Esc clears the selection, then closes popovers"))
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains("// Esc closes an open popover first (its panel layer is higher), then clears the selection"))
    }

    // MARK: I72

    @Test func i72NothingLooksLikeAControlThatIsNotAndCardsOutlineOnHover() throws {
        let settings = try Self.source("App/Settings/SettingsView.swift")
        #expect(settings.components(separatedBy: "mono: true, chevron: false)").count - 1 == 2)
        let home = try Self.source("App/Wallpapers/WallpapersHomeView.swift")
        let header = home[home.range(of: "private var header: some View")!.lowerBound...].prefix(1100)
        #expect(header.contains("Text(\"Last edited\")\n                .textStyle(KType.caption)"))
        #expect(!header.contains("Icon(.chevronDown") && !header.contains("KGhostFill"))
        #expect(try Self.source("App/Export/ExportView.swift").contains("KToggleTrack(isOn: false).opacity(KMetrics.Control.disabledOpacity)"))
        let inspector = try Self.source("App/Wallpapers/WallpaperInspectorView.swift")
        #expect(inspector.contains("Icon(.chevronDown, size: M.valueMenuChevron)") && inspector.contains(".kRowHover(radius: M.valueMenuRadius"))
        let stops = try Self.source("App/Wallpapers/WallpaperStopsBar.swift")
        #expect(stops.contains("Icon(.chevronDown, size: KMetrics.Wallpaper.valueMenuChevron)") && stops.contains(".kRowHover("))
        // Menus mark the current item with their own checkmark, never "  ✓" in the label.
        #expect(!(try Self.source("App/Systemize/SystemizeView.swift")).contains("  ✓"))
        #expect(!(try Self.source("App/Export/ExportInspectorView.swift")).contains("  ✓"))
        #expect(try Self.source("App/Export/ExportInspectorView.swift").contains("Toggle(preset.name, isOn:"))
        // Wallpaper cards, New wallpaper and the form thumbnails outline on hover.
        #expect(home.components(separatedBy: "KHoverOutline(shape:").count - 1 == 2)
        #expect(try Self.source("App/Wallpapers/WallpaperEditorView.swift").contains(".overlay { KHoverOutline(shape: shape) }"))
        #expect(try Self.source("App/DesignSystem/Controls/KInteraction.swift").contains("strokeBorder(KColor.itemRingHover, lineWidth: line)"))
    }

    // MARK: I75

    @Test func i75AFocusedGlowButtonGetsAnOuterRing() throws {
        #expect(KMetrics.Control.glowFocusOffset == 2)
        let style = try Self.source("App/DesignSystem/Controls/KButtonStyle.swift")
        #expect(style.contains("FocusBorder(shape: shape.inset(by: -KMetrics.Control.glowFocusOffset))"))
        #expect(style.contains("if kind == .glow {"))
    }

    // MARK: I76

    @Test func i76WallpapersHomeKeys() throws {
        let columns = KMetrics.Wallpaper.columns
        typealias H = WallpapersHomeView
        // Cells: New wallpaper (0), then the wallpapers. Nothing chosen: the first arrow lands on New wallpaper.
        #expect(H.nextCell(from: nil, arrow: .right, count: 6, columns: columns) == 0)
        // Up from row 2's first column reaches New wallpaper, straight up, not sideways.
        #expect(H.nextCell(from: columns, arrow: .up, count: 6, columns: columns) == 0)
        // Up on the first row and Down onto a short row's missing cell stay put.
        #expect(H.nextCell(from: 1, arrow: .up, count: 6, columns: columns) == nil)
        #expect(H.nextCell(from: 4, arrow: .down, count: 6, columns: columns) == nil)
        #expect(H.nextCell(from: 2, arrow: .down, count: 6, columns: columns) == 5)
        #expect(H.nextCell(from: 0, arrow: .left, count: 6, columns: columns) == nil)
        let home = try Self.source("App/Wallpapers/WallpapersHomeView.swift")
        #expect(home.contains("if newCellCursor {\n                Task { await model.newFromOpenPalette(in: session) }"))
        // The empty state's start cards: arrows and Return.
        typealias E = WallpapersEmptyView
        #expect(E.moved(.mesh, by: 1, in: [.mesh, .aurora, .pick]) == .aurora)
        #expect(E.moved(.pick, by: 1, in: [.mesh, .aurora, .pick]) == .pick)
        #expect(E.moved(.mesh, by: -1, in: [.mesh, .aurora, .pick]) == .mesh)
        // Focus comes back after a rename; the "…" menu shows ⌘⌫ as the context menu does.
        #expect(try Self.source("App/Wallpapers/WallpaperManageViews.swift").contains("model.renameEnded += 1"))
        #expect(home.contains(".onChange(of: model.renameEnded) { gridFocused = true }"))
        #expect(WallpaperMenuPopover.key(.delete) != nil && WallpaperMenuPopover.key(.delete) == Shortcuts.keys(.deleteWallpaper)?.display)
    }

    // MARK: I84

    @Test func i84ToneAndShuffleCommandsAreOffWhileCompareIsOpen() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        session.show(.iterate)
        #expect(CommandState(session: session).isEnabled(.shuffleUnlocked))
        session.compareOpen = true
        let state = CommandState(session: session)
        for id: CommandID in [.shuffleUnlocked, .shuffleWithinMood, .addTone, .whatsMissing, .selectTone] {
            #expect(!state.isEnabled(id), "\(id)")
            #expect(state.reason(id) == "Close Compare first", "\(id)")
        }
        #expect(try Self.source("App/Iterate/IterateView.swift").contains("if session.compareOpen { return .ignored }"))
    }

    // MARK: I85

    @Test func i85ToastsLiftAboveTheRoleBarOnApply() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let base = KMetrics.Iterate.toastBottom
        session.roleBarHeight = 72
        #expect(ShellView.toastBottom(session) == base + 72 + KMetrics.Apply.gap)
        session.openRoleShuffle()
        #expect(ShellView.toastBottom(session) == base, "the grid hides the role bar")
        session.closeRoleShuffle()
        session.show(.iterate)
        #expect(ShellView.toastBottom(session) == base)
        #expect(try Self.source("App/Apply/ApplyView.swift").contains("action: { session.roleBarHeight = $0 }"))
    }
}

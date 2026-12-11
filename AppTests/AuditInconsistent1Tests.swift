import AppKit
import Foundation
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, inconsistencies part 1: I56 to I61, I64, I65 and I67. Offscreen; no window is shown, nothing is rendered.
@MainActor @Suite(.serialized) struct AuditInconsistent1Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I56

    @Test func i56MovementIsInstantWithReduceMotion() throws {
        #expect(KInteraction.motion(reduceMotion: true) == nil)
        #expect(KInteraction.motion(reduceMotion: false) == KInteraction.animation)
        #expect(KMotion.appear(reduceMotion: true) == nil)
        #expect(try Self.source("App/Settings/SettingsView.swift").contains("withAnimation(KInteraction.motion(reduceMotion: reduceMotion)) { height = h }"))
        #expect(try Self.source("App/DesignSystem/Controls/KToggle.swift").contains(".animation(KInteraction.motion(reduceMotion: reduceMotion), value: state)"))
        let toasts = try Self.source("App/Shell/ToastCenter.swift")
        #expect(toasts.contains(".animation(KMotion.appear(reduceMotion: reduceMotion), value: center.toasts)"))
        #expect(!toasts.contains(".easeOut(duration: 0.15)"))
        #expect(try Self.source("App/Shell/MainArea.swift").contains("withTransaction(.kept(KInteraction.motion(reduceMotion: reduceMotion)))"))
    }

    // MARK: I57

    @Test func i57ClickableItemsStepOnHover() throws {
        // Ghost pills step their KGhostFill through KStateButtonStyle.
        for (file, anchor) in [("App/Wallpapers/WallpaperEditorView.swift", "model.openPaletteMenu(session: session) { paletteMenuOpen = true } }"),
                               ("App/Wallpapers/WallpaperDescribeView.swift", "Button { describe.open() } label: {"),
                               ("App/Wallpapers/WallpaperInspectorView.swift", "Button { editor.shuffle() } label: {"),
                               ("App/Topic/TopicView.swift", "Button { model.explaining = false } label: {"),
                               ("App/DesignSystem/Controls/KRuler.swift", "Icon(icon, size: size.icon)")] {
            let s = try Self.source(file)
            let a = try #require(s.range(of: anchor), "\(file)")
            let tail = s[a.upperBound...].prefix(1200)
            #expect(tail.contains(".buttonStyle(KStateButtonStyle("), "\(file)")
        }
        // Rows and tabs take the row rule.
        #expect(try Self.source("App/Settings/SettingsView.swift").contains(".buttonStyle(KRowButtonStyle(selected: selected, radius: M.tabRadius))"))
        #expect(try Self.source("App/Export/ExportView.swift").contains(".kRowHover(selected: selected, radius: M.rowRadius, surface: KColor.bgCardToken)"))
        #expect(try Self.source("App/Curator/CuratorView.swift").contains(".buttonStyle(KRowButtonStyle(selected: selected, radius: M.rowRadius, surface: KColor.bgCardToken))"))
        #expect(try Self.source("App/Iterate/HistoryViews.swift").contains(".kRowHover(selected: v.isPreviewed, radius: M.versionRowRadius, surface: KColor.wellToken)"))
        // The stage switcher and the search pill.
        #expect(try Self.source("App/DesignSystem/Controls/KStageSwitcher.swift").contains("KInteraction.segmentFill(KInteraction.State(hovered: hovered == value"))
        #expect(try Self.source("App/DesignSystem/Controls/KSearchPill.swift").contains("KInteraction.fill([KColor.searchPillToken], state"))
        // A hovered search pill steps off its rest fill.
        let hover = KInteraction.fill([KColor.searchPillToken], .hover, scheme: .dark)?.first
        #expect(hover != nil && hover != KColor.searchPillToken)
    }

    // MARK: I58

    @Test func i58FocusableControlsDrawTheRing() throws {
        let root = AppSource.root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        for url in files {
            #expect(!(try String(contentsOf: url, encoding: .utf8)).contains("kFocusable()"), "\(url.lastPathComponent)")
        }
        #expect(try Self.source("App/DesignSystem/Controls/KRuler.swift").contains(".modifier(KFocusRing(shape: RoundedRectangle(cornerRadius: KMetrics.Ruler.radius"))
        #expect(try Self.source("App/DesignSystem/Controls/KToneTrack.swift").contains(".modifier(KFocusRing("))
        #expect(try Self.source("App/DesignSystem/Controls/KCompactRuler.swift").contains(".modifier(KFocusRing("))
        #expect(try Self.source("App/DesignSystem/Controls/KDial.swift").contains("if focused { FocusBorder(shape: Circle())"))
        #expect(try Self.source("App/Iterate/IterateView.swift").contains("if focused { FocusBorder(shape: Circle())"))
        #expect(try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift").contains("if wheelFocused { FocusBorder(shape: Circle())"))
        let styles = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        // Audit 2, I68: the row's ring sits 1 in from its top and bottom, as its fill.
        #expect(styles.contains("if isFocused {\n                    KFocusShapeBorder(shape: .rounded(radius))"))
        #expect(styles.contains("if isFocused { KFocusShapeBorder(shape: focus)"))
        // No plain button that takes focus is left without a ring in Systemize, Export and the curator.
        for dir in ["Systemize", "Export", "Curator"] {
            let folder = root.appendingPathComponent(dir)
            for file in try FileManager.default.contentsOfDirectory(atPath: folder.path) where file.hasSuffix(".swift") {
                let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
                #expect(!text.contains(".buttonStyle(.plain)\n        .focusEffectDisabled()"), "\(file)")
                #expect(!text.contains(".buttonStyle(.plain)\n            .focusEffectDisabled()"), "\(file)")
            }
        }
    }

    // MARK: I59

    @Test func i59EveryPageBringsItsSelectionIntoView() throws {
        #expect(try Self.source("App/Shell/MainArea.swift").contains("FitOrScroll { padded.environment(\\.pageScrollProxy, proxy) }"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".followsSelection({ model.selection }"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".followsSelection({ model.renamingProject }"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".followsSelection({ model.trashSelection }"))
        #expect(try Self.source("App/Systemize/SystemizeView.swift").contains(".followsSelection({ session.systemizeShown }"))
        #expect(try Self.source("App/Curator/CuratorView.swift").contains(".followsSelection({ service.selectedID }"))
        #expect(try Self.source("App/Wallpapers/WallpapersHomeView.swift").contains(".followsSelection({ model.selection }"))
        #expect(try Self.source("App/Library/LibraryView.swift").contains(".followsSelection({ model.selectedID }"))
        let id = UUID()
        #expect(Set([YourLibraryView.scrollID(id), YourLibraryView.projectScrollID(id), CuratorQueueView.scrollID(id),
                     WallpapersHomeView.scrollID(id), SystemizeView.scrollID(id.uuidString)]).count == 5)
    }

    // MARK: I60

    @Test func i60TheSameItemHasTheSameMenuEverywhere() throws {
        // The Menu key's menu carries the context menu's icons and keys.
        let menu = WallpaperCardMenu.make(frozen: false, canFollow: true) { _ in }
        let items = menu.items.filter { !$0.isSeparatorItem }
        #expect(items.allSatisfy { $0.image != nil })
        #expect(items.first { $0.title == "Duplicate" }?.keyEquivalent == "d")
        #expect(items.first { $0.title == "Delete" }?.keyEquivalentModifierMask == .command)
        #expect(WallpaperMenu.icon(.duplicate) == .copy && WallpaperMenu.command(.delete) == .deleteWallpaper)
        // A right-click selects the card under it.
        let a = UUID(), b = UUID()
        let frames = [a: CGRect(x: 0, y: 0, width: 100, height: 100), b: CGRect(x: 120, y: 0, width: 100, height: 100)]
        #expect(CardFrames.card(at: CGPoint(x: 150, y: 50), in: frames) == b)
        #expect(CardFrames.card(at: CGPoint(x: 110, y: 50), in: frames) == nil)
        // Start's and the sidebar's palette menu uses Your library's words.
        #expect(PaletteCardMenu.title(.open) == "Open" && PaletteCardMenu.title(.makeWallpaper) == "Make a wallpaper")
        // The Image door's tone commands and menu.
        let session = PaletteSession()
        session.destination = .image
        #expect(KoppsaMenus.imageTone(session) == nil)
        #expect(try Self.source("App/Image/ImageDoorView.swift").contains(".contextMenu { ImageToneMenu(session: session, model: model, id: card.id) }"))
        #expect(try Self.source("App/Curator/CuratorView.swift").contains("Label { Text(\"Mark ready\") }"))
    }

    // MARK: I61

    @Test func i61EscLeavesTheFieldFirst() throws {
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".escapeLayer(.field, active: focused) { cancel(); return true }"))
        #expect(!(try Self.source("App/YourLibrary/YourLibraryView.swift")).contains(".onKeyPress(.escape) { cancel(); return .handled }"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".escapeLayer(.field, active: searchFocused) { searchFocused = false; gridFocused = true; return true }"))
        #expect(try Self.source("App/Seed/SeedDoorView.swift").contains(".escapeLayer(.field, active: fieldFocused)"))
        let preset = try Self.source("App/Export/ExportInspectorView.swift")
        #expect(preset.contains(".escapeLayer(.field, active: focused) { editing = nil; problem = nil; return true }"))
        #expect(!preset.contains(".onExitCommand"))
        let menu = try Self.source("App/Wallpapers/WallpaperPaletteMenu.swift")
        let clear = try #require(menu.range(of: "if !query.isEmpty { query = \"\"; return true }"))
        let page = try #require(menu.range(of: "if page != .main { page = .main"))
        #expect(clear.lowerBound < page.lowerBound)
    }

    // MARK: I64

    @Test func i64ANameTakenByReturnGivesTheKeysBack() throws {
        let session = PaletteSession()
        let before = session.pageKeysRequest
        session.returnKeysToPage()
        #expect(session.pageKeysRequest == before + 1)
        #expect(try Self.source("App/Systemize/SystemizeView.swift").contains(".onChange(of: session.pageKeysRequest) { focused = true }"))
        #expect(try Self.source("App/Systemize/SystemizeInspectorView.swift").contains("committedByReturn: { session.returnKeysToPage() }"))
    }

    // MARK: I65

    @Test func i65TheToolbarRenameShowsTheHintPill() throws {
        let session = PaletteSession()
        #expect(!session.toolbarRenaming && session.toolbarRenameError == nil)
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("} else if session.toolbarRenaming {\n            // Audit 2, I65: the toolbar's rename is the same field, with the same pill.\n            YourLibraryHintPill(error: session.toolbarRenameError)"))
        let toolbar = try Self.source("App/Shell/ToolbarView.swift")
        #expect(toolbar.contains("session.toolbarRenameError = error"))
    }

    // MARK: I67

    @Test func i67ADisabledExportSaysWhyAndAFailureReadsAsOne() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        let screen = try #require(session.exportScreen)
        #expect(!screen.canExport)
        #expect(screen.hint == "Choose a destination folder.")
        let view = try Self.source("App/Export/ExportInspectorView.swift")
        #expect(view.contains("Icon(.alertTriangle, size: KMetrics.Button.iconSize).foregroundStyle(KColor.statusWarn)\n                            .accessibilityHidden(true)\n                        Text(message)"))
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains(".help(CommandState(session: session).reason(.compareBranches) ?? \"Compare branches\")"))
        #expect(iterate.contains(".help(CommandState(session: session).reason(.whatsMissing) ?? \"What’s missing (W)\")"))
    }
}

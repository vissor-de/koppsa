import AppKit
import KoppsaStore
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 3, design fixes part 4: D67, D68, D70, D75, D76, D77, D78, D88, D92, D103, D105, D106, D108, D109, and the
/// New token row left by D65. Offscreen only: no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditDesign4Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: D65 row: the name field and the Kind well share their height and edges

    @Test func d65NameFieldMatchesTheKindWell() throws {
        let well = KSegmented<Int>.Size.field.height + 2 * KMetrics.Segmented.wellPadding
        #expect(KMetrics.Systemize.nameHeight == well && well == 40)
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        // Both sit at the top of the row under labels of one style, so equal heights share both edges.
        #expect(views.contains("HStack(alignment: .top, spacing: M.nameKindGap) {\n"
                               + "                    Labelled(label: \"Name\") { nameField }\n"
                               + "                    Labelled(label: \"Kind\") {"))
        #expect(views.contains(".frame(height: M.nameHeight)"))
    }

    // MARK: D67 (source only)

    @Test func d67NoteIs12AtOneAndAHalfCentred() throws {
        #expect(KType.captionReason.size == 12)
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains("HStack(alignment: .center, spacing: M.noteGap) {\n"
                               + "                        Icon(.check, size: M.noteIcon).foregroundStyle(KColor.statusOk)\n"
                               + "                        Text(note).textStyle(KType.captionReason)"))
    }

    // MARK: D68

    @Test func d68RatioColourFollowsThePass() {
        #expect(SystemizeNewTokenDialog.ratioColour(true) == KColor.statusOkText)
        #expect(SystemizeNewTokenDialog.ratioColour(false) == KColor.statusWarn)
        #expect(SystemizeNewTokenDialog.ratioColour(nil) == KColor.textPrimary)
    }

    // MARK: D70 (source only)

    @Test func d70FigmaVariablesUsesLayout() throws {
        let export = try Self.source("App/Export/ExportView.swift")
        #expect(export.contains("FormatRow(icon: .layout, title: \"Figma variables\""))
        #expect(TablerIcon.layout.rawValue == "layout")
    }

    // MARK: D75

    @Test func d75DiscIconsAre22WithTheCheckAt2() throws {
        #expect(KMetrics.Export.discIcon == 22 && KMetrics.Export.discCheckStroke == 2)
        #expect(try Self.source("App/Export/ExportDialogs.swift")
            .contains("Icon(.check, size: M.discIcon, stroke: M.discCheckStroke)"))
    }

    // MARK: D76

    @Test func d76PresetKindReadsSettingsForReExport() {
        #expect(PaletteSession.kind(ExportWriter.presetFileName) == "Settings for re-export")
    }

    // MARK: D77

    @Test func d77DoneRowFileIconsAre15() throws {
        #expect(KMetrics.Export.doneFileIcon == 15 && KMetrics.Export.fileIcon == 16)
        #expect(try Self.source("App/Export/ExportDialogs.swift")
            .contains("Icon(row.isMarkdown ? .typography : .code, size: M.doneFileIcon)"))
    }

    // MARK: D78

    @Test func d78MakeAWallpaperIs32High() throws {
        #expect(KMetrics.Export.makeWallpaperHeight == 32)
        #expect(KLinkButtonStyle().height == KMetrics.Button.height)
        #expect(KLinkButtonStyle(height: 32).height == 32)
        #expect(try Self.source("App/Export/ExportDialogs.swift")
            .contains(".buttonStyle(KLinkButtonStyle(height: M.makeWallpaperHeight))"))
    }

    // MARK: D88 (source only: the release script)

    @Test func d88DmgVolumeCarriesTheVersion() throws {
        let release = try Self.source("scripts/release.sh")
        #expect(release.contains("VOLUME=\"Koppsa $(echo \"$VERSION\" | sed -E 's/\\.0$//')\""))
        #expect(release.contains("-D background=\"$OUT/dmg\" \"$VOLUME\" \"$DMG\""))
    }

    // MARK: D92 (source only)

    @Test func d92FromPillIs400() throws {
        #expect(KType.callout.size == 13 && KType.callout.weight == 400)
        #expect(try Self.source("App/Wallpapers/WallpaperEditorView.swift")
            .contains("\"From \\(editor.paletteName)\")\n                    .textStyle(KType.callout)"))
    }

    // MARK: D103

    @Test func d103ClearPushesIsAWellCapsule() throws {
        #expect(KMetrics.Wallpaper.clearPushesHeight == 30)
        #expect(KColor.wellToken.dark == RGBA(0x131416) && KColor.swatchStrokeToken.dark == RGBA(0x2a2b2f))
        let card = try Self.source("App/Wallpapers/WallpaperSelectionCard.swift")
        #expect(card.contains("Text(\"Clear pushes\").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)"))
        #expect(card.contains(".buttonStyle(KRowButtonStyle(radius: M.clearPushesHeight / 2, surface: KColor.wellToken, drawsSurface: true))"))
    }

    // MARK: D105

    @Test func d105MiniRingDarkensInLight() {
        #expect(KColor.wallpaperMiniRingToken.dark == RGBA(r: 255, g: 255, b: 255, a: 0.12))
        #expect(KColor.wallpaperMiniRingToken.light == RGBA(r: 0, g: 0, b: 0, a: 0.10))
    }

    // MARK: D106

    @Test func d106ToneChipStrokeHasItsOwnLightValue() throws {
        #expect(KColor.wallpaperToneChipStrokeToken.dark == RGBA(r: 255, g: 255, b: 255, a: 0.14))
        #expect(KColor.wallpaperToneChipStrokeToken.light == RGBA(r: 0, g: 0, b: 0, a: 0.10))
        // The label chips over the preview keep white 14% in both modes.
        #expect(KColor.wallpaperChipStrokeToken.light == KColor.wallpaperChipStrokeToken.dark)
        #expect(try Self.source("App/Wallpapers/WallpaperSelectionCard.swift").contains("KColor.wallpaperToneChipStroke"))
    }

    // MARK: D108

    @Test func d108OutputChevronIs14() { #expect(KMetrics.Wallpaper.outputChevron == 14) }

    // MARK: D109 (source only)

    @Test func d109LegendDividerIsLine() throws {
        #expect(KColor.lineToken.dark == RGBA(0x26272a))
        #expect(try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
            .contains("Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline).accessibilityHidden(true)"))
    }
}

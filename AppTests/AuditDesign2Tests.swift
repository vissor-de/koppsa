import AppKit
import Foundation
import KoppsaColor
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 3, design fixes part 2: D8, D10, D11, D23, D29, D32, D44, D53, D61, D73, D99, D100, D107, D114 (D111 reverted in part 3).
/// Offscreen only: no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditDesign2Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: D8

    @Test func d8WellsPadInsideTheirBorder() throws {
        #expect(KMetrics.Segmented.wellPadding == 3)          // kept: I36, D20 and the popovers' heights
        #expect(KMetrics.StageSwitcher.wellInset == 4)
        #expect(KMetrics.Keycap.insets().x == 7 && KMetrics.Keycap.insets().y == 3)
        #expect(KMetrics.Keycap.insets(scale: 2).x == 13)
        #expect(try Self.source("App/DesignSystem/Controls/KStageSwitcher.swift").contains(".padding(KMetrics.StageSwitcher.wellInset)"))
    }

    // MARK: D10

    @Test func d10LiteralsAreNamedMetrics() throws {
        #expect(KMetrics.Track.gamutEdgeOpacity == 0.9 && KMetrics.HarmonyWheel.centreWidthFraction == 0.9)
        #expect(KMetrics.Panel.washWidth == 1040 && KMetrics.Panel.peachWashHeight == 440 && KMetrics.Panel.blueWashHeight == 480)
        #expect(!(try Self.source("App/DesignSystem/Controls/KGamutEdges.swift")).contains(".opacity(0.9)"))
        #expect(!(try Self.source("App/DesignSystem/Surfaces/KSurfaces.swift")).contains("width: 1040"))
        #expect(!(try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")).contains("* 0.9)"))
        #expect(!(try Self.source("App/Image/ImageDoorView.swift")).contains(".padding(1)"))
    }

    // MARK: D11 (source only)

    @Test func d11StaleMetricsAndTokensAreGone() throws {
        let metrics = try Self.source("App/DesignSystem/Metrics.swift")
        for gone in ["dotStroke", "dotBorder", "handleBorder: CGFloat = 3", "imageFocusY: CGFloat = 0.2",
                     "imageHeight: CGFloat = 392", "largeSheenEnd", "suggestionSheenEnd", "swatchSheenEnd",
                     "explainMarkerBorder", "cardSheenEnd: CGFloat = 0.5"] {
            #expect(!metrics.contains(gone), "\(gone)")
        }
        let names = Set(KColor.all.map(\.name))
        for gone in ["image.sheen.card", "image.sheen.large", "iterate.suggestion.ink", "dial.knob.stroke"] {
            #expect(!names.contains(gone), "\(gone)")
        }
    }

    // MARK: D23 (source only)

    @Test func d23PassingChecklistIconsAreGreen() throws {
        let editor = try Self.source("App/Curator/CuratorEditorView.swift")
        #expect(editor.contains("Icon(item.state == .pass ? .check : .alertTriangle, size: M.checkIcon)\n"
                                + "                        .foregroundStyle(colour(item.state, pass: KColor.statusOk))"))
    }

    // MARK: D29

    @Test func d29PickReadoutReadsNearWithThreeDecimals() {
        #expect(ImageDoorModel.deltaEText(0.0164) == "ΔE 0.016")
        #expect(ImageDoorModel.readoutText(near: "Sunrise", deltaE: "ΔE 0.016") == "near Sunrise, ΔE 0.016")
    }

    // MARK: D32 (source only)

    @Test func d32SeedButtonsSit8Apart() throws {
        let seed = try Self.source("App/Seed/SeedDoorView.swift")
        #expect(seed.contains("HStack(spacing: KMetrics.Button.gap) { cardButtons(card) }"))
        #expect(seed.contains("VStack(alignment: .trailing, spacing: KMetrics.Button.gap) { cardButtons(card) }"))
        #expect(KMetrics.Button.gap == 8)
    }

    // MARK: D44

    @Test func d44AChangeBelowJustVisibleIsGreyed() throws {
        let c = OKLCH(L: 0.5, C: 0.1, h: 200)
        #expect(HistoryPreviewRow(id: UUID(), name: "Dune", then: c, now: c, deltaE: "ΔE 0.000").visible)
        let session = try Self.source("App/Session/PaletteSession+History.swift")
        #expect(session.contains("visible: d >= Threshold.jnd"))
        #expect(Threshold.jnd == 0.02)
        #expect(try Self.source("App/Iterate/HistoryViews.swift").contains(".foregroundStyle(r.visible ? KColor.textPrimary : KColor.textSecondary)"))
    }

    // MARK: D53

    @Test func d53ModeCardsShowTheSampleLine() throws {
        #expect(SystemizeTokenInspector.sample == "Saved 2 min ago")
        #expect(try Self.source("App/Systemize/SystemizeInspectorView.swift").contains("Text(SystemizeTokenInspector.sample).textStyle(KType.callout)"))
    }

    // MARK: D61 (source only)

    @Test func d61MeasuredDarkCellsLeadWithTheirStatusIcon() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains("Icon(row.passes ? .check : .alertTriangle, size: M.statusIcon)\n"
                               + "                                .foregroundStyle(row.passes ? KColor.statusOk : KColor.statusWarn)"))
        #expect(KMetrics.Systemize.statusIcon == 14 && KMetrics.Systemize.cellGap == 8)
    }

    // MARK: D73

    @Test func d73DontAskAgainIsItsOwnRowWithTheDrawnBox() throws {
        #expect(KMetrics.Checkbox.box == 18 && KMetrics.Checkbox.radius == 6 && KMetrics.Checkbox.check == 12)
        #expect(KMetrics.Checkbox.checkStroke == 2.5 && KMetrics.Checkbox.gap == 10)
        #expect(TablerIcon.check.otherStrokes.contains(2.5))
        let dialogs = try Self.source("App/Export/ExportDialogs.swift")
        #expect(!dialogs.contains(".toggleStyle(.checkbox)"))
        let box = try #require(dialogs.range(of: "KCheckbox(title: \"Don’t ask again for files Koppsa wrote\""))
        let buttons = try #require(dialogs.range(of: "Button(\"Cancel\") { session.closeExportFlow() }"))
        #expect(box.lowerBound < buttons.lowerBound)
    }

    // MARK: D99

    @Test func d99FocalOffsetInPointsAndAngleFrom0To359() throws {
        var p = RadialParams(stops: [])
        p.focalAngle = 0
        p.focalDistance = 0.5
        let perUnit = WallpaperSelectionCard.focalPointsPerUnit(p)
        #expect(abs(p.focalDistance * perUnit - RadialHandles.focalOffset(p) * KMetrics.Wallpaper.referencePoints) < 0.001)
        let card = try Self.source("App/Wallpapers/WallpaperSelectionCard.swift")
        #expect(!card.contains("WallpaperValueRow(label: \"Offset\""))
        #expect(card.contains("c.fullAngle(\"Focal angle\""))
        #expect(try Self.source("App/Wallpapers/WallpaperInspectorView.swift").contains("ruler(name, 0...359, decimals: 0, suffix: \"°\""))
    }

    // MARK: D100 (source only)

    @Test func d100AuroraBlendLabelSitsAbove() throws {
        let card = try Self.source("App/Wallpapers/WallpaperSelectionCard.swift")
        #expect(card.contains("c.above(\"Blend\", options: AuroraShape.Blend.allCases"))
        #expect(!card.contains("c.inline(\"Blend\""))
    }

    // MARK: D107 (source only)

    @Test func d107CropRowPutsTheSwitchAtTheEdge() throws {
        let output = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        #expect(output.contains("Text(\"Show crop of other sizes\").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)\n"
                                + "                Spacer(minLength: KMetrics.Space.x8)"))
        #expect(output.contains("set: { editor.output.showCrops = $0 }),\n                        showsTitle: false)"))
    }

    // MARK: D114

    @Test func d114PaletteMenuShowsTheWholeMainPage() {
        typealias M = KMetrics.Wallpaper
        let groups = 3 * (M.groupTop + KType.footnote.lineHeightPoints + M.groupBottom)
        let rows = 8 * M.rowHeight
        let dividers = 3 * (2 * M.dividerMarginY + KMetrics.Stroke.hairline)
        #expect(M.paletteMenuBodyHeight == groups + rows + dividers)
        #expect(M.paletteMenuBodyHeight > 400)
        #expect(M.paletteMenuDesignHeight == M.paletteMenuBodyHeight + 100)
    }
}

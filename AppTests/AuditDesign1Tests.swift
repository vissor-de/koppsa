import AppKit
import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 3, design fixes part 1: D90, D60, D55, D91, D110, D94, D95, D93, D63, D64, D21, D41, one test each.
/// Offscreen only: no window is shown, nothing is rendered to an image (D90 reads the shipped PNG's pixels).
@MainActor @Suite(.serialized) struct AuditDesign1Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: D90

    /// macOS 14 and 15 draw the appiconset as it is: the tile is pre-rounded, 824 of 1024 with clear margins.
    @Test func d90TheFallbackIconIsTheRoundedTile() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 1024 && image.height == 1024)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: 1024 * 1024 * 4)
        let ctx = try #require(CGContext(data: &pixels, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
                                         space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * 1024 + x) * 4 + 3] }
        #expect(alpha(0, 0) == 0)            // the canvas corner
        #expect(alpha(50, 512) == 0)         // the margin
        #expect(alpha(105, 105) == 0)        // the tile's rounded corner
        #expect(alpha(110, 512) == 255)      // the tile's edge, mid side
        #expect(alpha(512, 512) == 255)
        // The macOS 26 icon is still full bleed: the system shapes it.
        let script = try Self.source("scripts/render-app-icon.swift")
        #expect(script.contains("image(pixels: points * scale, background: true, tiled: true)"))
        #expect(script.contains("try writePNG(image(pixels: 1024, background: true), to: scripts.appendingPathComponent(\"app-icon.png\"))"))
    }

    // MARK: D60

    @Test func d60DarkModeHeadingIsOneBaselineRow() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains("HStack(alignment: .firstTextBaseline, spacing: M.darkHeadingGap) {\n"
                               + "                    Text(\"Dark mode\").textStyle(KType.title3)"))
        #expect(views.contains("Text(\"Built from the same ramps, every pair checked again\").textStyle(KType.callout)"))
        #expect(KType.title3.size == 24 && KType.callout.size == 13 && KMetrics.Systemize.darkHeadingGap == 12)
    }

    // MARK: D55

    @Test func d55TheFailingColourComesFirstAndInksTheRatio() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        let failing = try #require(views.range(of: "pair(KTrackGradient.colour(model.failing), text: nil)"))
        let ground = try #require(views.range(of: "pair(KTrackGradient.colour(model.ground), text: model.ratioText)"))
        #expect(failing.lowerBound < ground.lowerBound)
        #expect(views.contains("Text(text).textStyle(KType.mono13).foregroundStyle(KTrackGradient.colour(model.failing))"))
    }

    // MARK: D91

    @Test func d91WallpaperActionsAreLargeWithA14Label() throws {
        typealias S = KButtonStyle.Size
        #expect(S.large.label(.ghost) == KType.buttonSecondary && KType.buttonSecondary.size == 14)
        #expect(S.large.label(.primary) == KType.buttonPrimary && KType.buttonPrimary.weight == 600)
        #expect(S.large.height == 44 && KMetrics.Wallpaper.exportPaddingX == 18)
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(!editor.contains(".largeCompact"))
        #expect(editor.contains("KButtonStyle(kind: .primary, size: .large, paddingX: M.exportPaddingX)"))
    }

    // MARK: D110

    @Test func d110TheSelectedCardOutlineSits3OutsideWithTheRingBeyond() {
        typealias M = KMetrics.Wallpaper
        // Stroke centred 4 out: the 2 px line covers 3 to 5 outside the picture.
        #expect(M.outlineInset(M.selectedOutlineOffset) == -4)
        let ring = M.focusRingOffset(outside: M.selectedOutlineOffset)
        #expect(ring == 8)
        #expect(ring > M.selectedOutlineOffset + M.selectedOutline)
    }

    // MARK: D94

    @Test func d94TheSelectedFormOutlineSits2Outside() throws {
        typealias M = KMetrics.Wallpaper
        #expect(M.outlineInset(M.formOutlineOffset) == -3)
        #expect(M.focusRingOffset(outside: M.formOutlineOffset) == 7)
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains("shape.inset(by: M.outlineInset(M.formOutlineOffset))"))
    }

    // MARK: D95

    @Test func d95FoldedTonesChevronPointsRight() {
        #expect(WallpaperTonesSection.chevronAngle(open: false) == -90)
        #expect(WallpaperTonesSection.chevronAngle(open: true) == 0)
    }

    // MARK: D93 (source only)

    @Test func d93HandlesPillStaysSecondary() throws {
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(!editor.contains("editor.handlesVisible && available ? KColor.textPrimary"))
        #expect(editor.contains("// Audit 3, D93 (screen 73): secondary in every state; the state is in the value and the help.\n"
                                + "            .foregroundStyle(KColor.textSecondary)"))
    }

    // MARK: D63 (source only)

    @Test func d63NewTokenDialogUsesThePanelSurface() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains(".frame(width: M.dialogWidth)\n            // Audit 3, D63 (screen 67): the panel surface, as the Your library dialogs.\n            .kPanel(radius: M.dialogRadius, wash: .none)"))
        #expect(!views.contains(".kCard(radius: M.dialogRadius)"))
    }

    // MARK: D64 (source only)

    @Test func d64AddTokenHasItsPlusAndTheButtonGap() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains("Icon(.plus, size: KMetrics.Button.iconSize)\n                        Text(\"Add token\")"))
        #expect(views.contains("HStack(spacing: KMetrics.Button.gap) {\n                    Spacer(minLength: 0)\n                    Button { session.newTokenShown = nil }"))
        #expect(KMetrics.Button.gap == 8)
    }

    // MARK: D21

    @Test func d21NewProjectIs36High() throws {
        #expect(KButtonStyle.Size.medium.height == 36 && KButtonStyle.Size.medium.paddingX == 14)
        #expect(KButtonStyle.Size.medium.label(.ghost) == KType.segment)
        let library = try Self.source("App/YourLibrary/YourLibraryView.swift")
        #expect(!library.contains("KButtonStyle(kind: .ghost, size: .compact)"))
        #expect(library.components(separatedBy: "KButtonStyle(kind: .ghost, size: .medium)").count - 1 == 3)
    }

    // MARK: D41

    @Test func d41ADimmedGridCellFadesWhole() throws {
        #expect(PaletteInspectorView.cellOpacity(dimmed: true) == 0.35)
        #expect(PaletteInspectorView.cellOpacity(dimmed: false) == 1)
        let views = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(views.contains("Text(ratio).textStyle(KType.mono10).foregroundStyle(KTrackGradient.colour(cell.text))\n"
                               + "                }\n                .opacity(Self.cellOpacity(dimmed: cell.dimmed))"))
    }
}

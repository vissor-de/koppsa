import AppKit
import Foundation
import KoppsaColor
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 3, design fixes part 3: the D111 revert, then D17, D18, D22, D24, D28, D34, D35, D43, D45, D46, D49, D56,
/// D62, D65, D66. Offscreen only: no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditDesign3Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    static var appSwiftFiles: [String] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let app = root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        // Both sides resolved: a checkout under /tmp is listed as /private/tmp.
        let base = app.resolvingSymlinksInPath().path + "/"
        return files.map { "App/" + $0.resolvingSymlinksInPath().path.replacingOccurrences(of: base, with: "") }
    }

    // MARK: D111 revert (Visar's decision ca67422)

    /// No button titled Open shows a return glyph: within a button's label, "Open" is never followed or preceded by ↵.
    @Test func d111NoOpenButtonShowsAReturnGlyph() throws {
        let files = Self.appSwiftFiles
        #expect(files.count > 100)
        var opens = 0
        for file in files {
            let lines = try Self.source(file).components(separatedBy: "\n")
            for (i, line) in lines.enumerated()
            where line.contains("Text(\"Open\")") || line.contains("Button(\"Open\")") || line.contains("title: \"Open\"") {
                opens += 1
                let near = lines[max(0, i - 3)...min(lines.count - 1, i + 3)].joined(separator: "\n")
                #expect(!near.contains("↵"), "\(file):\(i + 1)")
            }
        }
        #expect(opens >= 3)
        let home = try Self.source("App/Wallpapers/WallpapersHomeView.swift")
        #expect(home.contains("Text(\"Open\").frame(maxWidth: .infinity)"))
    }

    // MARK: D17 (source only)

    @Test func d17ExplainMarkerEdgeIsHandleBorder() throws {
        let topic = try Self.source("App/Topic/TopicView.swift")
        #expect(topic.contains("Circle().fill(KColor.textPrimary)\n"
                               + "                        .overlay(Circle().strokeBorder(KColor.handleBorder, lineWidth: KMetrics.Stroke.hairline))"))
    }

    // MARK: D18 (source only)

    @Test func d18NearPaletteNamesAreCentred() throws {
        #expect(try Self.source("App/Library/LibraryView.swift").contains("VStack(alignment: .center, spacing: L.nearNameGap) {"))
    }

    // MARK: D22

    @Test func d22TheCardRenameFieldHugsTheName() throws {
        let style = KType.buttonPrimary
        let short = YourLibraryRenameField.hugWidth("Fuji", style: style)
        let long = YourLibraryRenameField.hugWidth("Fuji dawn at the lake", style: style)
        #expect(short > KMetrics.YourLibrary.renameCaret && short < long)
        #expect(YourLibraryRenameField.hugWidth("", style: style) == YourLibraryRenameField.hugWidth("Name", style: style))
        let library = try Self.source("App/YourLibrary/YourLibraryView.swift")
        #expect(library.contains("cancel: cancelRename, end: endRename, hugs: true)"))
        #expect(library.components(separatedBy: "hugs: true").count - 1 == 1)
    }

    // MARK: D24

    @Test func d24CuratorIconSizes() {
        typealias M = KMetrics.Curator
        #expect(M.renameIcon == 17 && M.plusIcon == 13 && M.checkIcon == 15)
        #expect(M.nearIcon == 15 && M.nearArrowIcon == 13 && M.starIcon == 12)
    }

    // MARK: D28 (source only)

    @Test func d28PasteDrawsTheCommandGlyph() throws {
        let image = try Self.source("App/Image/ImageDoorView.swift")
        #expect(image.contains("ButtonShortcut(modifiers: [.command], key: \"V\")"))
        #expect(!image.contains("\"⌘V\""))
    }

    // MARK: D34

    @Test func d34WheelHairlinesStartInTheWashPeach() throws {
        #expect(KColor.harmonyHairlinePeachToken.dark == RGBA(0xf4ae94))
        let wheel = try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        #expect(wheel.contains("KColor.harmonyHairlinePeach.opacity(W.innerFromOpacity)"))
        #expect(wheel.contains("KColor.harmonyHairlinePeach.opacity(W.outerOpacity)"))
        #expect(!wheel.contains("KColor.glowFrom.opacity"))
    }

    // MARK: D35

    @Test func d35WheelKeycapsAreSecondaryWith7AtTheSides() throws {
        #expect(KMetrics.HarmonyWheel.keyPaddingX == 7)
        #expect(KMetrics.Keycap.insets(paddingX: 7).x == 8)
        let wheel = try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        #expect(wheel.contains("Keycap(modifiers: [], key: \"←\", colour: KColor.textSecondary, paddingX: W.keyPaddingX)"))
    }

    // MARK: D43

    @Test func d43SmallPrimaryLabelIs600() {
        #expect(KButtonStyle.Size.small.label(.primary) == KType.captionStrong && KType.captionStrong.weight == 600)
        #expect(KButtonStyle.Size.small.label(.ghost) == KType.captionMedium)
    }

    // MARK: D45

    @Test func d45NoDividerUnderTheLastRow() {
        let c = OKLCH(L: 0.5, C: 0.1, h: 200)
        let rows = (0..<3).map { _ in HistoryPreviewRow(id: UUID(), name: "Tone", then: c, now: c, deltaE: "ΔE 0.000") }
        #expect(HistoryPreviewModel.dividesBelow(rows[0], in: rows))
        #expect(HistoryPreviewModel.dividesBelow(rows[1], in: rows))
        #expect(!HistoryPreviewModel.dividesBelow(rows[2], in: rows))
    }

    // MARK: D46 (source only)

    @Test func d46SaveThisVersionSitsAtTheBottom() throws {
        let history = try Self.source("App/Iterate/HistoryViews.swift")
        #expect(history.contains("Spacer(minLength: 0)\n            Button { CommandRouter.perform(.saveVersion"))
    }

    // MARK: D49

    @Test func d49SevenToneLockGlyphIs12() {
        #expect(IterateCardLayout.seven.lockIcon == 12)
        #expect(IterateCardLayout.standard.lockIcon == 14)
    }

    // MARK: D56 (source only)

    @Test func d56FixOptionFills() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains(".background(shape.fill(selected ? KColor.ghostTop : KColor.panelTop))"))
        #expect(KColor.ghostTopToken.dark == RGBA(0x26272b) && KColor.panelTopToken.dark == RGBA(0x1a1b1e))
    }

    // MARK: D62

    @Test func d62DarkTablePadding() throws {
        #expect(KMetrics.Systemize.darkTablePadding == 6)
        #expect(try Self.source("App/Systemize/SystemizeFailureViews.swift").contains(".padding(M.darkTablePadding)"))
    }

    // MARK: D65

    @Test func d65KindSegmentsAre34High() throws {
        #expect(KSegmented<Int>.Size.field.height == 34)
        #expect(try Self.source("App/Systemize/SystemizeFailureViews.swift")
            .contains("options: SystemizeNewToken.Kind.allCases.map { ($0, $0.title) }, size: .field)"))
    }

    // MARK: D66 (source only)

    @Test func d66NameFieldIsMono14() throws {
        let views = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(views.contains("TextField(\"\", text: $draft.name)\n                .textFieldStyle(.plain)\n                .textStyle(KType.mono14)"))
    }
}

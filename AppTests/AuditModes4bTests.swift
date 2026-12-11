import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 4 (docs/audit/04-modes-access-copy.md), fixes part 2: one test per entry. Entries marked "source" are
/// checked only by reading the source: the behaviour lives in a view's modifiers (accessibility, tooltips, keys),
/// which a test cannot press without putting a window on screen.
@MainActor @Suite(.serialized) struct AuditModes4bTests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }
    /// 1200 x 760, 1320 x 760 and a large display.
    static let windows = [PanelFitTests.minimum, PanelFitTests.inspectorEdge, PanelFitTests.large]

    // MARK: Mode

    @Test func a8RingsTakeTheCardStrokeInLight() throws {
        for token in [KColor.imageThumbRingToken, KColor.iterateSampleRingToken] {
            #expect(token.light == KColor.cardStrokeTopToken.light, "\(token.name)")
            #expect(token.dark == RGBA(0xffffff, alpha: 0.08), "\(token.name) keeps its dark value")
        }
        let picker = try Self.source("App/Wallpapers/WallpaperTonePicker.swift")
        #expect(!picker.contains("KColor.wallpaperChipStroke,") && picker.contains("KColor.wallpaperToneChipStroke"))
    }

    @Test func a9PopoversFollowTheAppsAppearance() {
        #expect(WallpaperPopoverSlot.panelAppearance(NSAppearance(named: .darkAqua)) == nil)
        #expect(WallpaperPopoverSlot.panelAppearance(NSAppearance(named: .aqua)) == nil)
    }

    // MARK: Window

    @Test func a13NarrowCardsKeepTheBadgeAndDropTheNumber() {
        let seven = IterateCardLayout.forToneCount(7)
        #expect(seven.showsNumber(cardWidth: seven.topRowWidth + 2 * seven.padding + 0.5))
        #expect(!seven.showsNumber(cardWidth: seven.topRowWidth + 2 * seven.padding - 1))
        // Without the number, the top row fits every card at every size, 8 to 11 tones (12 at 1320 x 760 is 48 wide,
        // under the badge and padding's 50: the part of A13 left open).
        for window in Self.windows {
            let row = ShellLayout.mainContentSize(window: window, inspector: true).width
            for n in 8...11 {
                let card = IterateCardLayout.cardWidth(toneCount: n, row: row)
                #expect(card >= IterateCardLayout.forToneCount(n).leastCardWidth, "\(n) tones at \(window): \(card)")
            }
        }
    }

    /// Source: tooltips.
    @Test func a15CutNamesHaveTooltips() throws {
        #expect(ToolbarPaletteName.renameHelp("Fuji dawn") == "Rename Fuji dawn")
        #expect(ToolbarPaletteName.renameHelp(nil) == "Rename")
        for (path, needle) in [("App/Iterate/IterateView.swift", ".help(name)"),
                               ("App/YourLibrary/YourLibraryView.swift", ".help(card.name)"),
                               ("App/Start/StartView.swift", ".help(card.name)"),
                               ("App/Library/LibraryView.swift", ".help(item.name)")] {
            #expect(try Self.source(path).contains(needle), "\(path)")
        }
    }

    /// Source: the caption's line limit.
    @Test func a16TheNewWallpaperCaptionTakesTwoLines() throws {
        let home = try Self.source("App/Wallpapers/WallpapersHomeView.swift")
        #expect(home.contains("Text(\"From the open palette or any in Your library\")"))
        #expect(home.contains(".lineLimit(2)"))
    }

    // MARK: Access

    @Test func a28TheLightnessChartHasAValuePerStep() {
        #expect(LightnessChart.spokenStep(ramp: "fuji", step: 300) == "fuji.300")
        #expect(LightnessChart.spokenLightness(0.82) == "lightness 0.82")
        #expect(LightnessChart.nudged(0.82, up: true) == 0.83)
        #expect(LightnessChart.nudged(1, up: true) == 1)
        #expect(LightnessChart.nudged(KMetrics.Systemize.chartFloor, up: false) == KMetrics.Systemize.chartFloor)
    }

    @Test func a29TheColourMapHasAValuePerDot() {
        let c = OKLCH(L: 0.7, C: 0.14, h: 42.2)
        #expect(ColourMapCard.spoken(name: "Sunrise", colour: c, view: .chroma) == "Sunrise, hue 42, chroma 0.140")
        #expect(ColourMapCard.spoken(name: "Sunrise", colour: c, view: .light) == "Sunrise, hue 42, lightness 0.70")
    }

    @Test func a30TheTemperatureRangeHasAdjustableEnds() {
        #expect(LibraryModel.adjustedRange(-0.5...0.5, upperEnd: true, up: true) == -0.5...0.6)
        #expect(LibraryModel.adjustedRange(-0.5...0.5, upperEnd: false, up: true) == -0.4...0.5)
        #expect(LibraryModel.adjustedRange(0.2...0.3, upperEnd: false, up: true) == 0.2...0.3, "the ends never cross")
        #expect(LibraryModel.adjustedRange(0.2...0.3, upperEnd: true, up: false) == 0.2...0.3)
        #expect(LibraryModel.adjustedRange(-1...1, upperEnd: true, up: true) == -1...1)
    }

    @Test func a31MoodDialsResetWithoutADoubleClick() throws {
        #expect(MoodDial.resetKeys == [.delete, .deleteForward])
        #expect(try Self.source("App/Iterate/IterateView.swift").contains(".accessibilityAction(named: \"Reset\") { session.dialReset(dial) }"))
    }

    /// Source: accessibility values.
    @Test func a32AMixedRulerSaysMixed() throws {
        let ruler = try Self.source("App/DesignSystem/Controls/KCompactRuler.swift")
        #expect(ruler.contains(".accessibilityValue(spokenValue)"))
        #expect(ruler.contains("private var spokenValue: String { valueText ?? spec.format.string(model.value) }"))
    }

    /// Source: accessibility hiding.
    @Test func a33RulersSayTheirNameAndValueOnce() throws {
        let compact = try Self.source("App/DesignSystem/Controls/KCompactRuler.swift")
        #expect(compact.contains("}\n            .accessibilityHidden(true)\n            well"))
        let ruler = try Self.source("App/DesignSystem/Controls/KRuler.swift")
        #expect(ruler.components(separatedBy: ".accessibilityHidden(true)").count - 1 >= 2)
    }

    @Test func a34KeepTextReadableIsALabel() throws {
        #expect(RoleShuffleView.keepReadable == "Keep text readable, always on")
        let apply = try Self.source("App/Apply/ApplyView.swift")
        #expect(apply.contains(".focusable(false)") && !apply.contains(".accessibilityAddTraits(.isSelected)\n                    RoleShuffleButton"))
    }

    /// Source: accessibility values.
    @Test func a35SwatchesSayTheirColours() throws {
        #expect(HarmonyResultSwatches.hex(OKLCH(L: 1, C: 0, h: 0)) == "#ffffff")
        #expect(try Self.source("App/Seed/SeedDoorView.swift").contains(".accessibilityValue(card.tones.map { HarmonyResultSwatches.hex($0.colour) }"))
        #expect(try Self.source("App/Image/ImageDoorView.swift").contains(".accessibilityValue(HarmonyResultSwatches.hex(card.colour))"))
    }

    /// Source: where the labels and actions sit.
    @Test func a36CardsCarryTheirLabelsAndActions() throws {
        let image = try Self.source("App/Image/ImageDoorView.swift")
        let label = try #require(image.range(of: ".accessibilityValue(HarmonyResultSwatches.hex(card.colour))"))
        let overlay = try #require(image.range(of: ".overlay(alignment: .topTrailing) {", range: label.upperBound..<image.endIndex))
        #expect(label.upperBound < overlay.lowerBound, "the card's label sits before the Unlock overlay")
        #expect(try Self.source("App/Seed/SeedDoorView.swift").contains(".accessibilityAction { model.selected = index; focused = true }"))
        #expect(try Self.source("App/Iterate/IterateView.swift").contains(".accessibilityAction { session.clickCard(c.id, adding: false, clickCount: 1) }"))
    }

    @Test func a37SeeThroughFillsHaveOpaqueValuesThatExist() {
        let existing = Set(KColor.all.flatMap { [$0.dark, $0.light] })
        for token in [KColor.imagePinLabelToken, KColor.wallpaperChipFillToken, KColor.wallpaperToastFillToken] {
            let dark = token.reducedDark, light = token.reducedLight
            #expect(dark?.a == 1 && light?.a == 1, "\(token.name) is opaque under Reduce Transparency")
            #expect(dark.map(existing.contains) == true && light.map(existing.contains) == true,
                    "\(token.name): no new colour value")
        }
        #expect(KColor.imagePinLabelToken.reducedDark == KColor.bgWindowToken.dark)
        #expect(KColor.wallpaperToastFillToken.reducedDark == KColor.bgPanelToken.dark)
    }

    @Test func a38ShortcutHintsSayShortcut() throws {
        #expect(KShortcutHint.text("I") == "Shortcut: I")
        for path in ["App/Seed/SeedDoorView.swift", "App/Image/ImageDoorView.swift", "App/Start/StartView.swift",
                     "App/Library/LibraryInspector.swift", "App/Topic/TopicView.swift", "App/Harmony/HarmonyDoorView.swift",
                     "App/YourLibrary/YourLibraryInspector.swift", "App/DesignSystem/Controls/KSearchPill.swift"] {
            let s = try Self.source(path)
            #expect(!s.contains(".accessibilityHint(\"Return\")") && !s.contains(".accessibilityHint(\"I\")")
                    && !s.contains(".accessibilityHint(\"Command K\")"), "\(path)")
        }
    }

    // MARK: Copy

    @Test func a40StoreErrorsAreWrittenPlainly() throws {
        #expect(StoreError.writeFailed("disk full").message == "The file couldn’t be saved: disk full")
        #expect(StoreError.writeDenied("read-only").message == "The file couldn’t be saved here: read-only")
        #expect(StoreError.imageEncodingFailed.message == "The thumbnail couldn’t be written.")
        let store = try Self.source("Packages/KoppsaStore/Sources/KoppsaStore/PaletteStore.swift")
        #expect(store.contains("return \"\\(file) is damaged.\"") && !store.contains("is damaged: \\(c.debugDescription)\"\n"))
        #expect(!store.contains("\\(file) cannot be read"))
    }

    @Test func a43YourLibraryIsAName() {
        #expect(LibraryInspector.addLabel == "Add to Your library")
        #expect(LibraryInspector.savedLabel == "In Your library")
        #expect(StartView.openFailure("Harbour fog") == "Couldn’t open Harbour fog. Try again, or find it in Library.")
    }

    @Test func a44OneFailureOneWording() throws {
        #expect(LibraryInspector.addFailed == "Couldn’t add the palette to Your library")
        #expect(try Self.source("App/Wallpapers/WallpapersModel.swift").contains("onError(LibraryInspector.addFailed)"))
        #expect(!(try Self.source("App/Library/LibraryInspector.swift")).contains("Couldn’t add it"))
    }

    /// Source: the sheet's and the menu's titles.
    @Test func a45TheShortcutsSheetUsesTheMenuTitles() throws {
        let sheet = try Self.source("App/Commands/Shortcuts.swift")
        let menu = try Self.source("App/Commands/KoppsaMenus.swift")
        for title in ["Save version", "Duplicate", "Shuffle within mood"] {
            #expect(sheet.contains("r(\"\(title)\"") && menu.contains("i(\"\(title)\""), "\(title)")
        }
        #expect(!sheet.contains("Save this version") && !sheet.contains("Duplicate palette") && !sheet.contains("within the mood"))
    }

    @Test func a46NewProjectHasNoEllipsis() {
        #expect(YourLibraryMenu.newProject == "New project")
    }

    /// Source: the Curator's button.
    @Test func a47NoButtonHasAnEllipsis() throws {
        let curator = try Self.source("App/Curator/CuratorView.swift")
        #expect(curator.contains("Text(\"Choose folder\")") && !curator.contains("Choose folder…"))
    }

    /// Source: tooltips.
    @Test func a48TooltipKeysAreGlyphs() throws {
        for path in ["App/Wallpapers/WallpaperHandlesOverlay.swift", "App/Wallpapers/WallpaperSelectionCard.swift"] {
            let s = try Self.source(path)
            #expect(s.contains(".help(\"Change tone (↵)\")") && !s.contains("(Return)"), "\(path)")
        }
    }

    /// Source (the KoppsaLibrary package's ValidationTests check the messages themselves).
    @Test func a50CuratorMessagesUseCurlyQuotes() throws {
        for path in ["Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift",
                     "Packages/KoppsaLibrary/Sources/KoppsaLibrary/LibrarySource.swift"] {
            let s = try Self.source(path)
            #expect(!s.contains("'\\(") && !s.contains("cannot") && !s.contains("can not"), "\(path)")
        }
        let curator = try Self.source("App/Curator/CuratorView.swift")
        #expect(curator.contains("Button(\"Done\", action: dismiss)") && !curator.contains("Button(\"OK\""))
        #expect(try Self.source("App/Curator/CollectionsEditorView.swift").contains("\\u{201C}\\(collection.id)\\u{201D}"))
    }

    /// Source: the release notes file.
    @Test func a51ReleaseNotesNameWallpapers() throws {
        let notes = try Self.source("docs/release-notes/1.0.0.md")
        #expect(notes.contains("\nWallpapers: Make a wallpaper from any palette"))
        #expect(!notes.contains("—") && !notes.contains("GitHub"))
    }
}

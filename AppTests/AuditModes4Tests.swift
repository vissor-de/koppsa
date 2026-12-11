import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 4 (docs/audit/04-modes-access-copy.md), fixes part 1: one test per entry. Entries marked "source" are
/// checked only by reading the source: the behaviour lives in a view's modifiers, which a test cannot press without
/// putting a window on screen.
@MainActor @Suite(.serialized) struct AuditModes4Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    /// What would be spoken while `body` runs; nothing is posted.
    static func spoken(_ body: () -> Void) -> [(String, Bool)] {
        var said: [(String, Bool)] = []
        KAnnounce.record = { said.append(($0, $1)) }
        defer { KAnnounce.record = nil }
        body()
        return said
    }

    // MARK: Broken

    @Test func a1HarmonyTakesExistingLightValues() {
        let pairs: [(ColorToken, ColorToken)] = [
            (KColor.harmonyDiscCentreToken, KColor.dialKnobEdgeToken), (KColor.harmonyDiscEdgeToken, KColor.wellToken),
            (KColor.harmonyDiscStrokeToken, KColor.swatchStrokeToken), (KColor.harmonyGuideToken, KColor.wellStrokeToken),
            (KColor.harmonyTickMinorToken, KColor.rulerTickMidToken),
            (KColor.harmonyTickMajorToken, KColor.rulerTickMajorToken),
            (KColor.harmonyCardTopToken, KColor.cardTopToken), (KColor.harmonyCardBottomToken, KColor.bgCardToken),
            (KColor.harmonyHairlineInnerMidToken, KColor.cardStrokeTopToken),
            (KColor.harmonyHairlineOuterMidToken, KColor.cardStrokeBottomToken),
            (KColor.harmonyCardStrokeStartToken, KColor.cardStrokeTopToken),
            (KColor.harmonyCardStrokeMidToken, KColor.cardStrokeBottomToken),
        ]
        for (harmony, source) in pairs {
            #expect(harmony.light == source.light, "\(harmony.name)")
            #expect(harmony.source == .lightOf(source.name), "\(harmony.name)")
        }
        // No Harmony colour is left without a light value.
        #expect(!KColor.all.contains { $0.name.hasPrefix("harmony.") && $0.source == .unmatched })
    }

    @Test func a10EmptyYourLibraryHasNoInspector() throws {
        #expect(!ShellView.yourLibraryShowsInspector(nil))
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("return !model.isEmpty"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains(".frame(maxWidth: M.emptyWaysWidth)"))
    }

    /// Source: the rail is a view's layout.
    @Test func a11TheRailScrollsWhenItDoesNotFit() throws {
        let rail = try Self.source("App/Shell/SidebarView.swift")
        #expect(rail.contains("FitOrScroll { column(selected: selected, curate: curate) }")
                || rail.contains("FitOrScroll {\n"), "the rail sits in FitOrScroll")
        #expect(rail.contains(".frame(maxHeight: .infinity)"))
    }

    // MARK: Visible and decided

    /// Source: ViewThatFits picks the stacked header when the row does not fit.
    @Test func a12TheMapHeaderStacksWhenItDoesNotFit() throws {
        let map = try Self.source("App/Iterate/ColourMap.swift")
        #expect(map.contains("ViewThatFits(in: .horizontal)"))
        #expect(map.contains("VStack(alignment: .leading, spacing: KMetrics.Space.x8)"))
    }

    @Test func a13NarrowCardsDropTheHex() throws {
        let seven = IterateCardLayout.forToneCount(7)
        #expect(seven.showsHex(cardWidth: seven.hexWidth + 2 * seven.padding + 0.5))
        #expect(!seven.showsHex(cardWidth: seven.hexWidth + 2 * seven.padding - 1))
        #expect(try Self.source("App/Iterate/IterateView.swift").contains("Color.clear.frame(width: 0, height: 0)"))
    }

    @Test func a14RoleCardsHaveTheirWholeTextAsATooltip() throws {
        let item = RoleBarItem(role: .background, title: "Background", toneName: "Midnight harbour",
                               colour: OKLCH(L: 0.2, C: 0.02, h: 250))
        #expect(item.help == "Background: Midnight harbour")
        #expect(try Self.source("App/Apply/ApplyView.swift").contains(".help(item.help)"))
    }

    @Test func a17GridsAddColumnsOnLargeDisplays() {
        let window = CGSize(width: KMetrics.Window.defaultWidth, height: KMetrics.Window.defaultHeight)
        let drawn = ShellLayout.mainContentSize(window: window, inspector: true).width
        let gap = KMetrics.Space.x16
        #expect(ShellLayout.gridColumns(width: drawn, drawn: 3, gap: gap, inspector: true) == 3)
        #expect(ShellLayout.gridColumns(width: drawn - 100, drawn: 3, gap: gap, inspector: true) == 3, "never fewer")
        let card = (drawn - 2 * gap) / 3
        #expect(ShellLayout.gridColumns(width: 5 * card + 4 * gap, drawn: 3, gap: gap, inspector: true) == 5)
        #expect(ShellLayout.gridColumns(width: .nan, drawn: 3, gap: gap, inspector: true) == 3)
    }

    @Test func a19ToastsUndoAndResultsAreAnnounced() throws {
        let center = ToastCenter()
        let said = Self.spoken {
            center.push(.message("Couldn’t save"), kind: .error)
            center.push(.message("Saved"), kind: .info)
        }
        #expect(said.map(\.0) == ["Couldn’t save", "Saved"])
        #expect(said.map(\.1) == [true, false], "errors are said with high priority")
        #expect(ImageDoorModel.announcement(toneCount: 1) == "1 tone from the image")
        #expect(ImageDoorModel.announcement(toneCount: 6) == "6 tones from the image")
        let undo = try Self.source("App/Commands/UndoPlace.swift")
        #expect(undo.contains("KAnnounce.post(") && undo.contains("undoTitle") && undo.contains("redoTitle"))
        #expect(try Self.source("App/Topic/TopicModel.swift").contains("KAnnounce.post(Self.announcement("))
    }

    @Test func a20WallpaperProblemsStayUntilClosed() throws {
        #expect(ShellView.toastKind(WallpaperToast(kind: .problem, title: "Couldn’t export")) == .error)
        #expect(ShellView.toastKind(WallpaperToast(kind: .done, title: "Exported")) == .info)
        #expect(try Self.source("App/Shell/ToastCenter.swift").contains("close: toast.kind == .error ?"))
    }

    @Test func a21MovingTheSelectionIsAnnounced() throws {
        let warm = LibraryFilterOption(title: "Warm", filters: LibraryFilters(), selected: false, count: 23)
        #expect(LibraryMenuKeys.spoken(warm) == "Warm, 23 palettes")
        for (path, needle) in [("App/Commands/CommandPalette.swift", "KAnnounce.post(Self.spoken("),
                               ("App/Library/LibraryView.swift", "LibraryMenuKeys.spoken("),
                               ("App/Library/LibraryModel.swift", "KAnnounce.post("),
                               ("App/YourLibrary/YourLibraryModel.swift", "KAnnounce.post("),
                               ("App/Wallpapers/WallpapersHomeView.swift", "KAnnounce.post("),
                               ("App/Seed/SeedDoorModel.swift", "KAnnounce.post("),
                               ("App/Topic/TopicModel.swift", "selectedProposal")] {
            #expect(try Self.source(path).contains(needle), "\(path)")
        }
    }

    @Test func a23PassAndFailAreNotColourAlone() throws {
        #expect(ContrastVerdict.spoken("4.62", passes: true) == "4.62, passes")
        #expect(ContrastVerdict.spoken("2.10", passes: false) == "2.10, fails")
        for path in ["App/Iterate/ToneSelectedViews.swift", "App/Systemize/SystemizeView.swift", "App/Apply/ApplyView.swift"] {
            #expect(try Self.source(path).contains("FailMark()"), "\(path)")
        }
        #expect(try Self.source("App/Systemize/SystemizeView.swift").contains(".accessibilityLabel(c.help)"))
    }

    @Test func a24ContrastCellsSayTheirPair() {
        let dusk = OKLCH(L: 0.3, C: 0.05, h: 260), sand = OKLCH(L: 0.85, C: 0.04, h: 80)
        let cell = PaletteInspectorModel.Cell(background: dusk, text: sand, ratio: "8.2", dimmed: false)
        #expect(PaletteInspectorModel.spoken(cell, row: "Dusk", column: "Sand") == "Sand on Dusk, 8.2 to 1")
        let faint = PaletteInspectorModel.Cell(background: dusk, text: dusk, ratio: "1.4", dimmed: true)
        #expect(PaletteInspectorModel.spoken(faint, row: "Dusk", column: "Slate") == "Slate on Dusk, 1.4 to 1, below 3 to 1")
    }

    @Test func a25PinsMoveWithoutTheMouse() throws {
        #expect(ImageDoorView.nudge(.leftArrow)! == (-1, 0))
        #expect(ImageDoorView.nudge(.downArrow)! == (0, 1))
        #expect(ImageDoorView.nudge(.return) == nil)
        let pin = ImagePin(id: UUID(), position: CGPoint(x: 0.42, y: 0.18), colour: OKLCH(L: 0.5, C: 0.1, h: 250))
        #expect(ImageDoorModel.pinValue(pin).hasSuffix(", 42% across, 18% down"))
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains(".accessibilityAction(named: \"Move left\")"))
    }

    /// Source: Return and digits open the field on the focused wheel.
    @Test func a26TheBaseHueIsTypedFromTheKeyboard() throws {
        #expect(KHarmonyWheel.spokenLabel("Triad") == "Hue wheel, Triad", "the hue is said once, as the value")
        let wheel = try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        #expect(wheel.contains(".onKeyPress(.return)") && wheel.contains("characters: .decimalDigits"))
        #expect(wheel.contains(".accessibilityAction(named: \"Type a base hue\")"))
    }

    @Test func a27OrderChangesWithoutADrag() throws {
        #expect(KReorder.stepped([1, 2, 3], moving: 2, by: -1) == [2, 1, 3])
        #expect(KReorder.stepped([1, 2, 3], moving: 2, by: 1) == [1, 3, 2])
        #expect(KReorder.stepped([1, 2, 3], moving: 1, by: -1) == nil)
        #expect(KReorder.stepped([1, 2, 3], moving: 3, by: 1) == nil)
        #expect(KReorder.stepped([1, 2, 3], moving: 9, by: 1) == nil)
        for path in ["App/YourLibrary/YourLibraryView.swift", "App/Wallpapers/WallpaperInspectorView.swift"] {
            let s = try Self.source(path)
            #expect(s.contains("accessibilityAction(named: KReorder.earlier)") && s.contains("Button(KReorder.later)"),
                    "\(path)")
        }
    }

    @Test func a39TokenErrorsUseCurlyQuotes() {
        for error in [TokenError.duplicateName("ink"), .reservedName("ink"), .invalidPrefix("X"),
                      .tailwindNameCollision("ink")] {
            #expect(error.message.contains("\u{201C}") && error.message.contains("\u{201D}"), "\(error)")
            #expect(!error.message.hasPrefix("\""), "\(error)")
        }
        // The selector example is code and keeps its straight quotes.
        #expect(TokenError.invalidSelector("x").message.contains("[data-theme=\"dark\"]"))
    }

    @Test func a41DatesAreInTheAppsLanguage() throws {
        #expect(AppLocale.text.language.languageCode == .english)
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        #expect(PaletteInspectorView.savedText(saved: now.addingTimeInterval(-7200), now: now) == "Saved 2 hours ago")
        // No date or relative time formatter takes the Mac's locale.
        for path in ["App/Iterate/ToneSelectedViews.swift", "App/Wallpapers/WallpaperAccessibility.swift"] {
            #expect(!(try Self.source(path)).contains("RelativeDateTimeFormatter()"), "\(path)")
        }
        #expect(!(try Self.source("App/Services/ExtractionService.swift")).contains("ByteCountFormatter.string"))
    }

    @Test func a6UnknownWordsAreSecondaryWithNoUnderline() throws {
        #expect(!KColor.all.contains { $0.name == "wallpaper.describe.unknown" })
        let view = try Self.source("App/Wallpapers/WallpaperDescribeView.swift")
        #expect(view.contains("return (range, [.foregroundColor: KColor.textSecondaryToken.nsColor])"))
    }

    @Test func a52TheFirstLaunchExampleIsKept() {
        #expect(StartModel.exampleTopic == "mount fuji at dawn")
    }
}

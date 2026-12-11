import CoreGraphics
import Foundation
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Control outlines, the size pill, the size menu and menu anchoring (Visar's screen review): no gradient outline on
/// controls, the system focus ring only on the focused control, Shuffle unlocked with one outline, the size pill's
/// text clear of its edge, plain size menu rows with unique names, and every ⋯ and popover menu directly under its
/// button. Logic and source only: no windows.
@MainActor @Suite struct ControlOutlineTests {
    typealias P = WallpaperPopoverPlacement

    private static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Every Swift file under App/, by path from the repository root.
    private static func appSources() throws -> [(path: String, text: String)] {
        let root = AppSource.root
        let app = root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        return try files.map { url in
            // Both sides resolved: a checkout under /tmp is listed as /private/tmp.
            let path = url.resolvingSymlinksInPath().path
                .replacingOccurrences(of: root.resolvingSymlinksInPath().path + "/", with: "")
            return (path, try String(contentsOf: url, encoding: .utf8))
        }.sorted { $0.path < $1.path }
    }

    private static func count(_ pattern: String, in text: String) throws -> Int {
        try NSRegularExpression(pattern: pattern).numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    // MARK: A2, the gradient stroke

    /// The glow drawn as a stroke, in any of its forms.
    private static let glowStroke = #"KGlowBorder\(|GradientBorder\(shape:[^\n]*KGradient\.glow|strokeBorder\(KGradient\.glow|kGradientStroke\([^\n]*\.glow\)"#

    /// Where the screens draw the glow ring: icon discs, toasts, pills, the Start and Topic fields, Describe it's bar
    /// (screen 92) and the glow button (Shuffle unlocked, screen 13). Not one is a focus ring or a control's outline.
    private static let glowStrokeAllowed: [String: Int] = [
        "App/DesignSystem/Controls/KButtonStyle.swift": 1,  // the glow button's own border
        "App/YourLibrary/YourLibraryView.swift": 1,  // the empty page's icon discs
        "App/Iterate/ToneSelectedViews.swift": 1,  // the Copied toast
        "App/Shell/MainArea.swift": 1,  // the warning's icon disc
        "App/Shell/UpdateViews.swift": 1,  // the update pill
        "App/Shell/ToastCenter.swift": 1,  // toasts
        "App/Start/StartView.swift": 2,  // the door icon discs and the field
        "App/Topic/TopicView.swift": 2,  // the icon disc and the field
        "App/Curator/CuratorView.swift": 1,  // the library version pill
        "App/Library/LibraryView.swift": 1,  // the no-results icon disc
        "App/Image/ImageDoorView.swift": 2,  // the drop zone's and the no-colours icon discs
        "App/Export/ExportDialogs.swift": 2,  // the done disc and the Exported toast
        "App/Wallpapers/WallpaperDescribeView.swift": 1,  // Describe it's bar (screen 92)
    ]

    @Test func theGradientStrokeIsAppliedNowhereElse() throws {
        var found: [String: Int] = [:]
        for file in try Self.appSources() where file.path != "App/DesignSystem/Gradients.swift" {
            let n = try Self.count(Self.glowStroke, in: file.text)
            if n > 0 { found[file.path] = n }
        }
        #expect(found == Self.glowStrokeAllowed, "a gradient outline on a control: \(found)")
        // The focus ring is never the glow, and no stroke is called focus.
        let style = try Self.source("App/DesignSystem/Controls/KButtonStyle.swift")
        let ring = try #require(style.range(of: "struct FocusBorder"))
        let ringBody = String(style[ring.lowerBound...].prefix(1400))
        #expect(!ringBody.contains("glow") && !ringBody.contains("Gradient"))
        #expect(ringBody.contains("KFocusOutline.token(on: surface)"), "a grey outline, never the system's blue")
        #expect(!(try Self.source("App/DesignSystem/Surfaces/KSurfaces.swift")).contains("case focus"))
    }

    @Test func focusShowsOnlyOnTheControlThatHoldsIt() throws {
        // Without keyboard navigation a button can't hold focus: the reported flag is the page's.
        #expect(!KControlFocus.shows(reported: true, buttonsTakeFocus: false))
        #expect(KControlFocus.shows(reported: true, buttonsTakeFocus: true))
        #expect(!KControlFocus.shows(reported: false, buttonsTakeFocus: true))
        // Every style that reads the environment's focus goes through it.
        for file in try Self.appSources() {
            let reads = try Self.count(#"@Environment\(\\\.isFocused\) private var \w+"#, in: file.text)
            let gated = try Self.count(#"@Environment\(\\\.isFocused\) private var focusReported"#, in: file.text)
            let owned = try Self.count(#"KControlFocus\.own\(focusReported\)"#, in: file.text)
            #expect(reads == gated && gated == owned, "\(file.path) reads the page's focus")
        }
    }

    @Test func shuffleUnlockedHasExactlyOneOutline() throws {
        let style = try Self.source("App/DesignSystem/Controls/KButtonStyle.swift")
        let start = try #require(style.range(of: "@ViewBuilder private func border(_ shape: Capsule)"))
        let border = String(style[start.lowerBound...].prefix(1200))
        #expect(border.components(separatedBy: "KGlowBorder(").count - 1 == 1, "the glow is its one outline")
        // A focus ring only inside the focus condition, never at rest.
        let focus = try #require(border.range(of: "if isFocused || forceFocus {"))
        #expect(!border[..<focus.lowerBound].contains("FocusBorder("))
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains("Text(\"Shuffle unlocked\")"))
        #expect(iterate.contains(".buttonStyle(KButtonStyle(kind: .glow, size: .large))"))
    }

    // MARK: A3, the size pill

    @Test func theSizePillFitsItsLargestSize() throws {
        typealias B = WallpaperOutputButton
        #expect(B.height == KMetrics.Wallpaper.handlesHeight)
        #expect(B.paddingX == KMetrics.Wallpaper.handlesPaddingX)
        #expect(B.textStyle == KType.caption)
        let sizes = ["8192 × 8192", "6016 × 3384", "16 × 16"] + WallpaperPreset.all.map { WallpaperDisplay.label($0.size) }
        for text in sizes {
            let drawn = B.textStyle.width(text)
            #expect(drawn > 0)
            #expect(B.width(text: text) - drawn >= 2 * B.paddingX, "\(text) touches the pill's edge")
        }
        let view = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        let start = try #require(view.range(of: "struct WallpaperOutputButton"))
        let button = String(view[start.lowerBound...].prefix(3200))
        #expect(button.contains(".padding(.horizontal, Self.paddingX)") && button.contains(".frame(height: Self.height)"))
        #expect(button.contains(".fixedSize()"), "sized to its content")
    }

    // MARK: A4, the size menu

    @Test func theSizeMenuNamesAreUnique() {
        let names = WallpaperPreset.all.map(\.name)
        #expect(Set(names).count == names.count, "\(names)")
        #expect(WallpaperPreset.named("iphone")?.name == "iPhone Pro Max")
        #expect(WallpaperPreset.named("iphone")?.size == WallpaperSize(width: 1320, height: 2868))
        #expect(WallpaperPreset.named("iphone-1179")?.name == "iPhone")
    }

    @Test func theSizeMenuRowsArePlainAndNeverTouch() throws {
        let view = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        let start = try #require(view.range(of: "private func row(_ name: String, _ detail: String, checked: Bool"))
        let row = String(view[start.lowerBound...].prefix(1600))
        #expect(!row.contains("strokeBorder") && !row.contains("FocusBorder") && !row.contains("menuSelected"))
        #expect(row.contains(".buttonStyle(KMenuRowStyle(selected: checked"), "fills only when chosen or hovered")
        // The row style fills 1 in from the row's top and bottom: two filled rows keep 2 apart.
        #expect(KMetrics.Shell.rowFillInsetY > 0)
        // The checkmark, the section labels and the dividers stay.
        #expect(row.contains("Icon(.check"))
        #expect(view.contains("group(\"This Mac’s displays\")") && view.contains("group(\"Common sizes\")"))
        #expect(view.components(separatedBy: "            divider\n").count - 1 == 2)
    }

    // MARK: A5, the Output card

    @Test func showCropOfOtherSizesIsWrittenOnce() throws {
        let view = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        #expect(view.components(separatedBy: "Text(\"Show crop of other sizes\")").count - 1 == 1)
        #expect(view.contains("set: { editor.output.showCrops = $0 }),\n                        showsTitle: false)"))
        let toggle = try Self.source("App/DesignSystem/Controls/KToggle.swift")
        #expect(toggle.contains("Toggle(isOn: $isOn) { EmptyView() }") && toggle.contains(".accessibilityLabel(title)"))
    }

    // MARK: A6, menu anchoring

    @Test func aMenuSitsSixUnderItsButtonRightEdgesAligned() {
        let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let button = CGRect(x: 1180, y: 700, width: 30, height: 30)
        let size = CGSize(width: 248, height: 230)
        let below = P.place(size: size, anchor: button, visible: visible, spec: P.menu)
        #expect(below.side == .below)
        #expect(below.frame.maxY == button.minY - 6, "6 pt under the button (AppKit's y is up)")
        #expect(below.frame.maxX == button.maxX, "right edges aligned")
        // No room below: above the button, the same gap and alignment.
        let low = CGRect(x: 1180, y: 60, width: 30, height: 30)
        let above = P.place(size: size, anchor: low, visible: visible, spec: P.menu)
        #expect(above.side == .above && above.frame.minY == low.maxY + 6 && above.frame.maxX == low.maxX)
        // AppKit menus take the same frame: the origin is its top left.
        let origin = KMenuPopUp.origin(menuSize: size, anchor: button, visible: visible)
        #expect(origin == CGPoint(x: button.maxX - size.width, y: button.minY - 6))
        let up = KMenuPopUp.origin(menuSize: size, anchor: low, visible: visible)
        #expect(up == CGPoint(x: low.maxX - size.width, y: low.maxY + 6 + size.height))
    }

    @Test func everyMenuUsesTheSharedAnchoring() throws {
        #expect(P.menu == P.Spec(side: .below, gap: 6, cross: .trailing))
        #expect(WallpaperMenuButton.spec == P.menu)  // the Wallpapers and editor inspectors' ⋯
        #expect(WallpaperPaletteMenu.spec == P.menu)  // From, Pick a palette
        #expect(LibraryView.filterMenuSpec == P.menu)  // Library's filter menus
        let output = try Self.source("App/Wallpapers/WallpaperOutputViews.swift")
        #expect(output.contains(".wallpaperPanel(isPresented: isOpen, spec: WallpaperPopoverPlacement.menu, design: .outputMenu,"))
        #expect(!(try Self.source("App/Wallpapers/WallpaperEditorView.swift")).contains("WallpaperOutputMenu("))
        #expect(try Self.source("App/Apply/ApplyView.swift").contains("KMenuPopUp.show(RoleMenu.make(session: session, role: role), under: view)"))
        let compare = try Self.source("App/Iterate/CompareView.swift")
        #expect(compare.contains("KMenuPopUp.show(menu, under: view)"))
        // No ⋯ left as a system pull-down, which places itself.
        for file in try Self.appSources() {
            let n = try Self.count(#"Menu \{[^\n]*\} label: \{\s*\n\s*Icon\(\.dots"#, in: file.text)
            #expect(n == 0, "\(file.path) has a ⋯ the system places")
        }
    }
}

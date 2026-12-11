import Foundation
import Testing
@testable import Koppsa

/// Menus: stronger hover fill. Every placed menu's row hovers with menu.row.hover, an existing grey step with more
/// contrast against the menu's fill than the old bg.card step, and the chosen row (menu.selected) stays one step
/// stronger, in both appearances. Logic and source only: no windows.
@MainActor @Suite struct MenuHoverTests {
    typealias I = KInteraction

    private static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// WCAG contrast between two opaque colours.
    static func contrast(_ a: RGBA, _ b: RGBA) -> Double {
        func channel(_ v: UInt8) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func lum(_ c: RGBA) -> Double { 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b) }
        let (x, y) = (lum(a), lum(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// The menus' fills: the wallpaper menus' gradient stops and Library's menu (bg.panel at 0.97, taken opaque).
    static let backgrounds = [KColor.wallpaperMenuTopToken, KColor.wallpaperMenuBottomToken, KColor.bgPanelToken]

    static func weakest(_ fill: ColorToken, _ scheme: I.Scheme) -> Double {
        backgrounds.map { contrast(I.value(fill, scheme), I.value($0, scheme)) }.min()!
    }

    @Test func theHoverFillStandsOffTheMenuAndTheChosenRow() {
        let hover = KColor.menuRowHoverToken
        let selected = KColor.menuSelectedToken
        // The old hover: the row rule's next step from bg.panel.
        let old = { (s: I.Scheme) in I.step(KColor.bgPanelToken, by: 1, scheme: s) }
        for scheme in [I.Scheme.dark, .light] {
            for bg in Self.backgrounds {
                #expect(I.value(hover, scheme) != I.value(bg, scheme), "\(scheme) hover on \(bg.name)")
                #expect(I.value(selected, scheme) != I.value(bg, scheme), "\(scheme) chosen on \(bg.name)")
            }
            #expect(I.value(hover, scheme) != I.value(selected, scheme), "\(scheme): hover and chosen differ")
            #expect(Self.weakest(hover, scheme) > Self.weakest(old(scheme), scheme), "\(scheme): stronger than before")
            #expect(Self.weakest(selected, scheme) > Self.weakest(hover, scheme), "\(scheme): the chosen row stronger")
            #expect(Self.contrast(I.value(hover, scheme), I.value(selected, scheme)) > 1.05, "\(scheme)")
            // Existing values only: the hover is a step of the app's grey scale; the chosen row an existing grey.
            #expect(I.surfaces.contains { I.value($0, scheme) == I.value(hover, scheme) })
            #expect(KColor.all.contains { $0.name != selected.name && I.value($0, scheme) == I.value(selected, scheme) })
        }
        #expect(hover.dark == KColor.navSelectedTopToken.dark && hover.light == KColor.bgControlToken.light)
        #expect(selected.dark == KColor.primaryBottomToken.dark && selected.light == KColor.dialKnobCentreToken.light)
    }

    @Test func aMenuRowFillsOnlyWhenChosenHoveredOrPressed() {
        #expect(I.menuRowFill(.rest, selected: false) == nil)
        #expect(I.menuRowFill(.hover, selected: false) == KColor.menuRowHoverToken)
        #expect(I.menuRowFill(.pressed, selected: false) == KColor.menuRowHoverToken)
        #expect(I.menuRowFill(.hover, selected: false, enabled: false) == nil)
        #expect(I.menuRowFill(.rest, selected: true) == KColor.menuSelectedToken)
        #expect(I.menuRowFill(.hover, selected: true) == KColor.menuSelectedToken)
        // Both fills sit 1 in from the row's top and bottom: filled rows keep 2 apart.
        #expect(KMetrics.Shell.rowFillInsetY > 0)
    }

    @Test func everyMenuUsesTheSharedRowStyle() throws {
        let style = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        #expect(style.contains("shape.fill(fill.color).padding(.vertical, KMetrics.Shell.rowFillInsetY)"))
        let menus: [(path: String, start: String, rows: Int)] = [
            ("App/Wallpapers/WallpaperOutputViews.swift", "struct WallpaperOutputMenu", 1),  // the size menu
            ("App/Wallpapers/WallpaperManageViews.swift", "struct WallpaperMenuPopover", 1),  // the ⋯ menus
            ("App/Wallpapers/WallpaperPaletteMenu.swift", "struct WallpaperPaletteMenu", 2),  // From, Pick a palette
            ("App/Library/LibraryView.swift", "struct LibraryFilterMenu", 1),  // Library's filter menus
        ]
        for menu in menus {
            let text = try Self.source(menu.path)
            let start = try #require(text.range(of: menu.start), "\(menu.path)")
            let rest = text[start.lowerBound...]
            // The menu's own type, to the next top-level declaration.
            let body = rest.range(of: "\n}\n").map { String(rest[..<$0.upperBound]) } ?? String(rest)
            #expect(body.components(separatedBy: ".buttonStyle(KMenuRowStyle(").count - 1 == menu.rows, "\(menu.path)")
            #expect(!body.contains("KRowButtonStyle"), "\(menu.path) has a row outside the shared style")
        }
        // No menu draws its own chosen fill any more.
        for path in menus.map(\.path) {
            #expect(!(try Self.source(path)).contains(".fill(KColor.menuSelected)"), "\(path)")
        }
    }
}

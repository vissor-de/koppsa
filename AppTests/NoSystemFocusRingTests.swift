import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// No system focus ring, keyboard-only outline. The macOS focus ring (blue) can show nowhere: every window's and
/// panel's root turns the focus effect off, every focusable view does too, and every AppKit view the app makes has
/// no focus ring. After Tab or Shift-Tab the focused control wears a quiet 1 pt grey outline (`FocusBorder`), gone at
/// the next click and back at the next Tab; text fields never wear it. Source and logic only: no windows.
@MainActor @Suite(.serialized) struct NoSystemFocusRingTests {
    struct File { let path: String; let text: String }

    static func appSources() throws -> [File] {
        let root = AppSource.root.resolvingSymlinksInPath()
        let app = root.appendingPathComponent("App")
        let urls = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return try urls.filter { $0.pathExtension == "swift" }.map { url in
            let path = String(url.resolvingSymlinksInPath().path.dropFirst(root.path.count + 1))
            return File(path: path, text: try String(contentsOf: url, encoding: .utf8))
        }
    }

    private static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: The system ring can show nowhere

    @Test func everyRootTurnsTheFocusEffectOff() throws {
        let app = try Self.source("App/KoppsaApp.swift")
        for root in ["ShellRoot()", "SettingsView()", "AboutView()"] {
            let start = try #require(app.range(of: root), "\(root)")
            #expect(app[start.upperBound...].prefix(260).contains(".focusEffectDisabled()"), "\(root)")
        }
        #expect(try Self.source("App/Wallpapers/WallpaperPopoverPanel.swift")
            .contains("hosting.rootView = AnyView(root.focusEffectDisabled())"), "placed menus and panels")
    }

    @Test func everyFocusableViewTurnsTheEffectOff() throws {
        var missing: [String] = []
        for file in try Self.appSources() {
            let lines = file.text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains(".focusable(") && !line.contains(".focusable(false)")
                && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let window = lines[max(0, i - 4) ..< min(lines.count, i + 6)].joined(separator: "\n")
                if !window.contains(".focusEffectDisabled()") { missing.append("\(file.path):\(i + 1)") }
            }
        }
        #expect(missing.isEmpty, "focusable without the effect off: \(missing)")
    }

    @Test func noAppKitViewHasAFocusRing() throws {
        var found: [String] = []
        var makers = 0
        for file in try Self.appSources() {
            // Any focus ring type set is .none.
            for line in file.text.components(separatedBy: "\n") where line.contains("focusRingType =") {
                if !line.contains("focusRingType = .none") { found.append("\(file.path): \(line)") }
            }
            // Every AppKit view the app makes turns its ring off.
            var rest = file.text[...]
            while let r = rest.range(of: "func makeNSView(") {
                makers += 1
                let body = rest[r.upperBound...].prefix(420)
                if !body.contains("focusRingType = .none") { found.append("\(file.path): makeNSView") }
                rest = rest[r.upperBound...]
            }
            if file.text.contains("keyboardFocusIndicatorColor") { found.append("\(file.path): the system focus colour") }
        }
        #expect(makers >= 11)
        #expect(found.isEmpty, "\(found)")
    }

    // MARK: The keyboard-only outline

    @Test func theOutlineShowsAfterATabAndGoesAtAClick() {
        let nav = KKeyboardNavigation()
        #expect(!nav.active, "nothing at launch")
        nav.observe(.leftMouseDown, keyCode: nil)
        #expect(!nav.active, "a click never shows it")
        nav.observe(.keyDown, keyCode: 0)  // A
        #expect(!nav.active, "other keys do not")
        nav.observe(.keyDown, keyCode: KKeyboardNavigation.tabKeyCode)  // Tab and Shift-Tab
        #expect(nav.active)
        nav.observe(.leftMouseDown, keyCode: nil)
        #expect(!nav.active, "gone at the click")
        nav.observe(.keyDown, keyCode: 48)
        #expect(nav.active, "back at the next Tab")
        nav.observe(.rightMouseDown, keyCode: nil)
        #expect(!nav.active)

        #expect(!FocusBorder<Capsule>.shows(keyboardOnly: true, navigating: false, forced: false))
        #expect(FocusBorder<Capsule>.shows(keyboardOnly: true, navigating: true, forced: false))
        #expect(FocusBorder<Capsule>.shows(keyboardOnly: false, navigating: false, forced: false), "a drop target")
        #expect(!KControlFocus.shows(reported: true, buttonsTakeFocus: true, tabbed: false), "focused by a click")
        #expect(KControlFocus.shows(reported: true, buttonsTakeFocus: true, tabbed: true))
        #expect(KMetrics.Control.focusRingWidth == 1)
    }

    @Test func theAppsOneMonitorFeedsIt() throws {
        let keys = try Self.source("App/DesignSystem/Controls/KControlKeys.swift")
        #expect(keys.contains("KKeyboardNavigation.shared.observe(event.type, keyCode: event.type == .keyDown ? event.keyCode : nil)"))
        let style = try Self.source("App/DesignSystem/Controls/KButtonStyle.swift")
        #expect(style.contains("if Self.shows(keyboardOnly: keyboardOnly, navigating: KKeyboardNavigation.shared.active"))
    }

    @Test func textFieldsNeverWearIt() throws {
        let pill = try Self.source("App/DesignSystem/Controls/KSearchPill.swift")
        let field = try #require(pill.range(of: "KMetrics.SearchPill.fieldHeight"))
        #expect(!pill[field.lowerBound...].contains("FocusBorder"), "the search field")
        let library = try Self.source("App/Library/LibraryView.swift")
        #expect(!library.contains("searchFocused { FocusBorder"), "Library's search")
        #expect(!(try Self.source("App/Seed/SeedDoorView.swift")).contains("fieldFocused { FocusBorder"), "the Seed field")
        let describe = try Self.source("App/Wallpapers/WallpaperDescribeView.swift")
        #expect(!describe.contains("FocusBorder") && describe.contains("field.focusRingType = .none"), "Describe it")
    }

    // MARK: The grey

    @Test func theGreyIsTheMostContrastingExistingGrey() {
        for surface in [KColor.bgPanelToken, KColor.bgCardToken, KColor.wellToken, KColor.bgControlToken,
                        KColor.bgWindowToken] {
            let outline = KFocusOutline.token(on: surface)
            for scheme in [KInteraction.Scheme.dark, .light] {
                let value = KInteraction.value(outline, scheme)
                let ground = KInteraction.value(surface, scheme)
                // An existing grey, not a new value and never the ink.
                #expect(KFocusOutline.candidates.contains { KInteraction.value($0, scheme) == value })
                #expect(value != KInteraction.value(KColor.textPrimaryToken, scheme))
                // The most contrast against the surface of them all.
                let best = KFocusOutline.candidates.map { KFocusOutline.contrast(KInteraction.value($0, scheme), ground) }.max()!
                #expect(KFocusOutline.contrast(value, ground) == best, "\(surface.name), \(scheme)")
                // Neutral: no blue.
                let spread = max(value.r, value.g, value.b) - min(value.r, value.g, value.b)
                #expect(spread <= 8, "\(surface.name), \(scheme)")
            }
        }
        #expect(KFocusOutline.token(on: KColor.bgPanelToken).dark == KColor.textSecondaryToken.dark)
        #expect(KFocusOutline.token(on: KColor.bgPanelToken).light == KColor.textSecondaryToken.light)
    }
}

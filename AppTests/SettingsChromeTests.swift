import AppKit
import SwiftUI
import Testing
@testable import Koppsa

/// One window chrome for Settings (screens 30, 25, 31, 32: four tabs) and About (screen 70: its own window): set when
/// the content enters the window, before it draws, the same for every tab in light and dark, and a tab's change of
/// height never moves the title bar. Never-shown windows only.
@MainActor @Suite(.serialized) struct SettingsChromeTests {
    /// A window as the Settings and About scenes make one before the content sets it up.
    static func window(_ view: some View, appearance: NSAppearance.Name) -> (NSWindow, NSHostingView<AnyView>) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 680, height: 500),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: AnyView(view))
        window.contentView = host
        return (window, host)
    }

    static let modes: [NSAppearance.Name] = [.aqua, .darkAqua]

    @Test func everyTabAndAboutHaveTheDesignedChromeInLightAndDark() throws {
        let services = try PanelFitTests.services()
        for mode in Self.modes {
            for tab in SettingsTab.allCases {
                let (window, host) = Self.window(SettingsView(tab: tab).environment(services), appearance: mode)
                // The first layout, which comes before the first draw; no run loop turn in between.
                host.layoutSubtreeIfNeeded()
                #expect(DialogWindowStyle.configuration(of: window) == DialogWindowStyle.designed, "\(tab) in \(mode)")
                #expect(window.title == tab.title && window.toolbar == nil, "\(tab) in \(mode)")
                window.close()
            }
            let (about, host) = Self.window(AboutView(), appearance: mode)
            host.layoutSubtreeIfNeeded()
            #expect(DialogWindowStyle.configuration(of: about) == DialogWindowStyle.designed, "About in \(mode)")
            #expect(about.title == "About Koppsa")
            about.close()
        }
    }

    /// SwiftUI set the title bar back to opaque after the setup once (a grey band over the title and tabs): whatever
    /// resets the style, the window's next update (each event-loop turn, before it draws) puts it back.
    @Test func aResetTitleBarIsPutBackBeforeTheWindowDraws() throws {
        let services = try PanelFitTests.services()
        for mode in Self.modes {
            for view in [AnyView(SettingsView(tab: .colour).environment(services)), AnyView(AboutView())] {
                let (window, host) = Self.window(view, appearance: mode)
                host.layoutSubtreeIfNeeded()
                func undo() {
                    window.titlebarAppearsTransparent = false
                    window.titleVisibility = .visible
                    window.toolbar = NSToolbar(identifier: "reset")
                }
                undo()
                #expect(DialogWindowStyle.configuration(of: window) != DialogWindowStyle.designed)
                window.update()
                #expect(DialogWindowStyle.configuration(of: window) == DialogWindowStyle.designed, "update, \(mode)")
                // And again, however often it is undone.
                undo()
                window.update()
                #expect(DialogWindowStyle.configuration(of: window) == DialogWindowStyle.designed, "again, \(mode)")
                window.close()
            }
        }
    }

    @Test func applyingTheStyleAgainChangesNothing() {
        let (window, _) = Self.window(Color.clear, appearance: .darkAqua)
        DialogWindowStyle.apply(to: window)
        let once = (window.styleMask, window.titleVisibility, window.titlebarAppearsTransparent)
        DialogWindowStyle.apply(to: window)
        #expect(window.styleMask == once.0 && window.titleVisibility == once.1 && window.titlebarAppearsTransparent == once.2)
        window.close()
    }

    /// A tab of another height resizes the window: its top edge, title bar and lights stay where they were.
    @Test func aTabOfAnotherHeightKeepsTheTopEdgeAndTheLights() throws {
        let services = try PanelFitTests.services()
        for mode in Self.modes {
            let (window, host) = Self.window(SettingsView(tab: .general).environment(services), appearance: mode)
            host.layoutSubtreeIfNeeded()
            let top = window.frame.maxY
            func lights() -> [CGFloat] {
                [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { type in
                    guard let b = window.standardWindowButton(type), let v = window.contentView?.superview else { return nil }
                    return window.frame.height - b.convert(b.bounds, to: v).midY
                }
            }
            let before = lights()
            #expect(before.count == 3)
            // General 570 → Updates 387 → Colour 583, as the tabs measure.
            for height in [387.0, 583, 448, 570] {
                window.setContentSize(NSSize(width: 680, height: height))
                #expect(abs(window.frame.maxY - top) < 0.5, "\(mode) at \(height): top \(window.frame.maxY), was \(top)")
                #expect(zip(lights(), before).allSatisfy { abs($0 - $1) < 0.5 }, "\(mode) at \(height): \(lights())")
                #expect(DialogWindowStyle.configuration(of: window) == DialogWindowStyle.designed)
            }
            // The user moving the window moves the edge kept.
            window.setFrameOrigin(NSPoint(x: 300, y: 100))
            let moved = window.frame.maxY
            window.setContentSize(NSSize(width: 680, height: 450))
            #expect(abs(window.frame.maxY - moved) < 0.5)
            window.close()
        }
    }

    @Test func theTabsDifferInHeightSoTheWindowAnimatesItsHeightOnly() throws {
        let services = try PanelFitTests.services()
        let heights = SettingsTab.allCases.map {
            NSHostingView(rootView: SettingsView(tab: $0).environment(services)).fittingSize.height
        }
        #expect(Set(heights).count == SettingsTab.allCases.count, "\(heights)")
        let view = try Self.source("App/Settings/SettingsView.swift")
        // Audit 2, I56: instant with Reduce Motion.
        #expect(view.contains("withAnimation(KInteraction.motion(reduceMotion: reduceMotion)) { height = h }"))
        #expect(view.contains(".frame(height: height, alignment: .top)"))
    }

    // MARK: Source: set at creation, the same scene style, About its own window

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func theChromeIsSetWhenTheWindowIsMadeNotByATab() throws {
        let chrome = try Self.source("App/Shell/WindowChrome.swift")
        let start = try #require(chrome.range(of: "@MainActor enum DialogWindowStyle"))
        let part = String(chrome[start.lowerBound...])
        // Set as the content enters its window; never later, never on a turn of the run loop.
        #expect(part.contains("override func viewWillMove(toWindow newWindow: NSWindow?)"))
        #expect(part.contains("DialogWindowStyle.apply(to: newWindow)"))
        #expect(!part.contains("DispatchQueue") && !part.contains("onAppear"))
        // Held on every update and layout, and before every draw (didUpdate), never changed by a tab.
        #expect(part.contains("NSWindow.didUpdateNotification"))
        #expect(part.contains("override func layout() {\n            super.layout()\n            hold()"))

        for path in ["App/Settings/SettingsView.swift", "App/Settings/AboutView.swift"] {
            let text = try Self.source(path)
            for word in ["NSWindow", "styleMask", "titlebarAppearsTransparent", "toolbarStyle", ".toolbar",
                         "titleVisibility", "onAppear", "keyWindow"] {
                #expect(!text.contains(word), "\(path) sets up its window itself: \(word)")
            }
            #expect(text.components(separatedBy: "DialogWindowChrome(").count == 2, "\(path)")
        }

        // The Settings scene gives SwiftUI no window style: with one, SwiftUI set its title bar back to opaque.
        let app = try Self.source("App/KoppsaApp.swift")
        let settings = try #require(app.range(of: "Settings {\n            SettingsView()"))
        let about = try #require(app.range(of: "Window(\"About Koppsa\""))
        let settingsScene = String(app[settings.lowerBound..<about.lowerBound])
        #expect(!settingsScene.contains(".windowStyle("))
        #expect(settingsScene.contains(".windowResizability(.contentSize)"))
    }

    /// Screen 70 draws About as its own dialog over the app, not a fifth Settings tab (screens 25, 30 to 32 draw four).
    @Test func aboutIsItsOwnWindowAsScreen70Draws() throws {
        #expect(SettingsTab.allCases.map(\.title) == ["General", "Colour", "Export", "Updates"])
        let app = try Self.source("App/KoppsaApp.swift")
        #expect(app.contains("Window(\"About Koppsa\", id: AboutCommand.windowID) {\n            AboutView()"))
        let settingsView = try Self.source("App/Settings/SettingsView.swift")
        #expect(!settingsView.contains("AboutView"))
    }
}

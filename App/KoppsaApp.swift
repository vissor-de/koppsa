import AppKit
import KoppsaWallpaper
import SwiftUI

/// The entry point. As an XCTest host (XCTestConfigurationFilePath set) the app runs without a Dock icon, menu bar
/// or window: the activation policy is prohibited before anything launches and the only scene is an empty
/// Settings scene, which opens no window. Tests that need a view host their own.
@main
enum KoppsaMain {
    @MainActor static func main() {
        if AppServices.isTesting {
            NSApplication.shared.setActivationPolicy(.prohibited)
            TestHostApp.main()
        } else {
            KoppsaApp.main()
        }
    }
}

/// The app as the test runner sees it: nothing on screen.
struct TestHostApp: App {
    @NSApplicationDelegateAdaptor(TestHostDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

final class TestHostDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.prohibited)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.prohibited)
    }
}

struct KoppsaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var services = AppServices.live()

    var body: some Scene {
        WindowGroup("Koppsa", id: WindowOpener.windowGroupID) {
            ShellRoot()
                .environment(services)
                // No system focus ring, keyboard-only outline: never the blue ring, in any view of the window.
                .focusEffectDisabled()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: KMetrics.Window.defaultWidth, height: KMetrics.Window.defaultHeight)
        .windowResizability(.contentMinSize)
        .commands {
            KoppsaCommands(curator: services.curator, updates: services.updates)
        }

        // ⌘, and the sidebar's Settings (screens 25, 30 to 32).
        Settings {
            SettingsView()
                .environment(services)
                .focusEffectDisabled()
        }
        // No SwiftUI window style: DialogWindowChrome owns the title bar (a SwiftUI style resets it to opaque).
        .windowResizability(.contentSize)

        // Koppsa > About Koppsa (screen 70).
        Window("About Koppsa", id: AboutCommand.windowID) {
            AboutView()
                .focusEffectDisabled()
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
    }
}

/// Koppsa > About Koppsa opens the About window in place of the standard panel (KoppsaCommands).
enum AboutCommand {
    static let windowID = "about"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The menu bar is screen 71's: View's Enter full screen is Koppsa's own item. Windows tab natively (H17,
    /// screen 72), so macOS adds its own tab items (Show tab bar, Show all tabs) to View and Window.
    @MainActor func applicationWillFinishLaunching(_ notification: Notification) {
        // K0, kept for support (docs/notes/wallpaper-k0.md): `-KoppsaDesktopProbe` checks that the desktop picture
        // can be set, writes Wallpapers/probe-result.json and quits, before any window is made.
        if CommandLine.arguments.contains(WallpaperProbe.argument) {
            if let folder = try? WallpaperProbe.wallpapersFolder() { _ = try? WallpaperProbe.run(folder: folder) }
            exit(0)
        }
        UserDefaults.standard.register(defaults: ["NSFullScreenMenuItemEverywhere": false])
        NSWindow.allowsAutomaticWindowTabbing = true
    }

    /// The tab bar's + button: a new tab at Start in that window's group (as ⌘T).
    @MainActor @objc func newWindowForTab(_ sender: Any?) {
        WindowOpener.shared.request(.tab, from: NSApp.keyWindow)
    }

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        // A64, A68: screen 71's order and no repeated system items.
        MenuBarTidy.install()
        DesignGallery.openIfRequested()
        // The GPU is made ready in the background, so the first wallpaper opens without its setup.
        WallpaperWarmUp.shared.start()
        // Audit 1, S6: pending saves are written before the Mac sleeps.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil,
                                                          queue: .main) { _ in
            Task { @MainActor in await OpenSessions.shared.flushBeforeSleep() }
        }
    }

    /// A display that does or does not show P3 changes how swatches draw.
    @MainActor func applicationDidChangeScreenParameters(_ notification: Notification) {
        AppSettings.live?.applySwatchSpace()
    }

    /// Quit waits until every window's pending changes are written (doc 08 5.2).
    @MainActor func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        OpenSessions.shared.terminate { ok in sender.reply(toApplicationShouldTerminate: ok) }
    }
}

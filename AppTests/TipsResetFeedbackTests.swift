import Foundation
import Testing
@testable import Koppsa

/// Settings: tips reset feedback. The app's one-time tips (today only Topic's built-in engine notice, screen 55)
/// come back on Show all tips again; the row then says "Tips will show again." for 3 s in place of the button, and the
/// button is off while no tip has been dismissed. Logic and source only: no windows.
@MainActor @Suite struct TipsResetFeedbackTests {
    private static func defaults() throws -> UserDefaults {
        let name = "koppsa-tips-\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: name))
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func theButtonIsOffUntilATipIsDismissed() async throws {
        let d = try Self.defaults()
        let settings = AppSettings(defaults: d)
        #expect(!settings.tipsDismissed, "nothing to show again")
        BuiltInEngineNotice.dismiss(defaults: d)
        #expect(settings.tipsDismissed, "on as soon as the tip is dismissed, Settings open or not")
        #expect(AppSettings(defaults: d).tipsDismissed, "and at the next launch")
        settings.showAllTipsAgain()
        #expect(!settings.tipsDismissed && !d.bool(forKey: BuiltInEngineNotice.dismissedKey))
        // Another window's defaults leave it alone.
        BuiltInEngineNotice.dismiss(defaults: try Self.defaults())
        #expect(!settings.tipsDismissed)
    }

    @Test func everyTipIsReset() {
        #expect(AppSettings.tipKeys == [BuiltInEngineNotice.dismissedKey])
    }

    @Test func theRowSaysItForThreeSeconds() throws {
        #expect(SettingsCopy.tipsShownAgain == "Tips will show again.")
        #expect(SettingsCopy.showAllTips == "Show all tips again")
        #expect(KMetrics.Settings.tipsShownSeconds == 3)
        let view = try String(contentsOf: AppSource.root.appendingPathComponent("App/Settings/SettingsView.swift"),
                              encoding: .utf8)
        #expect(view.contains(".disabled(!settings.tipsDismissed)"))
        #expect(view.contains("try? await Task.sleep(for: .seconds(M.tipsShownSeconds))"))
        #expect(view.contains("Text(C.tipsShownAgain).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)"))
        #expect(!view.contains("Button(tipsShown ?"), "the text stands in for the button, not its title")
    }
}

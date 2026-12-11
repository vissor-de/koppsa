import Foundation
import Testing
@testable import Koppsa

/// Remove Language setting: the app is English only. Settings has no language control, and the app's language is
/// English whatever languages are stored for it. Source and bundle only: no windows.
@MainActor @Suite struct NoLanguageSettingTests {
    private static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func settingsHasNoLanguageControl() throws {
        for path in ["App/Settings/SettingsView.swift", "App/Settings/SettingsCopy.swift", "App/Settings/AppSettings.swift"] {
            let text = try Self.source(path)
            #expect(!text.localizedCaseInsensitiveContains("language"), "\(path)")
        }
        #expect(!SettingsCopy.all.contains { $0.localizedCaseInsensitiveContains("language") || $0 == "English" })
    }

    @Test func theAppIsEnglishWhateverWasStored() throws {
        // The bundle offers English only, so any stored preference (the Mac's or this app's own) resolves to it.
        #expect(Bundle(for: AppSettings.self).object(forInfoDictionaryKey: "CFBundleLocalizations") as? [String] == ["en"])
        for stored in [["de"], ["fr-FR", "de"], ["sq", "en"], ["ja"]] {
            #expect(Bundle.preferredLocalizations(from: ["en"], forPreferences: stored) == ["en"], "\(stored)")
        }
        #expect(AppLocale.text.language.languageCode == .english)
        // No defaults key for a language is read anywhere in the app.
        let enumerator = FileManager.default.enumerator(at: AppSource.root.appendingPathComponent("App"),
                                                        includingPropertiesForKeys: nil)
        for case let url as URL in enumerator?.allObjects ?? [] where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains("AppleLanguages"), "\(url.lastPathComponent)")
        }
    }
}

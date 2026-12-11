import AppKit
import Testing
@testable import Koppsa

/// Audit 4 (docs/audit/04-modes-access-copy.md), Visar's decisions on A42 and A22: one test per entry.
@MainActor @Suite(.serialized) struct AuditModes4cTests {
    /// The colour a token resolves to under `appearance`, in sRGB, as 0 to 255 and alpha.
    static func resolved(_ token: ColorToken, _ name: NSAppearance.Name) -> RGBA? {
        guard let appearance = NSAppearance(named: name) else { return nil }
        var out: RGBA?
        appearance.performAsCurrentDrawingAppearance {
            guard let c = token.nsColor.usingColorSpace(.sRGB) else { return }
            out = RGBA(r: UInt8((c.redComponent * 255).rounded()), g: UInt8((c.greenComponent * 255).rounded()),
                       b: UInt8((c.blueComponent * 255).rounded()), a: Double(c.alphaComponent))
        }
        return out
    }

    @Test func a22IncreaseContrastTakesExistingValues() throws {
        defer { ColorToken.increasedContrastOverride = nil }
        let pairs: [(ColorToken, ColorToken)] = [
            (KColor.textHintToken, KColor.textSecondaryToken), (KColor.textFaintToken, KColor.textSecondaryToken),
            (KColor.lineToken, KColor.seedSwatchRingToken), (KColor.wellStrokeToken, KColor.seedSwatchRingToken),
            (KColor.swatchStrokeToken, KColor.seedSwatchRingToken),
        ]
        for (token, source) in pairs {
            #expect(token.increasedDark == source.dark && token.increasedLight == source.light, "\(token.name)")
            // With Increase Contrast on, the provider gives the source's values; off, the token's own.
            ColorToken.increasedContrastOverride = true
            #expect(Self.resolved(token, .darkAqua) == source.dark, "\(token.name) dark")
            #expect(Self.resolved(token, .aqua) == source.light, "\(token.name) light")
            ColorToken.increasedContrastOverride = false
            #expect(Self.resolved(token, .darkAqua) == token.dark, "\(token.name) keeps its value otherwise")
            ColorToken.increasedContrastOverride = nil
        }
        // A control border takes text.hint's own values.
        #expect(KColor.systemizeRadioOffToken.increasedDark == RGBA(0x76787e))
        #expect(KColor.systemizeRadioOffToken.increasedLight == RGBA(0x86888e))
        // Nothing new: every value used is one the token set already has.
        let existing = Set(KColor.all.flatMap { [$0.dark, $0.light] })
        for token in KColor.all {
            for v in [token.increasedDark, token.increasedLight].compactMap({ $0 }) {
                #expect(existing.contains(v), "\(token.name): \(v.css) is not an existing value")
            }
        }
    }

    /// Source: the house style is written down, and the app's copy keeps British spelling.
    @Test func a42SpellingIsBritishOxford() throws {
        let doc = try AuditInteraction2Tests.source("docs/06-screens-flows.md")
        #expect(doc.contains("Spelling is British with -ize (Oxford)"))
        let settings = try AuditInteraction2Tests.source("App/Settings/SettingsCopy.swift")
        #expect(settings.contains("Colour") && !settings.contains("\"Color"))
        #expect(AppLocale.text.identifier == "en_GB")
    }
}

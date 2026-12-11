import AppKit
import Foundation
import KoppsaColor
import Testing
@testable import Koppsa

/// H17 step 0: light mode by role. The selection ring, the "on" radio and the filter menu's text read at least 3:1
/// on their ground in light; the image drop state is drawn dark in both modes.
@MainActor @Suite struct LightRoleTests {
    /// WCAG relative luminance of an opaque sRGB colour.
    static func luminance(_ c: RGBA) -> Double {
        func lin(_ v: UInt8) -> Double {
            let x = Double(v) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// A colour with alpha laid over an opaque ground.
    static func over(_ c: RGBA, _ ground: RGBA) -> RGBA {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) * c.a + Double(b) * (1 - c.a)).rounded()) }
        return RGBA(r: mix(c.r, ground.r), g: mix(c.g, ground.g), b: mix(c.b, ground.b), a: 1)
    }

    static func ratio(_ a: RGBA, _ b: RGBA) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// The grounds a selection ring or radio sits on: the window, panels and cards.
    static let grounds = [KColor.bgWindowToken, KColor.bgPanelToken, KColor.bgCardToken]

    @Test func selectionRingAndOnRadioReadOnTheirGroundInLight() {
        for g in Self.grounds {
            #expect(Self.ratio(KColor.proposalSelectedToken.light, g.light) >= 3, "ring on \(g.name)")
            #expect(Self.ratio(KColor.systemizeRadioOnToken.light, g.light) >= 3, "radio on \(g.name)")
            // And still in dark, as before.
            #expect(Self.ratio(KColor.proposalSelectedToken.dark, g.dark) >= 3, "ring on \(g.name), dark")
        }
        #expect(KColor.proposalSelectedToken.source == .matched("text.primary"))
        #expect(KColor.systemizeRadioOnToken.source == .matched("text.primary"))
    }

    @Test func filterMenuTextReadsOnTheMenuInLight() {
        #expect(KColor.menuFillToken.light == KColor.bgPanelToken.light.with(alpha: 0.97))
        #expect(KColor.menuFillToken.dark == KColor.bgPanelToken.dark.with(alpha: 0.97))
        for backdrop in Self.grounds {
            let fill = Self.over(KColor.menuFillToken.light, backdrop.light)
            #expect(Self.ratio(KColor.textPrimaryToken.light, fill) >= 3, "menu text over \(backdrop.name)")
            #expect(Self.ratio(KColor.textPrimaryToken.dark, Self.over(KColor.menuFillToken.dark, backdrop.dark)) >= 3)
        }
    }

    @Test func theDropStateIsDrawnDarkInBothModes() {
        let drop = [KColor.dropDimToken, KColor.dropTitleToken, KColor.dropDetailToken, KColor.dropPillToken,
                    KColor.dropPillLabelToken, KColor.dropDashToken, KColor.dropPhotoBorderToken]
        let darkValues: [RGBA] = [RGBA(r: 11, g: 11, b: 12, a: 0.82), RGBA(0xf4f4f5), RGBA(0xa1a3a8), RGBA(0xf4f4f5),
                                  RGBA(0x0b0b0c), RGBA(0x6e7076), RGBA(0xf4f4f5)]
        for (token, value) in zip(drop, darkValues) {
            #expect(token.dark == value && token.light == value, "\(token.name)")
            #expect(token.source == .fixedDark, "\(token.name)")
            #expect(ColourModeTests.sameColour(ColourModeTests.resolved(token, dark: false),
                                               ColourModeTests.resolved(token, dark: true)), "\(token.name)")
        }
    }

    @Test func theFinalDesignListIsTheTodoList() throws {
        let source = try String(contentsOf: ColourModeTests.appRoot.appendingPathComponent("DesignSystem/Colors.swift"),
                                encoding: .utf8)
        let todo = source.components(separatedBy: "\n").filter { $0.contains("unmatched(\"") && $0.contains("TODO(design light)") }
        #expect(todo.count == KColor.all.filter { $0.source == .unmatched }.count)
    }
}

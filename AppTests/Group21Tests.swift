import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Group 21 of the interaction audit: light mode contrast (B22, B82, C13, C16, C56, D37, E27, E28, E92, F77, F82,
/// F83). Logic and source tests only: nothing is put on screen. No colour value is new: the rows that need one wait
/// for design (docs/notes/light-mode-colours.md), and these tests record that they still fail where they do.
@MainActor @Suite struct Group21Tests {
    static func ratio(_ a: RGBA, _ b: RGBA) -> Double { LightRoleTests.ratio(a, b) }
    static func over(_ c: RGBA, _ ground: RGBA) -> RGBA { LightRoleTests.over(c, ground) }

    // MARK: C56 the seed swatch's ring in light mode

    @Test func c56TheSeedSwatchRingTakesTheCardStrokeInLight() throws {
        let ring = KColor.seedFieldRingToken
        // Dark as screen 11 draws it; light from an existing token (card.stroke.top), so no new value.
        #expect(ring.dark == RGBA(r: 255, g: 255, b: 255, a: 0.15))
        #expect(ring.light == KColor.cardStrokeTopToken.light)
        #expect(ring.source == .lightOf("card.stroke.top"))
        // Its light value is the named colour's, a drawn one.
        #expect(KColor.token(named: "card.stroke.top")?.source == .drawn)
        // On a near-white swatch in light mode the ring now shows; the white one did not change it at all.
        let swatch = RGBA(0xf4f4f5)
        #expect(Self.over(ring.light, swatch) != swatch)
        #expect(Self.over(ring.dark, RGBA(0xffffff)) == RGBA(0xffffff))
        let seed = try String(contentsOf: AppSource.root.appendingPathComponent("App/Seed/SeedDoorView.swift"),
                              encoding: .utf8)
        #expect(seed.contains("swatch.strokeBorder(KColor.seedFieldRing, lineWidth: KMetrics.Stroke.hairline)"))
    }

    // MARK: C13 the drop zone's fill is the well, as drawn

    @Test func c13TheDropZoneIsTheWellInBothModes() {
        #expect(KColor.imageZoneToken.dark == KColor.wellToken.dark)
        #expect(KColor.imageZoneToken.light == KColor.wellToken.light)
        // Near-black only in dark mode (the decided #0b0b0c family, A36); light mode has the well's light value.
        #expect(KColor.wellToken.dark == RGBA(0x131416))
        #expect(LightRoleTests.luminance(KColor.wellToken.light) > 0.8)
    }

    // MARK: E28 the selected card's ring is a selection mark, not a handle outline

    @Test func e28TheSelectionRingReadsOnLightGrounds() {
        // The ring that marks the selected card follows text.primary so it reaches 3:1 on every light ground
        // (Group 6); handles and dots keep the light ring (no dark outlines there).
        #expect(KColor.proposalSelectedToken.source == .matched("text.primary"))
        for ground in [KColor.bgWindowToken, KColor.bgPanelToken, KColor.bgCardToken] {
            #expect(Self.ratio(KColor.proposalSelectedToken.light, ground.light) >= 3)
        }
        #expect(KColor.handleRingValue == KColor.textPrimaryToken.dark)
        #expect(KColor.handleBorderToken == KColor.markerRingToken)
    }

    // MARK: Rows waiting for design values: they still fail, and no value was changed

    @Test func theRowsWaitingForDesignValuesStillFailWithTheirCurrentValues() {
        let panel = KColor.bgPanelToken.light, card = KColor.bgCardToken.light
        // B22, F77, E27, D37: text.hint at 12 px.
        #expect(KColor.textHintToken.light == RGBA(0x86888e))
        #expect(Self.ratio(KColor.textHintToken.light, panel) < 4.5 && Self.ratio(KColor.textHintToken.light, card) < 4.5)
        // B82: text.faint.
        #expect(KColor.textFaintToken.light == RGBA(0xa1a3a8))
        #expect(Self.ratio(KColor.textFaintToken.light, panel) < 4.5)
        // C16, E27: status.warn has no light value.
        #expect(KColor.statusWarnToken.source == .unmatched)
        #expect(Self.ratio(KColor.statusWarnToken.light, card) < 3)
        // F82: glow.to rings.
        #expect(KColor.glowToToken.light == KColor.glowToToken.dark)
        #expect(Self.ratio(KColor.glowToToken.light, panel) < 3)
        // E92, F83: the fail disc keeps its dark brown in light.
        #expect(KColor.systemizeFailDiscToken.source == .unmatched)
        // D37: the "to" between a range's ends.
        #expect(Self.ratio(KColor.trackRangeJoinToken.light, card) < 4.5)
    }
}

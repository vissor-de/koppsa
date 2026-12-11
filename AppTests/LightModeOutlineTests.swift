import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Group 6 of docs/notes/interaction-audit.md: no dark outlines on handles, dots and knobs in light mode (commit
/// 8cfc8a8's rule in both modes). Logic and source only; nothing is put on screen.
@MainActor @Suite struct LightModeOutlineTests {
    /// The ring is light in both modes: text.primary as dark mode draws it, never its near-black light value.
    @Test func theHandleRingIsTheLightForegroundInBothModes() {
        #expect(KColor.handleRingValue == KColor.textPrimaryToken.dark)
        #expect(KColor.handleRingValue != KColor.textPrimaryToken.light)
        // Handle borders: the subtle light border (marker.ring), never dark in either mode (F59, F60, Group 20).
        #expect(KColor.handleBorderToken == KColor.markerRingToken)
        #expect(KColor.handleBorderToken.light != KColor.textPrimaryToken.light)
    }

    @Test func mapDotsKeepTheRingSizes() {
        let plain = ColourMapDot.rings(selected: false), selected = ColourMapDot.rings(selected: true)
        #expect(plain.width == 1.5 && plain.opacity == 0.7 && plain.gap == nil)
        #expect(selected.width == 2 && selected.opacity == 1 && selected.gap == 2)
    }

    /// Every handle, dot and knob draws its ring or border from the handle tokens, not from text.primary or
    /// bg.window (which are dark in one of the modes).
    @Test func noHandleOrDotStrokesWithADarkToken() throws {
        let root = AppSource.root
        let files = ["App/DesignSystem/Wheels/KHarmonyWheel.swift", "App/DesignSystem/Controls/KToneTrack.swift",
                     "App/DesignSystem/Controls/KDial.swift", "App/Iterate/ColourMap.swift",
                     "App/Library/LibraryView.swift", "App/Systemize/SystemizeInspectorView.swift",
                     "App/Topic/TopicView.swift"]
        for f in files {
            let text = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains("stroke") {
                #expect(!line.contains("KColor.textPrimary") && !line.contains("KColor.bgWindow"), "\(f): \(line)")
            }
        }
        let map = try String(contentsOf: root.appendingPathComponent("App/Iterate/ColourMap.swift"), encoding: .utf8)
        #expect(map.contains("let foreground = KColor.handleRing"))
    }
}

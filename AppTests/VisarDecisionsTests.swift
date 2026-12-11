import CoreGraphics
import Foundation
import Testing
@testable import Koppsa

/// Visar's decisions that the design audit (passes 3 and 4) undid once, restored, and guarded here so a later match
/// to the canvas can't undo them again. A later decision by Visar beats the canvas.
@MainActor @Suite struct VisarDecisionsTests {
    private func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent("App/" + path), encoding: .utf8)
    }

    /// Commit 8cfc8a8 ("big dials"): the Mood dials grow with the card, no maximum. Audit 4's A18 (f3cf470) capped
    /// them at twice the drawn 88.
    @Test func moodDialsGrowWithTheCardWithNoCap() throws {
        let gaps = 3 * KMetrics.Iterate.dialMinGap
        let wide = MoodDialLayout.size(width: 4 * 260 + gaps, height: MoodDialLayout.height(of: 260))
        #expect(wide == 260, "a card with room for 260 gets 260, past twice 88")
        #expect(MoodDialLayout.size(width: 5000, height: 5000) > 2 * MoodDialLayout.minimum)
        #expect(MoodDialLayout.size(width: 100, height: 50) == MoodDialLayout.minimum, "never below the drawn 88")

        let iterate = try source("Iterate/IterateView.swift")
        let layout = try #require(iterate.range(of: "enum MoodDialLayout {"))
        let body = iterate[layout.lowerBound...].prefix(2000)
        #expect(!body.contains("var maximum") && !body.contains("let maximum") && !body.contains("min(maximum"),
                "no cap on the Mood dials")
    }
}

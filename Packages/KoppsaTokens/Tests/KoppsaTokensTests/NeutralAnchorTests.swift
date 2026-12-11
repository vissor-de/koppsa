import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// H11b-1: a near-neutral background role tone anchors the neutral ramp at step 50 (doc 05 3.1), so the page colour
/// (bg light, N 50) is exactly the tone.
@Suite struct NeutralAnchorTests {
    typealias F = TokenFixtures

    static func neutral(_ s: TokenSystem) -> Ramp { s.ramps.first { $0.kind == .neutral }! }

    @Test func nearNeutralBackgroundIsStep50() throws {
        let snow = OKLCH(hex: "#efeeff")!, rust = OKLCH(hex: "#B4532A")!
        #expect(snow.C <= TokenSystem.nearNeutralMax && snow.L >= 0.85)
        let p = F.palette([snow, rust])
        let roles = Roles.automatic(for: p)
        #expect(roles.background == .tone(F.id(1)))
        let s = TokenSystem.build(palette: p, roles: roles, naming: F.naming)
        let n = Self.neutral(s)
        #expect(n.anchors.keys.sorted() == [0])
        #expect(n.steps[0] == snow)
        #expect(try s.resolveEffective(tokenID: "bg", mode: .light) == snow)
        // The other steps still fall from it.
        for i in 1..<n.steps.count { #expect(n.steps[i].L < n.steps[i - 1].L) }
    }

    @Test func fujiBackgroundIsSnow() throws {
        let p = Fixtures.fujiDawn
        let s = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        let snow = p.displayed.tones.first { $0.name == "Snow" }!.color
        #expect(try s.resolveEffective(tokenID: "bg", mode: .light) == snow)
        #expect(Self.neutral(s).anchors[0]?.name == "Snow")
    }

    @Test func chromaticBackgroundChangesNothing() throws {
        let cream = OKLCH(hex: "#ffe08a")!, fuji = OKLCH(hex: "#1f40b6")!
        #expect(cream.C > TokenSystem.nearNeutralMax)
        let s = F.build([cream, fuji])
        let n = Self.neutral(s)
        #expect(n.anchors.isEmpty)
        if case .neutral = n.base {} else { Issue.record("expected the doc 02 11.6 neutral ramp") }
    }

    @Test func darkNearNeutralBackgroundKeepsItsClosestStep() throws {
        let ink = OKLCH(hex: "#151518")!, sunrise = OKLCH(hex: "#fdaa24")!
        let p = F.palette([ink, sunrise])
        let roles = Roles.automatic(for: p)
        #expect(roles.background == .tone(F.id(1)))
        let s = TokenSystem.build(palette: p, roles: roles, naming: F.naming)
        #expect(Self.neutral(s).anchors.keys.sorted() == [TokenSystem.anchorStep(ink)])
    }
}

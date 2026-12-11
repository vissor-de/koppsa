import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// H12c: default refs keep the doc 05 section 4 order across step counts; targets and measured-against lists are
/// editable (doc 05 4.1).
@Suite struct DefaultOrderTests {
    static var golden: TokenSystem { EnforcementTests.golden }

    static func token(_ s: TokenSystem, _ id: String) -> SemanticToken { s.semantic.first { $0.id == id }! }

    // MARK: a) Default order across step counts

    @Test func rankMappingKeepsTheTableOrder() {
        // 11 steps: unchanged.
        for i in 0...10 {
            #expect(TokenSystem.rankStep(i, mode: .light, count: 11) == i)
            #expect(TokenSystem.rankStep(i, mode: .dark, count: 11) == i)
        }
        // 9 steps: light from the lightest, dark mirrored from the darkest.
        #expect((0...2).map { TokenSystem.rankStep($0, mode: .light, count: 9) } == [0, 1, 2])
        #expect([10, 9, 8].map { TokenSystem.rankStep($0, mode: .dark, count: 9) } == [8, 7, 6])
        #expect(TokenSystem.rankStep(10, mode: .light, count: 9) == 8)
        #expect(TokenSystem.rankStep(0, mode: .dark, count: 9) == 0)
        // 13 steps: the head stays contiguous.
        #expect((0...2).map { TokenSystem.rankStep($0, mode: .light, count: 13) } == [0, 1, 2])
        #expect([10, 9, 8].map { TokenSystem.rankStep($0, mode: .dark, count: 13) } == [12, 11, 10])
        for count in [9, 11, 13] {
            for mode in Mode.allCases {
                let mapped = (0...10).map { TokenSystem.rankStep($0, mode: mode, count: count) }
                #expect(mapped == mapped.sorted() && mapped.allSatisfy { (0..<count).contains($0) })
            }
        }
    }

    @Test func nineStepNeutralKeepsBgAndSurfaceApart() throws {
        let s = try Self.golden.setRampSteps(rampID: "neutral", .nine)
        let bg = Self.token(s, "bg"), surface = Self.token(s, "surface"), strong = Self.token(s, "surface.strong")
        #expect(bg.light.step != surface.light.step && bg.dark.step != surface.dark.step)
        #expect(bg.light.step == 0 && surface.light.step == 1 && strong.light.step == 2)
        #expect(bg.dark.step == 8 && surface.dark.step == 7 && strong.dark.step == 6)
        #expect(Self.token(s, "text.primary").light.step == 8 && Self.token(s, "text.primary").dark.step == 0)
        // Defaults follow the table silently; nothing is user-set.
        #expect(s.notices.filter { $0.kind == .stepsChanged }.isEmpty)
        #expect(s.semantic.allSatisfy { !$0.userSetLight && !$0.userSetDark })
        // Back to 11: exactly the defaults again.
        let back = try s.setRampSteps(rampID: "neutral", .eleven)
        #expect(back.semantic == Self.golden.semantic)
    }

    @Test func defaultRefsOnElevenStepsAreUnchanged() throws {
        let defaults = TokenSystem.defaultTokens(accent: "ramp-1")
        #expect(Self.golden.semantic == defaults)
        let named = try Self.golden.setRampStepNames(rampID: "neutral", .ordinal)
        #expect(named.semantic == defaults)
    }

    @Test func userSetRefsMoveByNearestLightness() throws {
        // text.muted light set by the designer to N 300 (index 3).
        let s0 = try Self.golden.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 3))
        let s = try s0.setRampSteps(rampID: "neutral", .nine)
        let old = s0.ramps.first { $0.id == "neutral" }!.color(at: 3).L
        let ramp = s.ramps.first { $0.id == "neutral" }!
        let moved = Self.token(s, "text.muted").light
        #expect(moved.step == TokenSystem.nearestStep(L: old, in: ramp.stepIndices.map { ramp.color(at: $0) }))
        #expect(Self.token(s, "text.muted").userSetLight)
        // Its dark mode is not user-set: it follows the table (N 400, index 4 of 11, by rank).
        #expect(Self.token(s, "text.muted").dark.step == TokenSystem.rankStep(4, mode: .dark, count: 9))
        // A user-set mode whose step name changes gets the H12b notice.
        let s1 = try Self.golden.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 0))
        let n = try s1.setRampSteps(rampID: "neutral", .nine)
        #expect(n.notices.map(\.message).contains("text.muted moved from 50 to 100 because neutral now has 9 steps"))
    }

    @Test func rebuildUsesTheSameOrder() throws {
        let p = RampSettingsTests.palette([(nil, TokenFixtures.white), (nil, TokenFixtures.rust)])
        let s = try RampSettingsTests.build(p).setRampSteps(rampID: "neutral", .nine)
        let rebuilt = TokenSystem.rebuild(from: s, palette: p, roles: Roles.automatic(for: p), naming: TokenFixtures.naming)
        #expect(rebuilt.semantic.map(\.light) == s.semantic.map(\.light))
        #expect(rebuilt.semantic.map(\.dark) == s.semantic.map(\.dark))
    }

    // MARK: b) Targets and measured against

    @Test func setTargetReEnforcesAndReplays() throws {
        let s = Self.golden
        let t = try s.setTarget(tokenID: "text.muted", 3.0)
        #expect(Self.token(t, "text.muted").target == 3.0)
        // N 600 reaches 3.81 on surface: enough for 3.0, so enforcement no longer moves it.
        #expect(t.enforced["text.muted"]![.light]!.moved == false)
        #expect(s.enforced["text.muted"]![.light]!.moved == true)
        #expect(try s.applying(.setTarget(tokenID: "text.muted", 3.0)) == t)
        let none = try s.setTarget(tokenID: "text.muted", nil)
        #expect(Self.token(none, "text.muted").target == nil && none.enforced["text.muted"]![.light]!.ratio == nil)
        #expect(try t.setTarget(tokenID: "text.muted", 4.5) == s)
        #expect(throws: TokenError.unknownToken("nope")) { try s.setTarget(tokenID: "nope", 3.0) }
        let e = TokenEdit.setTarget(tokenID: "text.muted", nil)
        #expect(try JSONDecoder().decode(TokenEdit.self, from: JSONEncoder().encode(e)) == e)
    }

    @Test func setMeasuredAgainstReEnforcesAndReplays() throws {
        let s = Self.golden
        let m = try s.setMeasuredAgainst(tokenID: "text.muted", ["bg"])
        #expect(Self.token(m, "text.muted").measuredAgainst == ["bg"])
        #expect(m.enforced["text.muted"]![.light]!.against == "bg")
        #expect(try s.applying(.setMeasuredAgainst(tokenID: "text.muted", ["bg"])) == m)
        #expect(try m.setMeasuredAgainst(tokenID: "text.muted", ["bg", "surface"]) == s)
        #expect(throws: TokenError.unknownMeasuredAgainst("nope")) { try s.setMeasuredAgainst(tokenID: "text.muted", ["nope"]) }
        #expect(throws: TokenError.unknownToken("nope")) { try s.setMeasuredAgainst(tokenID: "nope", ["bg"]) }
    }

    @Test func goldenStepsSystemKeepsBgAndSurfaceApart() throws {
        let s = try RampSettingsTests.stepped
        #expect(Self.token(s, "bg").light != Self.token(s, "surface").light)
        #expect(Self.token(s, "bg").dark != Self.token(s, "surface").dark)
    }
}

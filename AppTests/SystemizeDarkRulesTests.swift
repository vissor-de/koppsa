import Foundation
import KoppsaTokens
import Testing
@testable import Koppsa

/// H12e: screen 38's four rule switches (doc 02 13, doc 05 4.3): active, one history change each, live in the dark
/// table and preview, with detail lines that follow the real state.
@MainActor @Suite(.serialized) struct SystemizeDarkRulesTests {
    typealias S = SystemizeTests

    @Test func theFourSwitchesShowTheSystemsRules() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let model = try #require(session.systemizeDarkView)
        #expect(model.rules.map(\.title) == ["Keep accent hue", "Lower chroma on big areas", "Pure black ground",
                                             "Match light contrast"])
        #expect(model.rules.map(\.id) == DarkRule.allCases.map(\.rawValue))
        #expect(model.rules.map(\.on) == [true, true, false, true])
        let allActive = model.rules.allSatisfy { $0.active }
        #expect(allActive)
    }

    @Test func theDetailLinesFollowTheRealState() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let system = try S.tokens(session)
        let accent = try #require(system.semantic.first { $0.id == "accent" })
        let ramp = try #require(system.ramps.first { $0.id == accent.dark.rampID })
        let bg = try #require(system.semantic.first { $0.id == "bg" })
        let neutral = try #require(system.ramps.first { $0.id == bg.dark.rampID })
        var model = try #require(session.systemizeDarkView)
        #expect(model.rules.map(\.detail) == ["\(ramp.name) stays \(ramp.name)", "Large fills drop 15%",
                                              "Off keeps \(neutral.name).\(neutral.stepNumbers[bg.dark.step])",
                                              "Pairs aim for the same ratio"])
        for rule in DarkRule.allCases { #expect(session.setDarkRule(rule.rawValue, !system.darkRules[rule])) }
        model = try #require(session.systemizeDarkView)
        #expect(model.rules.map(\.on) == [false, false, true, false])
        #expect(model.rules.map(\.detail) == ["\(ramp.name) can borrow other hues", "Large fills keep their chroma",
                                              "bg is black", "Pairs only meet their target"])
    }

    @Test func eachToggleIsOneRecordUndoneExactly() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        for rule in DarkRule.allCases {
            let on = !(try S.tokens(session)).darkRules[rule]
            try await S.expectOneRecord(f, session, .setDarkRule(rule, on)) { session.setDarkRule(rule.rawValue, on) }
        }
        // The state it already has changes nothing and records nothing.
        let count = try await S.tokenEdits(f).count
        #expect(!session.setDarkRule(DarkRule.pureBlackGround.rawValue, false))
        #expect(!session.setDarkRule("nope", true))
        await session.flush()
        #expect(try await S.tokenEdits(f).count == count)
    }

    @Test func aToggleChangesTheDarkTableAndPreviewLive() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        var model = try #require(session.systemizeDarkView)
        let bgRow = try #require(model.rows.first { $0.id == "bg" })
        #expect(bgRow.label.hasPrefix("neutral-fill."))
        #expect(model.surfaces.count == 3)
        #expect(session.setDarkRule(DarkRule.pureBlackGround.rawValue, true))
        model = try #require(session.systemizeDarkView)
        let black = try #require(model.rows.first { $0.id == "bg" })
        #expect(black.label == "black" && black.colour.L == 0)
        #expect(model.surfaces.first?.step == "black" && model.surfaces.first?.colour.L == 0)
        // The page preview reads the same effective dark colours.
        let system = try S.tokens(session)
        #expect(try system.resolveEffective(tokenID: "bg", mode: .dark).L == 0)
        #expect(session.setDarkRule(DarkRule.calmLargeFills.rawValue, false))
        model = try #require(session.systemizeDarkView)
        #expect(model.rows.first { $0.id == "surface" }?.label.hasPrefix("neutral.") == true)
    }
}

import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H12c: Systemize part 3: editable targets, contrast failures (screen 20), F, the failure count, the dark view
/// (screen 38) and New token (screen 67), over a temporary store with Fuji dawn.
@MainActor @Suite(.serialized) struct SystemizeFailureTests {
    typealias S = SystemizeTests

    static func fuji(_ session: PaletteSession) throws -> Ramp {
        try #require(try S.tokens(session).ramps.first { $0.name == "fuji" })
    }

    /// Every failing token mode, light first then dark, in table order.
    static func failing(_ system: TokenSystem) -> [SystemizeFailureRef] {
        Mode.allCases.flatMap { mode in
            system.semantic.compactMap { t in
                system.enforced[t.id]?[mode]?.passes == false ? SystemizeFailureRef(tokenID: t.id, mode: mode) : nil
            }
        }
    }

    // MARK: b) Targets and measured against: one record each, undone exactly

    @Test func targetAndMeasuredAgainstAreOneRecordEachAndUndo() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        try await S.expectOneRecord(f, session, .setTarget(tokenID: "text.muted", 3.0)) { session.setTarget("text.muted", 3.0) }
        try await S.expectOneRecord(f, session, .setMeasuredAgainst(tokenID: "text.muted", ["bg"])) {
            session.setMeasuredAgainst("text.muted", ["bg"])
        }
        #expect(!session.setTarget("text.muted", 4.5))   // already 4.5 after the undo
        let inspector = try #require(session.tokenInspector("text.muted"))
        #expect(inspector.targetOptions == [3.0, 4.5, 7.0])
    }

    // MARK: c) Fuji dawn's failure and its fix

    @Test func fujiFailsTextOnAccentAndApplyAndUnpinFixesIt() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let fuji = try Self.fuji(session)
        #expect(session.systemizeFailures == [SystemizeFailureRef(tokenID: "text.on-accent", mode: .light)])
        let banner = try #require(session.failureBanner)
        #expect(banner.count == 1)
        #expect(banner.title == "One token below 4.5:1 in light mode")
        #expect(banner.detail == "accent is pinned to fuji.600, so Koppsa will not move it. Export notes it until you choose.")

        // The failing token and the token it is measured against both open the fix inspector.
        for id in ["accent", "text.on-accent"] {
            let inspector = try #require(session.failureInspector(id))
            #expect(inspector.ratioText == "3.55:1")
            #expect(inspector.options.map(\.title) == ["Move to fuji.700", "Move to fuji.800", "Large text only"])
            #expect(inspector.options.map(\.ratioText) == ["5.10", "7.44", "3.55"])
            #expect(inspector.options.map(\.detail) == ["One step deeper", "The palette tone itself", "Target 3.0 for this token"])
            #expect(inspector.follows(0) == "text.on-accent follows. neutral.50 on fuji.700 reads 5.10:1.")
        }
        let previews = try #require(session.failurePreviews)
        #expect(previews.before.title == "Light, as pinned" && previews.after.title == "Light, with fuji.700")

        let aa = try #require(session.failureInspector("accent")?.options.first)
        guard case .suggestion(let tokenID, let mode, let option) = aa.fix else { Issue.record("not a suggestion"); return }
        try await S.expectOneRecord(f, session, .applySuggestion(tokenID: tokenID, mode: mode, option: option)) {
            session.applyFix(aa)
        }
        // Redo by applying again (the helper undid it), then check the result.
        #expect(session.applyFix(aa))
        let system = try S.tokens(session)
        let accent = try #require(system.semantic.first { $0.id == "accent" })
        #expect(accent.light == StepRef(rampID: fuji.id, step: 7) && !accent.pinned)
        #expect(session.systemizeFailures.isEmpty && session.failureBanner == nil && session.failureCount == 0)
    }

    @Test func largeTextOnlySetsTheTarget() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let large = try #require(session.failureInspector("text.on-accent")?.options.last)
        try await S.expectOneRecord(f, session, .setTarget(tokenID: "text.on-accent", 3.0)) { session.applyFix(large) }
    }

    // MARK: d) F cycles through the failing tokens and wraps

    @Test func fCyclesThroughFailingTokensAndWraps() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        // A second failure: text.secondary pinned and asked for 7.0.
        #expect(session.togglePin("text.secondary"))
        #expect(session.setTarget("text.secondary", 7.0))
        let expected = Self.failing(try S.tokens(session))
        #expect(expected.count >= 2)
        #expect(session.systemizeFailures == expected)
        #expect(SystemizeKey.action(characters: "f", modifiers: []) == .nextFailure)
        session.systemizeSelection = nil
        for want in expected + [expected[0]] {
            session.perform(.nextFailure)
            #expect(session.systemizeSelection == .token(want.tokenID))
            #expect(session.systemizeMode == want.mode)
            #expect(session.systemizeDark == (want.mode == .dark))
        }
    }

    // MARK: e) The failure count

    @Test func failureCountIsTheFailingTokenModes() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.failureCount == Self.failing(try S.tokens(session)).count)
        #expect(session.togglePin("text.secondary"))
        #expect(session.setTarget("text.secondary", 7.0))
        #expect(session.failureCount == Self.failing(try S.tokens(session)).count)
        // text.secondary misses 7.0 in both modes, text.on-accent in light: three token modes.
        #expect(session.failureCount == 3)
        // Remove both failures: zero shows no failure card.
        #expect(session.setTarget("text.secondary", 4.5))
        #expect(session.setTarget("text.on-accent", 3.0))
        #expect(session.failureCount == 0 && session.failureBanner == nil)
    }

    // MARK: Dark view (screen 38)

    @Test func dTogglesTheDarkViewWithTheDarkRefs() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(SystemizeKey.action(characters: "d", modifiers: []) == .toggleMode)
        #expect(!session.systemizeDark)
        session.perform(SystemizeKey.Action.toggleMode)
        #expect(session.systemizeDark && session.systemizeMode == .dark)
        let model = try #require(session.systemizeDarkView)
        let system = try S.tokens(session)
        #expect(model.rows.map(\.id) == system.semantic.map(\.id))
        let onAccent = try #require(model.rows.first { $0.id == "text.on-accent" })
        // H14a: Match light contrast only raises, so text.on-accent (7.87, above light's 3.55) stays at 950.
        #expect(onAccent.label == "neutral.950" && onAccent.status == "7.87" && onAccent.passes)
        #expect(model.rows.first { $0.id == "bg" }?.status == "ground")
        let surface = try #require(model.rows.first { $0.id == "surface" })
        let bg = try system.resolveEffective(tokenID: "bg", mode: .dark)
        let s = try system.resolveEffective(tokenID: "surface", mode: .dark)
        #expect(surface.status == "step \(PaletteSession.ratioText(PaletteSession.contrast(s, bg)))")
        #expect(model.surfaces.map(\.title) == ["bg", "surface", "raised"])
        #expect(model.surfaces.map(\.step) == ["950", "900", "800"])
        let accentDark = try system.resolveEffective(tokenID: "accent", mode: .dark)
        let r = PaletteSession.ratioText(PaletteSession.contrast(accentDark, bg))
        #expect(model.note == "accent moves from fuji.600 to fuji.400 in dark. It reaches \(r):1 on bg, so the button "
                + "text flips to neutral.950.")
        session.setSystemizeDark(false)
        #expect(!session.systemizeDark && session.systemizeMode == .light)
    }

    // MARK: f) New token (screen 67)

    @Test func newTokenRefusesBadNamesAndAddsAMeasurableToken() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let fuji = try Self.fuji(session)
        var draft = try #require(session.newTokenDraft())
        #expect(draft.kind == .border)
        draft.light = StepRef(rampID: fuji.id, step: 6)
        draft.dark = StepRef(rampID: fuji.id, step: 3)
        draft.name = "Border Focus"
        #expect(session.addToken(draft)
                == TokenError.invalidName("Border Focus", reason: "use only lowercase letters, digits and hyphens").message)
        #expect(session.addToken(SystemizeNewToken(name: "bg", kind: .fill, light: draft.light, dark: draft.dark))
                == TokenError.duplicateName("bg").message)

        draft.name = "border.focus"
        let check = session.newTokenCheck(draft)
        #expect(check.lightLabel == "Light · fuji.600" && check.darkLabel == "Dark · fuji.300")
        #expect(check.light.hasSuffix(" on bg") && check.dark.hasSuffix(" on bg"))
        let expected = TokenEdit.addToken(name: "border.focus", light: draft.light, dark: draft.dark, target: 3.0,
                                          measuredAgainst: ["bg", "surface"])
        try await S.expectOneRecord(f, session, expected) { session.addToken(draft) == nil }
        #expect(session.addToken(draft) == nil)
        let system = try S.tokens(session)
        let token = try #require(system.semantic.first { $0.name == "border.focus" })
        #expect(token.target == 3.0 && token.measuredAgainst == ["bg", "surface"])
        #expect(system.enforced[token.id]?[.light]?.ratio != nil && system.enforced[token.id]?[.dark]?.ratio != nil)
        let css = try CSSExporter.export(system, context: ExportContext(appVersion: "1", paletteName: "Fuji dawn", date: "2026-12-07"),
                                         options: CSSOptions())
        #expect(css.contains("  --color-border-focus: var(--color-fuji-"))
        #expect(session.systemize?.tokens.contains { $0.name == "border.focus" } == true)
    }

    @Test func newTokenKindsSetTargetAndGrounds() {
        #expect(SystemizeNewToken.Kind.text.target == 4.5 && SystemizeNewToken.Kind.text.measuredAgainst == ["bg", "surface"])
        #expect(SystemizeNewToken.Kind.fill.target == nil && SystemizeNewToken.Kind.fill.measuredAgainst.isEmpty)
        #expect(SystemizeNewToken.Kind.border.target == 3.0 && SystemizeNewToken.Kind.border.measuredAgainst == ["bg", "surface"])
    }
}

import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

@Suite struct EnforcementTests {
    typealias F = TokenFixtures

    /// The doc 05 3.4 example: the golden rust ramp (#B4532A at 600) and the golden 11.6 neutral (hue 50, peak 0.0115)
    /// with the 16 default tokens.
    static var golden: TokenSystem {
        let rust = Ramp(id: "ramp-1", name: "rust", kind: .palette, anchors: [6: Tone(id: F.id(1), color: F.rust, weight: 1)],
                        base: .anchor(step: 6))
        let neutral = Ramp(id: "neutral", name: "neutral", kind: .neutral, anchors: [:], base: .neutral(hue: 50, peakChroma: 0.0115))
        return TokenSystem(ramps: [rust, neutral], semantic: TokenSystem.defaultTokens(accent: "ramp-1"))
    }

    static func n(_ step: Int) -> StepRef { StepRef(rampID: "neutral", step: TokenSystem.index(step)) }
    static func a(_ step: Int) -> StepRef { StepRef(rampID: "ramp-1", step: TokenSystem.index(step)) }
    static func r2(_ x: Double) -> String { String(format: "%.2f", x) }

    /// Ratio of a token's effective colour on another token's effective colour.
    static func on(_ s: TokenSystem, _ token: String, _ other: String, _ mode: Mode) throws -> Double {
        TokenSystem.contrast(try s.resolveEffective(tokenID: token, mode: mode), try s.resolveEffective(tokenID: other, mode: mode))
    }

    static func printEnforcement(_ s: TokenSystem, _ label: String) {
        for mode in Mode.allCases {
            for t in s.semantic where t.target != nil {
                let e = s.enforced[t.id]![mode]!
                print("\(label) \(mode.rawValue) \(t.id): \(s.label(e.chosen)) -> \(s.label(e.effective)), worst "
                      + "\(e.ratio.map { String(format: "%.4f", $0) } ?? "-") against \(e.against ?? "-"), passes \(e.passes)")
            }
        }
        for n in s.notices { print("\(label) notice [\(n.kind.rawValue)] \(n.message)") }
    }

    // MARK: a) Doc 05 5.1

    @Test func goldenEnforcement() throws {
        // Doc 05 5.1 is the usual enforcement: the dark mode rules (4.3) off.
        let s = DarkRulesTests.with(Self.golden, .allOff)
        Self.printEnforcement(s, "golden")
        // Doc 05 5.1 (worst over the measured-against list): token, chosen, effective, worst ratio, against.
        let light: [(String, StepRef, StepRef, String, String)] = [
            ("border.strong", Self.n(500), Self.n(600), "3.81", "surface"),
            ("text.primary", Self.n(950), Self.n(950), "12.17", "surface.strong"),
            ("text.secondary", Self.n(700), Self.n(700), "4.78", "surface.strong"),
            ("text.muted", Self.n(600), Self.n(700), "5.57", "surface"),
            ("text.inverse", Self.n(50), Self.n(50), "15.51", "text.primary"),
            ("text.accent", Self.a(700), Self.a(700), "6.10", "surface"),
            ("text.on-accent", Self.n(50), Self.n(50), "4.63", "accent"),
            ("accent", Self.a(600), Self.a(600), "4.24", "surface"),
            ("accent.hover", Self.a(700), Self.a(700), "6.67", "bg"),
            ("accent.pressed", Self.a(800), Self.a(800), "9.57", "bg"),
            ("focus.ring", Self.a(500), Self.a(600), "4.24", "surface"),
        ]
        for (token, chosen, effective, ratio, against) in light {
            let e = s.enforced[token]![.light]!
            #expect(e.chosen == chosen && e.effective == effective && e.moved == (chosen != effective), "\(token)")
            #expect(Self.r2(e.ratio!) == ratio && e.against == against && e.passes, "\(token): \(e.ratio!) against \(e.against!)")
        }
        // The single-pair ratios printed in the earlier version of 5.1 (on N 50, or on accent).
        let pairs: [(String, String, String)] = [
            ("text.primary", "bg", "15.51"), ("text.muted", "bg", "6.09"), ("border.strong", "bg", "4.16"),
            ("accent", "bg", "4.63"), ("text.on-accent", "accent", "4.63"), ("text.accent", "bg", "6.67"),
        ]
        for (token, other, ratio) in pairs { #expect(Self.r2(try Self.on(s, token, other, .light)) == ratio, "\(token) on \(other)") }
        // The failing defaults, before moving.
        #expect(Self.r2(TokenSystem.contrast(try s.resolve(Self.n(600)), try s.resolve(Self.n(50)))) == "4.16")
        #expect(Self.r2(TokenSystem.contrast(try s.resolve(Self.n(500)), try s.resolve(Self.n(50)))) == "2.90")
        #expect(s.enforced["text.muted"]![.light]!.chosen == Self.n(600) && s.enforced["text.muted"]![.light]!.moved)
        #expect(s.enforced["border.strong"]![.light]!.chosen == Self.n(500) && s.enforced["border.strong"]![.light]!.moved)
        #expect(s.notices.contains(Notice(kind: .sharedStep, message: "text.muted now shares N 700 with text.secondary")))
        #expect(s.notices.contains(Notice(kind: .moved, message: "text.muted moved from N 600 to N 700 in light to reach 4.5:1")))
        #expect(s.notices.contains(Notice(kind: .moved, message: "border.strong moved from N 500 to N 600 in light to reach 3.0:1")))
        #expect(s.notices.contains(Notice(kind: .moved, message: "focus.ring moved from A 500 to A 600 in light to reach 3.0:1")))
        #expect(s.notices.contains(Notice(kind: .sharedStep, message: "focus.ring now shares A 600 with accent")))

        // Everything else passes in place, in light.
        for t in s.semantic where !["text.muted", "border.strong", "focus.ring"].contains(t.id) {
            let e = s.enforced[t.id]![.light]!
            #expect(!e.moved && e.passes, "\(t.id) light: \(s.label(e.chosen)) -> \(s.label(e.effective))")
        }

        // Dark: every token passes without moving, with the doc's ratios.
        for t in s.semantic {
            let e = s.enforced[t.id]![.dark]!
            #expect(!e.moved && e.passes, "\(t.id) dark")
        }
        let dark: [(String, String, String)] = [
            ("text.primary", "bg", "15.51"), ("text.muted", "bg", "7.48"), ("border.strong", "bg", "3.73"),
            ("accent", "bg", "7.06"), ("text.on-accent", "accent", "7.06"),
        ]
        for (token, other, ratio) in dark { #expect(Self.r2(try Self.on(s, token, other, .dark)) == ratio, "\(token) dark") }
        let darkWorst: [(String, String, String)] = [
            ("text.primary", "8.95", "surface.strong"), ("text.muted", "6.12", "surface"), ("border.strong", "3.05", "surface"),
            ("accent", "5.78", "surface"), ("text.on-accent", "7.06", "accent"),
        ]
        for (token, ratio, against) in darkWorst {
            let e = s.enforced[token]![.dark]!
            #expect(Self.r2(e.ratio!) == ratio && e.against == against, "\(token) dark: \(e.ratio!) against \(e.against!)")
        }
        #expect(!s.notices.contains { $0.message.hasSuffix("(dark)") || $0.message.contains("in dark") })
    }

    // MARK: b) Pinned

    @Test func pinned() throws {
        let s = try Self.golden.setPinned(tokenID: "text.muted", true)
        let e = s.enforced["text.muted"]![.light]!
        #expect(e.effective == Self.n(600) && !e.moved && !e.passes)
        let fails = s.notices.filter { $0.kind == .fails }
        print("pinned: \(fails.map(\.message))")
        #expect(fails.count == 1)
        #expect(fails.first?.message == "text.muted fails 4.5 against surface in light: best 3.81 at N 600")
        // The chosen refs are never overwritten.
        #expect(s.semantic.first { $0.id == "text.muted" }!.light == Self.n(600))
    }

    // MARK: c) Ramp end

    @Test func rampEnd() throws {
        let s = try Self.golden.addToken(name: "chart.faint", light: Self.n(100), dark: Self.n(900), target: 21,
                                         measuredAgainst: ["bg"])
        let e = s.enforced["custom-1"]![.light]!
        #expect(e.effective == Self.n(950) && e.moved && !e.passes)
        #expect(Self.r2(e.ratio!) == "15.51")
        #expect(s.notices.contains(Notice(kind: .fails, message: "chart.faint fails 21.0 against bg in light: best 15.51 at N 950")))
        let d = s.enforced["custom-1"]![.dark]!
        #expect(d.effective == Self.n(50) && !d.passes)
        #expect(s.notices.contains(Notice(kind: .fails, message: "chart.faint fails 21.0 against bg in dark: best 15.51 at N 50")))
    }

    // MARK: d) Order

    @Test func onAccentUsesEffectiveAccent() throws {
        // The default accent is pinned (F1c); unpinned here so it moves.
        let s = try Self.golden.setPinned(tokenID: "accent", false).repoint(tokenID: "accent", mode: .light, to: Self.a(400))
        Self.printEnforcement(s, "accent at A 400")
        let accent = s.enforced["accent"]![.light]!
        #expect(accent.chosen == Self.a(400) && accent.moved && accent.effective != Self.a(400))
        let onAccent = s.enforced["text.on-accent"]![.light]!
        let expected = TokenSystem.contrast(try s.resolve(Self.n(50)), try s.resolve(accent.effective))
        #expect(onAccent.ratio == expected && onAccent.against == "accent")
        // Against the chosen A 400 it would fail.
        #expect(TokenSystem.contrast(try s.resolve(Self.n(50)), try s.resolve(Self.a(400))) < 4.5)
        #expect(onAccent.passes && !onAccent.moved)
    }

    // MARK: e) Repointing

    @Test func repointReruns() throws {
        let low = try Self.golden.repoint(tokenID: "text.muted", mode: .light, to: Self.n(500))
        let e = low.enforced["text.muted"]![.light]!
        #expect(e.chosen == Self.n(500) && e.effective == Self.n(700) && e.moved)
        #expect(low.notices.contains(Notice(kind: .moved, message: "text.muted moved from N 500 to N 700 in light to reach 4.5:1")))
        let deep = try Self.golden.repoint(tokenID: "text.muted", mode: .light, to: Self.n(800))
        let d = deep.enforced["text.muted"]![.light]!
        #expect(d.chosen == Self.n(800) && d.effective == Self.n(800) && !d.moved && d.passes)
        #expect(!deep.notices.contains { $0.message.hasPrefix("text.muted") })
    }

    // MARK: f) Matrix

    @Test func matrix() throws {
        let s = Self.golden
        let m = s.matrix(mode: .light)
        let rows = ["border.strong", "text.primary", "text.secondary", "text.muted", "text.inverse", "text.accent",
                    "text.on-accent", "accent", "accent.hover", "accent.pressed", "focus.ring"]
        #expect(m.rows == rows)
        #expect(m.columns == ["bg", "surface", "surface.strong", "accent", "accent.subtle"])
        #expect(m.cells.count == rows.count * 5)
        for cell in m.cells {
            let token = s.semantic.first { $0.id == cell.row }!
            #expect(cell.measured == token.measuredAgainst.contains(cell.column), "\(cell.row) × \(cell.column)")
            #expect(cell.ratio == (try Self.on(s, cell.row, cell.column, .light)))
            #expect(cell.passes == (cell.ratio >= token.target!))
        }
        let muted = m.cells.first { $0.row == "text.muted" && $0.column == "bg" }!
        #expect(Self.r2(muted.ratio) == "6.09" && muted.passes && muted.measured)
        #expect(!m.cells.first { $0.row == "text.muted" && $0.column == "accent" }!.measured)

        // Custom tokens: a background token becomes a column, a targeted one a row at the end.
        let custom = try s.addToken(name: "panel", light: Self.n(500), dark: Self.n(500), target: nil, measuredAgainst: [])
        let mean = TokenSystem.contrast(try s.resolve(Self.a(400)), try s.resolve(Self.n(500)))
        let meanUp = TokenSystem.contrast(try s.resolve(Self.a(600)), try s.resolve(Self.n(500)))
        let here = TokenSystem.contrast(try s.resolve(Self.a(500)), try s.resolve(Self.n(500)))
        let target = (min(mean, meanUp) * 100).rounded(.down) / 100
        print("tie case: A500 on N500 \(here), A400 \(mean), A600 \(meanUp), target \(target)")
        #expect(here < target && mean >= target && meanUp >= target)
        let both = try custom.addToken(name: "chart.line", light: Self.a(500), dark: Self.a(500), target: target, measuredAgainst: [])
        let m2 = both.matrix(mode: .light)
        #expect(m2.rows.last == "custom-2" && m2.columns.last == "custom-1")

        // Nearest passing step.
        #expect(s.nearestPassingStep(tokenID: "text.muted", mode: .light, against: "bg") == Self.n(700))
        let pinned = try s.setPinned(tokenID: "text.muted", true)
        #expect(pinned.nearestPassingStep(tokenID: "text.muted", mode: .light, against: "bg") == Self.n(700))
        #expect(pinned.nearestPassingStep(tokenID: "text.muted", mode: .light, against: "surface") == Self.n(700))
        #expect(s.nearestPassingStep(tokenID: "accent", mode: .dark, against: "bg") == Self.a(400))
        // Tie: A400 and A600 both pass against N500; the column is lighter than A500, so the darker A600 wins.
        #expect(try both.resolve(Self.n(500)).L > (try both.resolve(Self.a(500))).L)
        #expect(both.nearestPassingStep(tokenID: "custom-2", mode: .light, against: "custom-1") == Self.a(600))
        // No step passes.
        let impossible = try s.addToken(name: "chart.faint", light: Self.n(100), dark: Self.n(900), target: 21, measuredAgainst: [])
        #expect(impossible.nearestPassingStep(tokenID: "custom-1", mode: .light, against: "bg") == nil)
        #expect(s.nearestPassingStep(tokenID: "bg", mode: .light, against: "surface") == nil)
    }

    // MARK: g) Fuji dawn

    static var fuji: TokenSystem {
        let p = Fixtures.fujiDawn
        return TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
    }

    /// Fuji dawn with its tone names removed, so ramps take hue names (the colors-fuji.md golden predates tone-named
    /// ramps, doc 05 3.2).
    static var fujiAutoNamed: TokenSystem {
        var p = Fixtures.fujiDawn
        for i in p.tones.indices { p.tones[i].name = nil }
        return TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
    }

    @Test func fujiDawn() throws {
        let s = Self.fuji
        Self.printEnforcement(s, "fuji")
        let fuji = s.ramps.first { $0.anchors.values.contains { $0.name == "Fuji" } }!
        #expect(fuji.anchors.keys.sorted() == [8])   // palette tone at 800 (the designed fixture)
        let f = { (step: Int) in StepRef(rampID: fuji.id, step: TokenSystem.index(step)) }
        #expect(fuji.steps[6].hex.lowercased() == "#547adb" && fuji.steps[7].hex.lowercased() == "#385ec9"
                && fuji.steps[8].hex.lowercased() == "#1f40b6")
        let bg = try s.resolveEffective(tokenID: "bg", mode: .light)
        let r = (6...8).map { TokenSystem.contrast(fuji.steps[$0], bg) }
        print("fuji on bg (\(bg.hex)): 600 \(r[0]), 700 \(r[1]), 800 \(r[2])")

        // accent stays on fuji.600: pinned, passes 3.0.
        let accent = s.enforced["accent"]![.light]!
        #expect(s.semantic.first { $0.id == "accent" }!.pinned)
        #expect(accent.effective == f(600) && !accent.moved && accent.passes)
        // text.on-accent (N 50 = Snow since H11b-1) fails with 3.5504 and has a fails notice.
        let on = s.enforced["text.on-accent"]![.light]!
        #expect(!on.passes && String(format: "%.4f", on.ratio!) == "3.5504")
        #expect(s.notices.contains(Notice(kind: .fails, message: "text.on-accent fails 4.5 against accent in light: best 3.55 at N 50")))
        // accent has a pair suggestion for text.on-accent: fuji.700 (AA) and fuji.800 (AAA).
        let suggestion = try #require(s.suggestions.first { $0.tokenID == "accent" && $0.mode == .light && $0.forToken == "text.on-accent" })
        print("fuji suggestion: \(suggestion.options.map { "\(s.label($0.step)) \($0.level) \($0.forRatio) own \($0.ownWorstRatio)" })")
        #expect(suggestion.options.map(\.step) == [f(700), f(800)])
        #expect(suggestion.options.map(\.level) == ["AA", "AAA"])
        #expect(suggestion.options.map { String(format: "%.4f", $0.forRatio) } == ["5.0973", "7.4354"])
        #expect(suggestion.options.allSatisfy { $0.ownWorstRatio >= 3.0 })
        #expect(s.suggestions.count == 1)

        // Apply and unpin fuji.700.
        let applied = try s.applySuggestion(suggestion.options[0], to: "accent", mode: .light)
        let a2 = applied.enforced["accent"]![.light]!
        #expect(!applied.semantic.first { $0.id == "accent" }!.pinned)
        #expect(a2.chosen == f(700) && a2.effective == f(700) && a2.passes)
        let on2 = applied.enforced["text.on-accent"]![.light]!
        #expect(on2.passes && String(format: "%.4f", on2.ratio!) == "5.0973")
        #expect(!applied.notices.contains { $0.kind == .fails })
        #expect(applied.suggestions.isEmpty)
        #expect(s.nearestPassingStep(tokenID: "accent", mode: .light, against: "bg") == f(600))
    }

    // MARK: Pinned accent and suggestions (F1c)

    @Test func pinnedAccentFailingIsReported() throws {
        let s = try Self.golden.repoint(tokenID: "accent", mode: .light, to: Self.a(300))
        let e = s.enforced["accent"]![.light]!
        #expect(e.chosen == Self.a(300) && e.effective == Self.a(300) && !e.moved && !e.passes)
        let fails = s.notices.filter { $0.kind == .fails && $0.message.hasPrefix("accent ") }
        print("pinned accent: \(fails.map(\.message))")
        #expect(fails.count == 1)
        #expect(fails.first?.message.hasPrefix("accent fails 3.0 against surface in light: best ") == true)
        #expect(!s.notices.contains { $0.kind == .moved && $0.message.hasPrefix("accent ") })
    }

    @Test func suggestionsAreNeverApplied() throws {
        let s = Self.fuji
        #expect(!s.suggestions.isEmpty)
        let edited = try s.renameToken(tokenID: "text.muted", to: "text.quiet")
            .repoint(tokenID: "text.secondary", mode: .dark, to: StepRef(rampID: "neutral", step: 2))
            .setOverride(rampID: "neutral", step: 4, s.ramps.last!.steps[4])
        for system in [s, edited] {
            #expect(system.semantic.first { $0.id == "accent" }!.light == s.semantic.first { $0.id == "accent" }!.light)
            #expect(system.semantic.first { $0.id == "accent" }!.pinned)
            #expect(system.enforced["accent"]![.light]!.effective == s.enforced["accent"]![.light]!.chosen)
        }
        #expect(edited.suggestions == s.suggestions)
    }

    // MARK: h) Determinism

    @Test func determinism() throws {
        let p = Fixtures.fujiDawn
        let a = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        let b = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        #expect(!a.suggestions.isEmpty)
        #expect(a.enforced == b.enforced && a.notices == b.notices && a.suggestions == b.suggestions && a == b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(a)
        #expect(bytes == (try encoder.encode(b)))
        #expect(try JSONDecoder().decode(TokenSystem.self, from: bytes) == a)
        let g1 = try Self.golden.setPinned(tokenID: "text.muted", true), g2 = try Self.golden.setPinned(tokenID: "text.muted", true)
        #expect(try encoder.encode(g1) == encoder.encode(g2))
    }
}

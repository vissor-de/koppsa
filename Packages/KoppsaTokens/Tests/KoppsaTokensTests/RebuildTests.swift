import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// TokenSystem.rebuild (doc 05, 4.2): edits carried across palette changes.
@Suite struct RebuildTests {
    typealias F = TokenFixtures

    static let blue = OKLCH(L: 0.45, C: 0.10, h: 250)
    static let green = OKLCH(L: 0.60, C: 0.14, h: 150)
    static let yellow = OKLCH(L: 0.80, C: 0.12, h: 90)
    static let violet = OKLCH(L: 0.55, C: 0.12, h: 310)

    /// Tones with fixed IDs F.id(n), equal weights.
    static func palette(_ tones: [(Int, OKLCH)]) -> Palette {
        let t = tones.map { Tone(id: F.id($0.0), color: $0.1, weight: 1 / Double(tones.count)) }
        return try! Palette(id: F.id(100), name: "test", tones: t, source: .manual)
    }

    /// White (1), rust (2), blue (3), green (4).
    static let base = palette([(1, F.white), (2, F.rust), (3, blue), (4, green)])

    /// Automatic roles with the accent on the given tone.
    static func roles(_ p: Palette, accent: Int = 2) -> RoleMap {
        var r = Roles.automatic(for: p)
        r.accent = .tone(F.id(accent))
        return r
    }

    static func build(_ p: Palette, accent: Int = 2) -> TokenSystem {
        TokenSystem.build(palette: p, roles: roles(p, accent: accent), naming: F.naming)
    }

    static func rebuild(_ old: TokenSystem, _ p: Palette, accent: Int = 2) -> TokenSystem {
        TokenSystem.rebuild(from: old, palette: p, roles: roles(p, accent: accent), naming: F.naming)
    }

    static func ramp(_ s: TokenSystem, tone n: Int) -> Ramp? {
        s.ramps.first { $0.kind == .palette && $0.anchorToneIDs.contains(F.id(n)) }
    }

    static func token(_ s: TokenSystem, _ id: String) -> SemanticToken { s.semantic.first { $0.id == id }! }

    static func replacing(_ p: Palette, _ n: Int, with color: OKLCH) -> Palette {
        var copy = p
        let i = copy.tones.firstIndex { $0.id == F.id(n) }!
        copy.tones[i].color = color
        return copy
    }

    static func encoded(_ s: TokenSystem) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return try e.encode(s)
    }

    // a) No edits, same palette: rebuild equals build, byte for byte.
    @Test func idempotent() throws {
        for (p, accent) in [(Self.base, 2), (Self.base, 3), (Fixtures.fujiDawn, 0), (F.palette([F.white, F.rust]), 0)] {
            let r = accent == 0 ? Roles.automatic(for: p) : Self.roles(p, accent: accent)
            let built = TokenSystem.build(palette: p, roles: r, naming: F.naming)
            let again = TokenSystem.rebuild(from: built, palette: p, roles: r, naming: F.naming)
            #expect(again == built)
            #expect(try Self.encoded(again) == Self.encoded(built))
            #expect(built.nextRampNumber == built.ramps.count)        // ramp-1 … ramp-k, then neutral
        }
        let built = Self.build(Self.base)
        #expect(built.ramps.map(\.id) == ["ramp-1", "ramp-2", "ramp-3", "neutral"])
        #expect(built.nextRampNumber == 4)
        #expect(built.semantic.allSatisfy { !$0.userSetLight && !$0.userSetDark })
    }

    // b) A renamed ramp keeps its ID and name when its tone changes.
    @Test func renamedRampKeepsName() throws {
        let built = Self.build(Self.base)
        let rust = try #require(Self.ramp(built, tone: 2))
        let renamed = try built.rename(rampID: rust.id, to: "clay")
        let changed = Self.replacing(Self.base, 2, with: OKLCH(L: 0.66, C: 0.12, h: 41.94))
        let after = Self.rebuild(renamed, changed)
        let ramp = try #require(Self.ramp(after, tone: 2))
        #expect(ramp.id == rust.id && ramp.name == "clay")
        #expect(ramp.anchors.keys.first != rust.anchors.keys.first)        // the anchor step moved
        #expect(after.notices.allSatisfy { $0.kind != .rampRenamed })
        #expect(ramp.userNamed)
        // A ramp whose name was never edited and whose tone did not change keeps its name.
        #expect(Self.ramp(after, tone: 3)?.name == Self.ramp(built, tone: 3)?.name)
        #expect(Self.ramp(after, tone: 3)?.userNamed == false)
    }

    // G1c 0b) A default-named ramp follows its tone's hue name; a user-named one keeps its name.
    @Test func defaultNamesFollowTheTone() throws {
        let p = Self.palette([(1, F.white), (2, F.rust), (4, Self.green)])
        let built = Self.build(p)
        let rust = try #require(Self.ramp(built, tone: 2))
        #expect(!rust.userNamed && rust.name == TokenSystem.hueName(of: F.rust, naming: F.naming))
        let blueish = OKLCH(L: 0.5574, C: 0.12, h: 255)
        let changed = Self.replacing(p, 2, with: blueish)
        let after = Self.rebuild(built, changed)
        let ramp = try #require(Self.ramp(after, tone: 2))
        let blueName = TokenSystem.hueName(of: ramp.anchors.values.first!.color, naming: F.naming)
        #expect(ramp.id == rust.id && ramp.name == blueName && ramp.name != rust.name && !ramp.userNamed)
        #expect(!after.notices.contains { $0.kind == .rampRenamed })

        let clay = try built.rename(rampID: rust.id, to: "clay")
        #expect(clay.ramps.first { $0.id == rust.id }!.userNamed)
        let kept = try #require(Self.ramp(Self.rebuild(clay, changed), tone: 2))
        #expect(kept.name == "clay" && kept.userNamed)
    }

    // c) A user-set ref stays; the other mode follows the defaults.
    @Test func userSetRefStays() throws {
        let built = Self.build(Self.base)
        let n800 = StepRef(rampID: "neutral", step: TokenSystem.index(800))
        let edited = try built.repoint(tokenID: "text.muted", mode: .light, to: n800)
        #expect(Self.token(edited, "text.muted").userSetLight && !Self.token(edited, "text.muted").userSetDark)
        guard case .changed(let shuffled) = Shuffle.tone(F.id(3), in: Self.base, seed: 7) else {
            Issue.record("no shuffle candidate")
            return
        }
        #expect(shuffled.tones.map(\.id) == Self.base.tones.map(\.id))
        let after = Self.rebuild(edited, shuffled)
        let muted = Self.token(after, "text.muted")
        #expect(muted.light == n800 && muted.userSetLight)
        #expect(muted.dark == StepRef(rampID: "neutral", step: TokenSystem.index(400)) && !muted.userSetDark)
    }

    // d) Moving the accent role moves the accent tokens, except user-set modes.
    @Test func accentFollowsRole() throws {
        let built = Self.build(Self.base)
        let rust = try #require(Self.ramp(built, tone: 2)), blue = try #require(Self.ramp(built, tone: 3))
        let r900 = StepRef(rampID: rust.id, step: TokenSystem.index(900))
        let edited = try built.repoint(tokenID: "accent.hover", mode: .light, to: r900)
        let after = Self.rebuild(edited, Self.base, accent: 3)
        let defaults = Dictionary(uniqueKeysWithValues: TokenSystem.defaultTokens(accent: blue.id).map { ($0.id, $0) })
        for id in ["accent", "accent.hover", "accent.pressed", "accent.subtle", "text.accent", "focus.ring"] {
            let t = Self.token(after, id)
            for mode in Mode.allCases {
                if id == "accent.hover" && mode == .light {
                    #expect(t.light == r900 && t.userSetLight)
                } else {
                    #expect(t.ref(mode) == defaults[id]!.ref(mode), "\(id) \(mode)")
                    #expect(t.ref(mode).rampID == blue.id)
                }
            }
        }
        #expect(!after.notices.contains { $0.kind == .accentOnNeutral })
        // The ramps themselves did not change.
        #expect(after.ramps == built.ramps)
    }

    // e) A user-set ref on a removed ramp resets with a notice and its flag clears.
    @Test func removedRampResets() throws {
        let built = Self.build(Self.base)
        let green = try #require(Self.ramp(built, tone: 4))
        var edited = try built.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: green.id, step: 7))
        edited = try edited.addToken(name: "chart.one", light: StepRef(rampID: green.id, step: 4),
                                     dark: StepRef(rampID: green.id, step: 3), target: nil, measuredAgainst: [])
        let custom = Self.token(edited, "custom-1")
        #expect(custom.userSetLight && custom.userSetDark)

        let after = Self.rebuild(edited, try Self.base.removing(F.id(4)))
        #expect(!after.ramps.contains { $0.id == green.id })
        let muted = Self.token(after, "text.muted")
        #expect(muted.light == StepRef(rampID: "neutral", step: TokenSystem.index(600)) && !muted.userSetLight)
        let chart = Self.token(after, "custom-1")
        #expect(chart.light == StepRef(rampID: "neutral", step: 4) && chart.dark == StepRef(rampID: "neutral", step: 3))
        #expect(!chart.userSetLight && !chart.userSetDark && chart.name == "chart.one")
        let carried = after.notices.prefix { $0.kind == .tokenReset }
        #expect(carried.map(\.message) == ["text.muted reset to default because its ramp was removed",
                                           "chart.one reset to default because its ramp was removed"])
        #expect(after.notices.count > carried.count)                       // enforcement notices follow

        // The notices survive later edits until the next rebuild, and are gone after it.
        let pinned = try after.setPinned(tokenID: "text.primary", true)
        #expect(pinned.notices.filter { $0.kind == .tokenReset }.count == 2)
        #expect(!Self.rebuild(pinned, try Self.base.removing(F.id(4))).notices.contains { $0.kind == .tokenReset })
    }

    // f) New ramps get new numbers; numbers are never reused.
    @Test func rampNumbering() throws {
        let built = Self.build(Self.base)
        let p1 = Self.palette([(1, F.white), (2, F.rust), (3, Self.blue), (5, Self.yellow)])
        let s1 = Self.rebuild(built, p1)
        #expect(Self.ramp(s1, tone: 5)?.id == "ramp-4")
        #expect(Self.ramp(s1, tone: 2)?.id == "ramp-1" && Self.ramp(s1, tone: 3)?.id == "ramp-2")
        #expect(s1.nextRampNumber == 5)
        let p2 = Self.palette([(1, F.white), (2, F.rust), (3, Self.blue), (6, Self.violet)])
        let s2 = Self.rebuild(s1, p2)
        #expect(Self.ramp(s2, tone: 6)?.id == "ramp-5")
        #expect(s2.nextRampNumber == 6)
        #expect(Set(s2.ramps.map(\.id)) == ["ramp-1", "ramp-2", "ramp-5", "neutral"])
        // Survives encoding.
        let decoded = try JSONDecoder().decode(TokenSystem.self, from: Self.encoded(s2))
        #expect(decoded == s2 && decoded.nextRampNumber == 6)
    }

    // g) An override on a step that becomes an anchor is dropped with a notice; the others stay.
    @Test func overridesOnNewAnchorsDrop() throws {
        let built = Self.build(Self.base)
        let rust = try #require(Self.ramp(built, tone: 2))
        #expect(rust.anchors.keys.sorted() == [6])
        func tweak(_ c: OKLCH) -> OKLCH { OKLCH(L: c.L, C: c.C * 0.9, h: c.h) }
        var edited = try built.setOverride(rampID: rust.id, step: 5, tweak(rust.color(at: 5)))
        edited = try edited.setOverride(rampID: rust.id, step: 8, tweak(rust.color(at: 8)))
        let neutral = edited.ramps.first { $0.id == "neutral" }!
        edited = try edited.setOverride(rampID: "neutral", step: 3, tweak(neutral.color(at: 3)))
        let kept8 = edited.ramps.first { $0.id == rust.id }!.overrides[8]
        let keptN = edited.ramps.first { $0.id == "neutral" }!.overrides[3]

        // The rust tone gets lighter, so its anchor moves to step 500.
        let changed = Self.replacing(Self.base, 2, with: OKLCH(L: 0.66, C: 0.12, h: 41.94))
        let after = Self.rebuild(edited, changed)
        let ramp = try #require(Self.ramp(after, tone: 2))
        #expect(ramp.anchors.keys.sorted() == [5])
        #expect(ramp.overrides.keys.sorted() == [8] && ramp.overrides[8] == kept8)
        #expect(ramp.steps == ramp.computedSteps())
        #expect(after.ramps.first { $0.id == "neutral" }!.overrides == [3: keptN!])
        #expect(after.notices.first == Notice(kind: .overrideDropped,
                                               message: "\(ramp.name) 500 override dropped because the step is now an anchor"))
        #expect(after.notices.filter { $0.kind == .overrideDropped }.count == 1)
    }

    // h) A pinned accent stays pinned; an unpinned one stays unpinned.
    @Test func pinsSurvive() throws {
        let built = Self.build(Self.base)
        #expect(Self.token(built, "accent").pinned)
        let moved = Self.rebuild(built, Self.replacing(Self.base, 3, with: OKLCH(L: 0.40, C: 0.11, h: 240)), accent: 3)
        #expect(Self.token(moved, "accent").pinned)
        let unpinned = try built.setPinned(tokenID: "accent", false)
        #expect(!Self.token(Self.rebuild(unpinned, Self.base), "accent").pinned)
        let pinnedText = try built.setPinned(tokenID: "text.muted", true)
        #expect(Self.token(Self.rebuild(pinnedText, Self.base, accent: 4), "text.muted").pinned)
    }

    // Applying a suggestion marks the mode as user-set.
    @Test func applySuggestionSetsFlag() throws {
        let built = Self.build(Self.base)
        let option = SuggestionOption(step: StepRef(rampID: "neutral", step: 9), forRatio: 9, ownWorstRatio: 9, level: "AAA")
        let applied = try built.applySuggestion(option, to: "text.secondary", mode: .dark)
        #expect(Self.token(applied, "text.secondary").userSetDark && !Self.token(applied, "text.secondary").userSetLight)
    }
}

#if !DEBUG
@Suite struct RebuildPerformanceTests {
    typealias F = TokenFixtures

    // i) rebuild for an 8-tone system, slowest of 5, under 10 ms.
    @Test func eightToneRebuild() throws {
        let colours = [
            F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250), OKLCH(L: 0.20, C: 0.01, h: 60),
            OKLCH(L: 0.80, C: 0.12, h: 90), OKLCH(L: 0.60, C: 0.14, h: 150), OKLCH(L: 0.70, C: 0.08, h: 320),
            OKLCH(L: 0.90, C: 0.02, h: 70),
        ]
        let p = F.palette(colours)
        var old = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        old = try old.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 8))
        guard case .changed(let shuffled) = Shuffle.palette(p, mode: .keepMood, seed: 3) else {
            Issue.record("no shuffle candidate")
            return
        }
        let roles = Roles.automatic(for: shuffled)
        var slowest = 0.0
        var system: TokenSystem?
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            system = TokenSystem.rebuild(from: old, palette: shuffled, roles: roles, naming: F.naming)
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        print(String(format: "rebuild, 8 tones (%d ramps): slowest of 5 %.3f ms", system!.ramps.count, slowest))
        #expect(slowest < 10)
    }
}
#endif

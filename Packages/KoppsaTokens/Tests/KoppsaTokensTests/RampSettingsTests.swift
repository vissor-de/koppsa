import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// Ramp settings (doc 05 3.3, doc 02 11.8, doc 07 screen 66): steps, step names, Chroma in the lights, Warm the darks,
/// and ramps named after named tones (doc 05 3.2).
@Suite struct RampSettingsTests {
    typealias F = TokenFixtures
    static var golden: TokenSystem { EnforcementTests.golden }

    /// The golden system with rust at 13 steps named 1 to 13 and the neutral ramp at 9 steps named 100 to 900.
    static var stepped: TokenSystem {
        get throws {
            try golden.setRampSteps(rampID: "ramp-1", .thirteen)
                .setRampStepNames(rampID: "ramp-1", .ordinal)
                .setRampSteps(rampID: "neutral", .nine)
        }
    }

    static func ramp(_ s: TokenSystem, _ id: String) -> Ramp { s.ramps.first { $0.id == id }! }

    // MARK: a) Defaults reproduce today's ramps

    @Test func defaultsReproduceTodaysRamps() throws {
        let s = Self.golden
        let rust = Self.ramp(s, "ramp-1"), neutral = Self.ramp(s, "neutral")
        #expect(rust.settings == RampSettings())
        #expect(rust.settings.steps == .eleven && rust.settings.names == .hundreds)
        #expect(rust.settings.chromaInLights == 0 && rust.settings.warmDarks == 0)
        #expect(rust.stepNumbers == [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950])
        #expect(rust.stepIndices == 0..<11)
        #expect(rust.steps == RampBuilder.palette(base: F.rust, anchorStep: 600).map(\.color))
        #expect(neutral.steps == RampBuilder.neutral(hue: 50, peakChroma: 0.0115).map(\.color))
        // A default ramp encodes without a settings key, so stored documents keep their bytes.
        let json = String(decoding: try JSONEncoder().encode(rust), as: UTF8.self)
        #expect(!json.contains("settings"))
        #expect(try JSONDecoder().decode(Ramp.self, from: JSONEncoder().encode(rust)) == rust)
    }

    // MARK: b) 9 and 13 steps, ordinal names

    @Test func stepCountsGiveTheEngineLists() throws {
        let s = try Self.golden.setRampSteps(rampID: "ramp-1", .nine).setRampSteps(rampID: "neutral", .thirteen)
        let rust = Self.ramp(s, "ramp-1"), neutral = Self.ramp(s, "neutral")
        #expect(rust.stepNumbers == RampSteps.nine.names && rust.stepIndices == 0..<9)
        #expect(rust.steps == RampBuilder.palette(base: F.rust, steps: .nine, anchorStep: 600).map(\.color))
        #expect(rust.anchors.keys.sorted() == [5] && rust.color(at: 5) == F.rust)
        #expect(neutral.stepNumbers == RampSteps.thirteen.names && neutral.stepIndices == 0..<13)
        #expect(neutral.steps == RampBuilder.neutral(hue: 50, peakChroma: 0.0115, steps: .thirteen).map(\.color))

        let back = try s.setRampSteps(rampID: "ramp-1", .eleven)
        #expect(Self.ramp(back, "ramp-1").steps == Self.ramp(Self.golden, "ramp-1").steps)
    }

    @Test func ordinalNamesRunFromOne() throws {
        let s = try Self.stepped
        let rust = Self.ramp(s, "ramp-1"), neutral = Self.ramp(s, "neutral")
        #expect(rust.stepNumbers == Array(1...13))
        #expect(neutral.stepNumbers == [100, 200, 300, 400, 500, 600, 700, 800, 900])
        // Names alone never move a ref or change a colour.
        let named = try Self.golden.setRampStepNames(rampID: "ramp-1", .ordinal)
        #expect(Self.ramp(named, "ramp-1").steps == Self.ramp(Self.golden, "ramp-1").steps)
        #expect(named.semantic == Self.golden.semantic)
        #expect(Self.ramp(named, "ramp-1").stepNumbers == Array(1...11))
        #expect(named.label(StepRef(rampID: "ramp-1", step: 6)) == "A 7")
    }

    // MARK: c) A step-count change moves refs to the nearest lightness

    @Test func stepCountChangeMovesUserSetRefsByLightness() throws {
        // bg and text.primary set by the designer (both modes), bg pinned too; the rest follow the table (H12c).
        var pinned = try Self.golden.setPinned(tokenID: "bg", true)
        for (id, l, d) in [("bg", 0, 10), ("text.primary", 10, 0)] {
            pinned = try pinned.repoint(tokenID: id, mode: .light, to: StepRef(rampID: "neutral", step: l))
            pinned = try pinned.repoint(tokenID: id, mode: .dark, to: StepRef(rampID: "neutral", step: d))
        }
        let s = try pinned.setRampSteps(rampID: "neutral", .nine)
        let neutral = Self.ramp(s, "neutral")
        for token in s.semantic {
            let old = pinned.semantic.first { $0.id == token.id }!
            for mode in Mode.allCases where old.ref(mode).rampID == "neutral" && old.userSet(mode) {
                let oldL = Self.ramp(pinned, "neutral").color(at: old.ref(mode).step).L
                let new = token.ref(mode).step
                let d = abs(neutral.color(at: new).L - oldL)
                for j in neutral.stepIndices {
                    let dj = abs(neutral.color(at: j).L - oldL)
                    #expect(d < dj || (d == dj && new >= j), "\(token.id) \(mode)")
                }
            }
        }
        let bg = s.semantic.first { $0.id == "bg" }!
        #expect(bg.pinned)
        #expect(bg.light == StepRef(rampID: "neutral", step: 0) && bg.dark == StepRef(rampID: "neutral", step: 8))
        #expect(s.semantic.first { $0.id == "text.muted" }!.light == StepRef(rampID: "neutral", step: 5))   // 600 stays 600
        let messages = s.notices.filter { $0.kind == .stepsChanged }.map(\.message)
        #expect(messages.contains("bg moved from 50 to 100 because neutral now has 9 steps"))
        #expect(messages.contains("bg moved from 950 to 900 because neutral now has 9 steps"))
        #expect(messages.contains("text.primary moved from 950 to 900 because neutral now has 9 steps"))
        #expect(!messages.contains { $0.hasPrefix("text.muted ") || $0.hasPrefix("surface ") })
        // Tokens on other ramps keep their refs.
        #expect(s.semantic.first { $0.id == "accent" }!.light == StepRef(rampID: "ramp-1", step: 6))
        // The notice is carried by later edits (enforcement does not rebuild it).
        let later = try s.setPinned(tokenID: "accent", false)
        #expect(later.notices.filter { $0.kind == .stepsChanged }.map(\.message) == messages)
    }

    @Test func tiesGoToTheDarkerStep() {
        // Exact binary values, so the ties are real ties.
        let steps = [OKLCH(L: 0.75, C: 0, h: 0), OKLCH(L: 0.5, C: 0, h: 0), OKLCH(L: 0.25, C: 0, h: 0)]
        #expect(TokenSystem.nearestStep(L: 0.625, in: steps) == 1)
        #expect(TokenSystem.nearestStep(L: 0.375, in: steps) == 2)
        #expect(TokenSystem.nearestStep(L: 0.875, in: steps) == 0)
    }

    @Test func overridesFollowTheirStepName() throws {
        let edited = try Self.golden.setOverride(rampID: "ramp-1", step: 3, OKLCH(L: 0.82, C: 0.07, h: 40))
        let s = try edited.setRampSteps(rampID: "ramp-1", .thirteen)
        let rust = Self.ramp(s, "ramp-1")
        #expect(rust.overrides.keys.sorted() == [4])   // 300 is index 4 of 13
        #expect(rust.anchors.keys.sorted() == [7])     // 600 is index 7 of 13
        #expect(rust.color(at: 7) == F.rust)
    }

    // MARK: d) Chroma in the lights and Warm the darks

    @Test func chromaInTheLightsChangesOnlyTheLights() throws {
        let before = Self.ramp(Self.golden, "ramp-1")
        let s = try Self.golden.setRampChromaInLights(rampID: "ramp-1", 1)
        let after = Self.ramp(s, "ramp-1")
        #expect(after.settings.chromaInLights == 1)
        #expect(after.color(at: 6) == F.rust)
        for i in 7...10 { #expect(after.steps[i] == before.steps[i]) }
        var grew = false
        for i in 0..<6 {
            let c = after.steps[i]
            #expect(abs(c.L - before.steps[i].L) < 1e-9)
            #expect(c.C >= before.steps[i].C - 1e-9)
            #expect(c.C <= 0.95 * MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB) + 1e-9, "step \(i) capped")
            #expect(c.isInGamut(.sRGB))
            if c.C > before.steps[i].C + 1e-4 { grew = true }
        }
        #expect(grew)
        #expect(try s.setRampChromaInLights(rampID: "ramp-1", 0) == Self.golden)
    }

    @Test func warmTheDarksChangesOnlyTheDarks() throws {
        let before = Self.ramp(Self.golden, "ramp-1")
        let s = try Self.golden.setRampWarmDarks(rampID: "ramp-1", RampSettings.warmOn)
        let after = Self.ramp(s, "ramp-1")
        #expect(RampSettings.warmOn == 0.3)
        #expect(after.color(at: 6) == F.rust)
        for i in 0...5 { #expect(after.steps[i] == before.steps[i]) }
        for i in 7...10 {
            let shift = 0.3 * 20 * Double(i - 6) / 4
            #expect(abs(Hue.difference(from: before.steps[i].h, to: after.steps[i].h) - shift) < 0.05, "step \(i)")
            #expect(after.steps[i].C <= 0.95 * MaxChroma.exact(L: after.steps[i].L, h: after.steps[i].h, gamut: .sRGB) + 1e-9)
        }
        // Never past 55°: a hue at 50° stops there.
        let neutral = try Self.golden.setRampWarmDarks(rampID: "neutral", 1)
        let n = Self.ramp(neutral, "neutral")
        for i in 6...10 { #expect(Hue.difference(from: n.steps[i].h, to: 55) >= -1e-6, "step \(i)") }
        #expect(abs(Hue.difference(from: n.steps[10].h, to: 55)) < 1e-6)   // 20° asked, 5° allowed
        for i in 0...5 { #expect(n.steps[i] == Self.ramp(Self.golden, "neutral").steps[i]) }
        #expect(try s.setRampWarmDarks(rampID: "ramp-1", 0) == Self.golden)
    }

    @Test func settingsNeverTouchOverrides() throws {
        let edit = OKLCH(L: 0.83, C: 0.05, h: 30)
        let edited = try Self.golden.setOverride(rampID: "ramp-1", step: 3, edit)
            .setOverride(rampID: "ramp-1", step: 9, OKLCH(L: 0.30, C: 0.05, h: 30))
        let s = try edited.setRampChromaInLights(rampID: "ramp-1", 1).setRampWarmDarks(rampID: "ramp-1", 0.3)
        let before = Self.ramp(edited, "ramp-1"), after = Self.ramp(s, "ramp-1")
        #expect(after.color(at: 3) == before.color(at: 3) && after.color(at: 9) == before.color(at: 9))
        #expect(after.overrides == before.overrides)
    }

    // MARK: e) TokenEdits replay; history records them one by one (app tests)

    @Test func editsReplayAndRoundTrip() throws {
        let s = Self.golden
        let edits: [TokenEdit] = [
            .setRampSteps(rampID: "neutral", .nine),
            .setRampStepNames(rampID: "ramp-1", .ordinal),
            .setRampChromaInLights(rampID: "ramp-1", 0.75),
            .setRampWarmDarks(rampID: "ramp-1", 0.3),
        ]
        var direct = s, replayed = s
        direct = try direct.setRampSteps(rampID: "neutral", .nine)
        direct = try direct.setRampStepNames(rampID: "ramp-1", .ordinal)
        direct = try direct.setRampChromaInLights(rampID: "ramp-1", 0.75)
        direct = try direct.setRampWarmDarks(rampID: "ramp-1", 0.3)
        for e in edits {
            replayed = try replayed.applying(e)
            #expect(try JSONDecoder().decode(TokenEdit.self, from: JSONEncoder().encode(e)) == e)
        }
        #expect(replayed == direct)
        let back = try JSONDecoder().decode(TokenSystem.self, from: JSONEncoder().encode(direct))
        #expect(back == direct)
        #expect(throws: TokenError.unknownRamp("nope")) { try s.applying(.setRampSteps(rampID: "nope", .nine)) }
        // Amounts outside 0...1 are clamped.
        #expect(Self.ramp(try s.setRampChromaInLights(rampID: "ramp-1", 2), "ramp-1").settings.chromaInLights == 1)
    }

    // MARK: f) Goldens for a 13-step ordinal ramp and a 9-step hundreds ramp

    static let cases: [(String, @Sendable () throws -> String)] = [
        ("css-steps.css", { try CSSExporter.export(stepped, context: ExportTests.context, options: CSSOptions()) }),
        ("tailwind-steps.css", { try TailwindExporter.export(stepped, context: ExportTests.context, options: TailwindOptions()) }),
        ("dtcg-steps-primitives.tokens.json", {
            try DTCGExporter.export(stepped, context: ExportTests.context, options: DTCGOptions())[0].contents
        }),
        ("dtcg-steps-light.tokens.json", {
            try DTCGExporter.export(stepped, context: ExportTests.context, options: DTCGOptions())[1].contents
        }),
        ("dtcg-steps-dark.tokens.json", {
            try DTCGExporter.export(stepped, context: ExportTests.context, options: DTCGOptions())[2].contents
        }),
        ("colors-steps.md", { try MarkdownExporter.export(stepped, context: ExportTests.context, options: MarkdownOptions()) }),
    ]

    @Test func steppedGoldens() throws {
        let write = ProcessInfo.processInfo.environment["KOPPSA_WRITE_GOLDEN"] == "1"
        for (name, make) in Self.cases {
            let out = try make()
            if write {
                try Data(out.utf8).write(to: ExportTests.sourceGolden.appendingPathComponent(name))
                print("wrote \(name)")
                continue
            }
            #expect(Data(out.utf8) == Data(try ExportTests.goldenText(name).utf8), "\(name)")
        }
        let css = try CSSExporter.export(Self.stepped, context: ExportTests.context, options: CSSOptions())
        #expect(css.contains("--color-rust-1: ") && css.contains("--color-rust-13: ") && !css.contains("--color-rust-14:"))
        #expect(css.contains("--color-neutral-100: ") && css.contains("--color-neutral-900: "))
        #expect(!css.contains("--color-neutral-50:") && !css.contains("--color-neutral-950:"))
        #expect(css.contains("--color-accent: var(--color-rust-8);"))   // 600 is step 8 of 13
    }

    // MARK: g) Ramps named after named tones

    static func palette(_ tones: [(String?, OKLCH)]) -> Palette {
        try! Palette(id: F.id(100), name: "named", tones: tones.enumerated().map { k, t in
            Tone(id: F.id(k + 1), color: t.1, name: t.0, weight: 1 / Double(tones.count))
        }, source: .manual)
    }

    static func build(_ p: Palette) -> TokenSystem { TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming) }

    @Test func namedTonesNameTheirRamps() throws {
        let blue = OKLCH(hex: "#2F5FD0")!
        let s = Self.build(Self.palette([(nil, F.white), ("Ember Glow", F.rust), (nil, blue)]))
        let names = s.ramps.map(\.name)
        #expect(names.contains("ember-glow"))
        #expect(names.contains(TokenSystem.hueName(of: blue, naming: F.naming)))
        #expect(names.last == "neutral")
        #expect(s.ramps.allSatisfy { !$0.userNamed })
    }

    /// H14a: "-fill" ends the names of the dark fill ramps (doc 05 4.3), so no user ramp may end with it.
    @Test func fillNamesAreRefused() throws {
        let s = F.build([F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250)])
        let message = "Names ending in -fill are kept for dark fill colours."
        for name in ["sea-fill", "rust-fill", "neutral-fill"] {
            #expect(throws: TokenError.fillName(name)) { try s.rename(rampID: "ramp-1", to: name) }
        }
        #expect(TokenError.fillName("sea-fill").message == message)
        // Through an edit too, and "fill" alone or inside a name is fine.
        #expect(throws: TokenError.fillName("sea-fill")) { try s.applying(.renameRamp(rampID: "ramp-1", to: "sea-fill")) }
        #expect(try s.rename(rampID: "ramp-1", to: "fill").ramps[0].name == "fill")
        #expect(try s.rename(rampID: "ramp-1", to: "fill-sea").ramps[0].name == "fill-sea")
        // A default name that would end in -fill takes the next clash variant.
        let named = Self.build(Self.palette([(nil, F.white), ("Sea fill", F.rust)]))
        #expect(named.ramps[0].name == "sea-fill-2")
        let both = Self.build(Self.palette([(nil, F.white), ("Sea fill", F.rust), ("Sea fill 2", OKLCH(L: 0.45, C: 0.10, h: 250))]))
        #expect(Set(both.ramps.map(\.name)).isSuperset(of: ["sea-fill-2"]))
        #expect(both.ramps.allSatisfy { !$0.name.hasSuffix("-fill") })
    }

    @Test func toneNamesFollowTheNameRules() {
        #expect(TokenSystem.slug("Ember Glow") == "ember-glow")
        #expect(TokenSystem.slug("  Crème Brûlée! ") == "creme-brulee")
        #expect(TokenSystem.slug("Fuji") == "fuji")
        let hue = TokenSystem.hueName(of: F.rust, naming: F.naming)
        func named(_ name: String?) -> String {
            Self.build(Self.palette([(nil, F.white), (name, F.rust)])).ramps[0].name
        }
        #expect(named(nil) == hue)
        #expect(named("7 seas") == hue)                           // must start with a letter
        #expect(named("x") == hue)                                // too short
        #expect(named("Accent") == hue)                           // reserved
        #expect(named(String(repeating: "a", count: 25)) == hue)  // too long
        #expect(named("Rust") == "rust")
    }

    @Test func clashingToneNamesGetNumbers() {
        let s = Self.build(Self.palette([(nil, F.white), ("Rust", F.rust), ("Rust", OKLCH(hex: "#2F5FD0")!)]))
        #expect(s.ramps.map(\.name).prefix(2) == ["rust", "rust-2"])
    }

    @Test func renamingWinsOverToneNames() throws {
        let p = Self.palette([(nil, F.white), ("Ember", F.rust)])
        let s = try Self.build(p).rename(rampID: "ramp-1", to: "brand")
        let rebuilt = TokenSystem.rebuild(from: s, palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        #expect(rebuilt.ramps[0].name == "brand" && rebuilt.ramps[0].userNamed)
        // Without a rename the rebuilt ramp follows the tone's name.
        var renamedTone = p
        renamedTone.tones[1].name = "Clay"
        let plain = TokenSystem.rebuild(from: Self.build(p), palette: renamedTone, roles: Roles.automatic(for: renamedTone),
                                        naming: F.naming)
        #expect(plain.ramps[0].name == "clay")
    }

    @Test func fujiDawnRampsAreNamedAfterItsTones() {
        #expect(EnforcementTests.fuji.ramps.map(\.name) == ["sunrise", "reed", "fuji", "night", "neutral"])
    }

    // MARK: Rebuild keeps settings

    @Test func rebuildKeepsEachMatchedRampsSettings() throws {
        let p = Self.palette([(nil, F.white), (nil, F.rust)])
        let s = try Self.build(p).setRampSteps(rampID: "ramp-1", .thirteen).setRampStepNames(rampID: "ramp-1", .ordinal)
            .setRampChromaInLights(rampID: "ramp-1", 0.5).setRampSteps(rampID: "neutral", .nine)
        let rebuilt = TokenSystem.rebuild(from: s, palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        #expect(Self.ramp(rebuilt, "ramp-1").settings == Self.ramp(s, "ramp-1").settings)
        #expect(Self.ramp(rebuilt, "neutral").settings == Self.ramp(s, "neutral").settings)
        #expect(Self.ramp(rebuilt, "ramp-1").steps == Self.ramp(s, "ramp-1").steps)
        // Default refs land on the same step names (else the nearest target lightness).
        let accent = rebuilt.semantic.first { $0.id == "accent" }!
        #expect(Self.ramp(rebuilt, "ramp-1").stepNumbers.count == 13)
        #expect(RampSteps.thirteen.names[accent.light.step] == 600)
        let bg = rebuilt.semantic.first { $0.id == "bg" }!
        #expect(RampSteps.nine.names[bg.light.step] == 100 && RampSteps.nine.names[bg.dark.step] == 900)
        for t in rebuilt.semantic {
            for m in Mode.allCases { #expect(throws: Never.self) { try rebuilt.resolve(t.ref(m)) } }
        }
    }
}

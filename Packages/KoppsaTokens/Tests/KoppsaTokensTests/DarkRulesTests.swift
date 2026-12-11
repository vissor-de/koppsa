import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// H12e: the four dark mode rules (doc 02 13, doc 05 4.3).
@Suite struct DarkRulesTests {
    typealias F = TokenFixtures
    typealias E = EnforcementTests

    static func with(_ s: TokenSystem, _ rules: DarkRules) -> TokenSystem {
        var out = s
        for rule in DarkRule.allCases { out = out.setDarkRule(rule, rules[rule]) }
        return out
    }

    static func only(_ rule: DarkRule, _ s: TokenSystem) -> TokenSystem {
        var rules = DarkRules.allOff
        rules[rule] = true
        return with(s, rules)
    }

    static func eff(_ s: TokenSystem, _ id: String, _ mode: Mode = .dark) -> StepRef { s.enforced[id]![mode]!.effective }

    /// The outputs before the rules (Golden/pre-h12e), written by the code of H12d.
    static func preText(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Golden/pre-h12e"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    static let ctx = ExportTests.context

    static let systems: [(String, @Sendable () -> TokenSystem)] = [
        ("golden", { E.golden }), ("fuji", { E.fuji }), ("fuji-auto", { E.fujiAutoNamed }),
    ]

    // MARK: Model

    @Test func defaultsAreAsDrawnAndOlderFilesReadAsThem() throws {
        #expect(DarkRules() == DarkRules(keepAccentHue: true, calmLargeFills: true, pureBlackGround: false,
                                         matchLightContrast: true))
        #expect(E.golden.darkRules == DarkRules())
        let old = try JSONDecoder().decode(TokenSystem.self, from: Data(try Self.preText("system-golden.json").utf8))
        #expect(old.darkRules == DarkRules())
        // The defaults are not written, so a document keeps its shape; other settings are.
        let encoder = JSONEncoder()
        #expect(!String(decoding: try encoder.encode(E.golden), as: UTF8.self).contains("darkRules"))
        let off = Self.with(E.golden, .allOff)
        let data = try encoder.encode(off)
        #expect(String(decoding: data, as: UTF8.self).contains("darkRules"))
        #expect(try JSONDecoder().decode(TokenSystem.self, from: data) == off)
    }

    // MARK: a) Every rule off is the system before the rules

    @Test func everyRuleOffIsThePreRulesSystemByteForByte() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for (name, make) in Self.systems {
            let off = Self.with(make(), .allOff)
            var json = String(decoding: try encoder.encode(off), as: UTF8.self)
            let rules = try #require(json.range(of: #""darkRules":\{[^}]*\},"#, options: .regularExpression))
            json.removeSubrange(rules)
            #expect(json == (try Self.preText("system-\(name).json")), "\(name)")
            #expect(try CSSExporter.export(off, context: Self.ctx, options: CSSOptions()) == Self.preText("\(name).css"))
            #expect(try TailwindExporter.export(off, context: Self.ctx, options: TailwindOptions())
                    == Self.preText("\(name)-tailwind.css"))
            for file in try DTCGExporter.export(off, context: Self.ctx, options: DTCGOptions()) {
                #expect(file.contents == (try Self.preText("\(name)-\(file.name)")), "\(name) \(file.name)")
            }
            #expect(try MarkdownExporter.export(off, context: Self.ctx, options: MarkdownOptions()) == Self.preText("\(name).md"))
        }
    }

    // MARK: b) Each rule

    @Test func calmLargeFillsPointTheLargeFillsAtFillRamps() throws {
        let s = Self.only(.calmLargeFills, E.golden), off = Self.with(E.golden, .allOff)
        let fills = ["bg": ("neutral", 950), "surface": ("neutral", 900), "surface.strong": ("neutral", 800),
                     "border": ("neutral", 800), "accent.subtle": ("ramp-1", 900)]
        for (id, (ramp, step)) in fills {
            let ref = Self.eff(s, id)
            #expect(ref == StepRef(rampID: "\(ramp)-fill", step: TokenSystem.index(step)), "\(id)")
            let base = try off.resolve(StepRef(rampID: ramp, step: TokenSystem.index(step)))
            let c = try s.resolve(ref)
            #expect(c == OKLCH(L: base.L, C: base.C * 0.85, h: base.h).mapped(to: .sRGB), "\(id)")
            #expect(abs(c.L - base.L) < 1e-12 && abs(c.C - base.C * 0.85) < 1e-6, "\(id)")
            #expect(Self.eff(s, id, .light) == Self.eff(off, id, .light))
        }
        // neutral 950 C 0.0046 becomes 0.00391.
        #expect(abs(try s.resolve(StepRef(rampID: "neutral-fill", step: 10)).C - 0.0046 * 0.85) < 1e-4)
        // The fill ramps hold only the steps dark tokens use.
        #expect(s.fillSteps("neutral") == [8, 9, 10] && s.fillSteps("ramp-1") == [9])
        #expect(off.fillSteps("neutral").isEmpty)
        // Names: "<ramp>-fill".
        #expect(s.primitiveName(StepRef(rampID: "neutral-fill", step: 10)) == "neutral-fill-950")
    }

    @Test func pureBlackGroundPutsDarkBgOnBlack() throws {
        let s = Self.only(.pureBlackGround, E.golden)
        #expect(Self.eff(s, "bg") == TokenSystem.blackRef)
        let black = try s.resolveEffective(tokenID: "bg", mode: .dark)
        #expect(black.L == 0 && black.C == 0 && NumberFormat.hex(black) == "#000000")
        #expect(Self.eff(s, "bg", .light) == E.n(50))
        #expect(s.primitiveName(TokenSystem.blackRef) == "black")
        // After the fills: bg is black, the other fills stay.
        var both = DarkRules.allOff
        both.calmLargeFills = true
        both.pureBlackGround = true
        let b = Self.with(E.golden, both)
        #expect(Self.eff(b, "bg") == TokenSystem.blackRef && Self.eff(b, "surface").rampID == "neutral-fill")
        // Text on black, worst against the rest, still passes.
        #expect(s.enforced["text.primary"]![.dark]!.passes)
    }

    /// H14a: Match light contrast only raises. After the usual enforcement, a dark token below its light ratio moves
    /// along its own ramp, away from its ground, to the nearest step that reaches the light ratio, or else to the step
    /// with the highest ratio; one at or above the light ratio stays. A ratio is never lowered.
    @Test func matchLightContrastOnlyRaisesTowardTheLightRatio() throws {
        for (name, make) in Self.systems {
            let s = Self.only(.matchLightContrast, make())
            let effective = Dictionary(uniqueKeysWithValues: s.semantic.map { ($0.id, Self.eff(s, $0.id)) })
            var raised = 0
            for t in s.semantic {
                guard let target = t.target, let e = s.enforced[t.id]?[.dark], let ratio = e.ratio,
                      let light = s.enforced[t.id]?[.light]?.ratio else { continue }
                if t.pinned || t.userSetDark {
                    #expect(e.effective.step == s.settle(t, target: target, from: t.dark, effective: effective).step)
                    continue
                }
                let ramp = try #require(s.ramps.first { $0.id == e.effective.rampID })
                func w(_ step: Int) -> (ratio: Double, id: String, colour: OKLCH) {
                    s.worst(ramp.color(at: step), against: t.measuredAgainst, effective: effective)!
                }
                // Where the usual enforcement puts it, in the same surroundings.
                let base = s.settle(t, target: target, from: t.dark, effective: effective).step
                let baseRatio = w(base).ratio
                #expect(ratio >= baseRatio - 1e-12, "\(name) \(t.id) lowered")
                if baseRatio >= light {
                    #expect(e.effective.step == base, "\(name) \(t.id) moved though it reached the light ratio")
                    continue
                }
                let away = w(base).colour.L > ramp.color(at: base).L ? 1 : -1
                var steps = [Int](), k = base + away
                while ramp.stepIndices.contains(k) { steps.append(k); k += away }
                let expected = steps.first { w($0).ratio >= light }
                    ?? ([base] + steps).max { w($0).ratio < w($1).ratio }!
                #expect(e.effective.step == expected, "\(name) \(t.id)")
                if expected != base { raised += 1 }
            }
            // Fuji dawn's dark tokens all reach their light ratio or sit at their brightest step already.
            #expect(name != "golden" || raised > 0, "\(name)")
            // No failure is reported for missing the light ratio.
            #expect(s.notices.filter { $0.kind == .fails }.count
                    == Self.with(make(), .allOff).notices.filter { $0.kind == .fails }.count, "\(name)")
        }
    }

    @Test func matchLightContrastOnTheGoldenSystem() throws {
        let s = Self.only(.matchLightContrast, E.golden)
        let off = Self.with(E.golden, .allOff)
        for t in s.semantic {
            guard let r = s.enforced[t.id]?[.dark]?.ratio, let o = off.enforced[t.id]?[.dark]?.ratio else { continue }
            #expect(r >= o - 1e-12, "\(t.id)")
        }
        // Only border.strong is below its light ratio (3.05 against 3.81) and can rise: N 600 to N 500, 4.38. text.primary
        // (8.95 against 12.17) is already at N 50, its brightest step. Everything else keeps its enforced step.
        #expect(Self.eff(s, "border.strong") == E.n(500))
        #expect(String(format: "%.2f", s.enforced["border.strong"]![.dark]!.ratio!) == "4.38")
        for id in ["text.primary", "text.secondary", "text.muted", "text.inverse", "text.accent", "text.on-accent", "accent",
                   "accent.hover", "accent.pressed", "focus.ring"] {
            #expect(Self.eff(s, id) == Self.eff(off, id), "\(id)")
        }
    }

    /// White, rust and a blue; the accent ramp's 300 hand-set so dark that the accent family's dark defaults on it
    /// fail on its own ramp.
    static var twoRamps: TokenSystem {
        let s = F.build([F.white, F.rust, OKLCH(L: 0.62, C: 0.14, h: 250)])
        let ramp = s.ramps.first { $0.id == accentID(s) }!
        let c = ramp.color(at: 3)
        return try! s.setOverride(rampID: ramp.id, step: 3, OKLCH(L: 0.42, C: c.C, h: c.h))
    }

    static func accentID(_ s: TokenSystem) -> String { s.semantic.first { $0.id == "accent" }!.dark.rampID }

    static let accentFamily = ["accent", "accent.hover", "accent.pressed", "accent.subtle", "text.accent", "focus.ring"]

    @Test func keepAccentHueOffLetsTheFamilyUseAnyPaletteRamp() throws {
        let base = Self.twoRamps
        #expect(base.ramps.filter { $0.kind == .palette }.count == 2)
        let s = Self.only(.keepAccentHue, base)
        var off = DarkRules.allOff
        off.keepAccentHue = false
        let free = Self.with(base, off)
        let accentID = Self.accentID(base)
        let accentRamp = try #require(base.ramps.first { $0.id == accentID })
        let accentHue = accentRamp.color(at: accentRamp.referenceStep).h
        let effective = Dictionary(uniqueKeysWithValues: free.semantic.map { ($0.id, Self.eff(free, $0.id)) })
        var crossed = 0
        for id in Self.accentFamily {
            let t = try #require(free.semantic.first { $0.id == id })
            if t.pinned {
                #expect(Self.eff(free, id) == Self.eff(s, id))
                continue
            }
            let defaultL = try free.resolve(t.dark).L
            var best: (dL: Double, dh: Double, ref: StepRef)?
            for ramp in free.ramps where ramp.kind == .palette {
                for step in ramp.stepIndices {
                    let c = ramp.color(at: step)
                    if let target = t.target {
                        guard let w = free.worst(c, against: t.measuredAgainst, effective: effective), w.ratio >= target
                        else { continue }
                    }
                    let dL = abs(c.L - defaultL), dh = abs(Hue.difference(from: accentHue, to: c.h))
                    if best == nil || dL < best!.dL - 1e-12 || (abs(dL - best!.dL) <= 1e-12 && dh < best!.dh - 1e-12) {
                        best = (dL, dh, StepRef(rampID: ramp.id, step: step))
                    }
                }
            }
            let expected = try #require(best).ref
            #expect(Self.eff(free, id) == expected, "\(id)")
            if expected.rampID != accentID { crossed += 1 }
        }
        #expect(crossed > 0)
        // Specifically: text.accent's own 300 is too dark, so it takes the other palette ramp's 400 (5.72:1)
        // instead of climbing its own ramp to 200; the rest of the family stays.
        let other = try #require(base.ramps.first { $0.kind == .palette && $0.id != accentID })
        #expect(Self.eff(free, "text.accent") == StepRef(rampID: other.id, step: 4))
        #expect(String(format: "%.2f", free.enforced["text.accent"]![.dark]!.ratio!) == "5.72")
        #expect(Self.eff(s, "text.accent") == StepRef(rampID: accentID, step: 2))
        #expect(Self.eff(free, "accent.hover") == StepRef(rampID: accentID, step: 3))
        // On (the default): the family stays on the accent ramp.
        for id in Self.accentFamily { #expect(Self.eff(s, id).rampID == accentID, "\(id)") }
        // Never the neutral ramp.
        for id in Self.accentFamily { #expect(Self.eff(free, id).rampID != "neutral") }
    }

    // MARK: c) User-set dark refs and pinned tokens

    @Test func userSetAndPinnedTokensAreUntouched() throws {
        var everyOn = DarkRules.allOn
        everyOn.keepAccentHue = false
        for base in [E.golden, Self.twoRamps] {
            // Every dark ref user-set: the rules change nothing.
            var userSet = base
            for t in base.semantic { userSet = try userSet.repoint(tokenID: t.id, mode: .dark, to: t.dark) }
            #expect(Self.with(userSet, everyOn).enforced == Self.with(userSet, .allOff).enforced)
            // Every token pinned: the same.
            var pinned = base
            for t in base.semantic { pinned = try pinned.setPinned(tokenID: t.id, true) }
            #expect(Self.with(pinned, everyOn).enforced == Self.with(pinned, .allOff).enforced)
        }
        // One user-set bg: it stays where the designer put it while the rest follow the rules.
        let one = Self.with(try E.golden.repoint(tokenID: "bg", mode: .dark, to: E.n(900)), everyOn)
        #expect(Self.eff(one, "bg") == E.n(900) && Self.eff(one, "surface").rampID == "neutral-fill")
        // The pinned accent keeps its step with every rule on.
        #expect(Self.eff(Self.with(E.golden, everyOn), "accent") == E.a(400))
    }

    // MARK: d) Edits and rebuilds

    @Test func theRuleIsOneEditAndRebuildsKeepIt() throws {
        let s = F.build([F.white, F.rust])
        let edit = TokenEdit.setDarkRule(.pureBlackGround, true)
        let changed = try s.applying(edit)
        #expect(changed == s.setDarkRule(.pureBlackGround, true) && changed.darkRules.pureBlackGround)
        #expect(Self.eff(changed, "bg") == TokenSystem.blackRef)
        #expect(try JSONDecoder().decode(TokenEdit.self, from: JSONEncoder().encode(edit)) == edit)
        // Setting it back gives the system before, exactly.
        #expect(changed.setDarkRule(.pureBlackGround, false) == s)
        #expect(s.setDarkRule(.calmLargeFills, true) == s)
        // A rebuild keeps the rules.
        let p = F.palette([F.white, F.rust])
        let rebuilt = TokenSystem.rebuild(from: Self.with(changed, .allOn), palette: p, roles: Roles.automatic(for: p),
                                          naming: F.naming)
        #expect(rebuilt.darkRules == .allOn && Self.eff(rebuilt, "bg") == TokenSystem.blackRef)
    }

    // MARK: e) Exports

    @Test func everyFormatWritesFillRampsAndBlackAndTheAliasesResolve() throws {
        let s = Self.with(E.golden, .allOn)
        // CSS: every var() a semantic token uses is defined; fill ramps right after their ramp; black last.
        let css = try CSSExporter.export(s, context: Self.ctx, options: CSSOptions())
        let defined = Set(css.split(separator: "\n").compactMap { line -> String? in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("--color-"), let colon = t.firstIndex(of: ":") else { return nil }
            return String(t[..<colon])
        })
        for used in css.matches(of: /var\((--color-[a-z0-9-]+)\)/).map({ String($0.1) }) {
            #expect(defined.contains(used), "\(used)")
        }
        #expect(css.contains("  --color-black: #000000;") && css.contains("    --color-black: oklch(0.00% 0.0000 0.00);"))
        #expect(css.contains("--color-neutral-fill-900: #") && css.contains("--color-rust-fill-900: #"))
        #expect(css.contains("--color-bg: var(--color-black);") && css.contains("--color-surface: var(--color-neutral-fill-900);"))
        let hexBlock = css.components(separatedBy: "/* Primitives, OKLCH")[0]
        let order = ["--color-rust-950:", "--color-rust-fill-900:", "--color-neutral-50:", "--color-neutral-950:",
                     "--color-neutral-fill-800:", "--color-black:"].map { hexBlock.range(of: $0)!.lowerBound }
        #expect(order == order.sorted())
        // Light aliases never point at the derived primitives.
        let light = css.components(separatedBy: "/* Semantic, light */")[1].components(separatedBy: "}")[0]
        #expect(!light.contains("-fill-") && !light.contains("black"))

        // Tailwind: the same names in @theme.
        let tw = try TailwindExporter.export(s, context: Self.ctx, options: TailwindOptions())
        let theme = tw.components(separatedBy: "@theme {")[1].components(separatedBy: "}")[0]
        for used in Set(tw.matches(of: /var\((--color-[a-z0-9-]+)\)/).map({ String($0.1) })) {
            #expect(theme.contains("  \(used): "), "\(used)")
        }
        #expect(theme.contains("  --color-black: oklch(0.00% 0.0000 0.00);"))

        // DTCG: every alias resolves in primitives.tokens.json.
        let files = try DTCGExporter.export(s, context: Self.ctx, options: DTCGOptions())
        let primitives = try #require(try JSONSerialization.jsonObject(with: Data(files[0].contents.utf8)) as? [String: Any])
        let colour = try #require(primitives["color"] as? [String: Any])
        #expect((colour["black"] as? [String: Any])?["$value"] != nil)
        #expect((colour["neutral-fill"] as? [String: Any])?["900"] != nil)
        for file in files[1...] {
            for alias in file.contents.matches(of: /"\{color\.([a-z0-9-]+)(?:\.([0-9]+))?\}"/) {
                var node: Any? = colour[String(alias.1)]
                if let step = alias.2 { node = (node as? [String: Any])?[String(step)] }
                #expect((node as? [String: Any])?["$value"] != nil, "\(alias.0)")
            }
        }
        #expect(files[2].contents.contains("\"$value\": \"{color.black}\""))
        #expect(!files[1].contents.contains("fill") && !files[1].contents.contains("black"))

        // colors.md: the fill ramps and black as primitives, and the dark column names them.
        let md = try MarkdownExporter.export(s, context: Self.ctx, options: MarkdownOptions())
        #expect(md.contains("### neutral-fill\n") && md.contains("### rust-fill\n") && md.contains("### black\n"))
        #expect(md.contains("| bg | --color-bg | neutral.50 | black |"))
        #expect(md.contains("| surface | --color-surface | neutral.100 | neutral-fill.900 |"))

        // Only steps in use: a fill ramp is already only what dark uses.
        let inUse = try CSSExporter.export(s, context: Self.ctx, options: CSSOptions(onlyStepsInUse: true))
        #expect(inUse.contains("--color-neutral-fill-900: #") && inUse.contains("--color-black: #000000;"))
    }

    // MARK: Goldens with every rule on

    static let ruleCases: [(String, @Sendable () throws -> String)] = [
        ("css-rules-on.css", { try CSSExporter.export(with(E.golden, .allOn), context: ctx, options: CSSOptions()) }),
        ("tailwind-rules-on.css", { try TailwindExporter.export(with(E.golden, .allOn), context: ctx, options: TailwindOptions()) }),
        ("dtcg-rules-on-primitives.tokens.json", { try DTCGExporter.export(with(E.golden, .allOn), context: ctx, options: DTCGOptions())[0].contents }),
        ("dtcg-rules-on-dark.tokens.json", { try DTCGExporter.export(with(E.golden, .allOn), context: ctx, options: DTCGOptions())[2].contents }),
        ("colors-rules-on.md", { try MarkdownExporter.export(with(E.golden, .allOn), context: ctx, options: MarkdownOptions()) }),
    ]

    @Test func everyRuleOnGoldens() throws {
        let write = ProcessInfo.processInfo.environment["KOPPSA_WRITE_GOLDEN"] == "1"
        for (name, make) in Self.ruleCases {
            let out = try make()
            if write {
                try Data(out.utf8).write(to: ExportTests.sourceGolden.appendingPathComponent(name))
                continue
            }
            #expect(Data(out.utf8) == Data(try ExportTests.goldenText(name).utf8), "\(name)")
        }
    }
}

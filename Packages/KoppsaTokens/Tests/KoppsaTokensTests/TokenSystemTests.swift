import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaTokens

/// Shared fixtures: naming.json from the repository and small palettes.
enum TokenFixtures {
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static let naming: Naming = {
        let lib = repo.appendingPathComponent("library")
        return try! TopicData(vocabulary: Data(contentsOf: lib.appendingPathComponent("vocabulary.json")),
                              industries: Data(contentsOf: lib.appendingPathComponent("industries.json")),
                              naming: Data(contentsOf: lib.appendingPathComponent("naming.json"))).naming
    }()

    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

    static func palette(_ colors: [OKLCH]) -> Palette {
        let tones = colors.enumerated().map { Tone(id: id($0.offset + 1), color: $0.element, weight: 1 / Double(colors.count)) }
        return try! Palette(id: id(100), name: "test", tones: tones, source: .manual)
    }

    static func build(_ colors: [OKLCH]) -> TokenSystem {
        let p = palette(colors)
        return TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: naming)
    }

    static let rust = OKLCH(hex: "#B4532A")!
    static let white = OKLCH(hex: "#FFFFFF")!
    /// Doc 05 defines no full example palette (3.4 gives only the accent tone and the neutral ramp's hue and peak), so
    /// the tests use the minimal palette that puts #B4532A on the accent role: #B4532A and #FFFFFF.
    static let example = [rust, white]
}

@Suite struct TokenSystemTests {
    typealias F = TokenFixtures

    static let rustTable = ["#fff4f0", "#fee7de", "#fdd0bf", "#f7b49a", "#e39678", "#cc7452", "#b4532a", "#913f1a",
                            "#702b0b", "#4f1a03", "#371001"]
    static let rustPrinted = ["97.50 0.0122 41.94", "94.41 0.0281 41.94", "89.25 0.0564 41.94", "82.55 0.0859 41.94",
                              "74.30 0.1031 41.94", "65.02 0.1203 41.94", "55.74 0.1375 41.94", "47.08 0.1220 41.94",
                              "38.42 0.1066 41.94", "29.75 0.0854 41.94", "23.50 0.0674 41.94"]
    static let neutralTable = ["#f9f6f4", "#f0ece9", "#e1dbd8", "#ccc6c2", "#b4aca8", "#98908c", "#7d7672", "#625c59",
                               "#484442", "#302d2b", "#201d1c"]
    static let neutralPrinted = ["97.50 0.0046 50.00", "94.50 0.0060 50.00", "89.50 0.0074 50.00", "83.00 0.0087 50.00",
                                 "75.00 0.0101 50.00", "66.00 0.0115 50.00", "57.00 0.0101 50.00", "48.00 0.0087 50.00",
                                 "39.00 0.0074 50.00", "30.00 0.0060 50.00", "23.50 0.0046 50.00"]

    static func printed(_ c: OKLCH) -> String { String(format: "%.2f %.4f %.2f", c.L * 100, c.C, c.h) }
    static func hex(_ c: OKLCH) -> String { c.hex.lowercased() }

    static func allColours(_ s: TokenSystem) throws -> [OKLCH] {
        try s.semantic.flatMap { t in try Mode.allCases.map { try s.resolve(tokenID: t.id, mode: $0) } }
    }

    // MARK: a) Golden ramps

    @Test func goldenRamps() throws {
        let s = F.build(F.example)
        #expect(s.ramps.map(\.id) == ["ramp-1", "neutral"])
        let rust = s.ramps[0]
        #expect(rust.base == .anchor(step: 6) && rust.anchors.keys.sorted() == [6])
        #expect(rust.steps.map(Self.hex) == Self.rustTable)
        #expect(rust.steps.map(Self.printed) == Self.rustPrinted)
        #expect(rust.steps[6] == F.rust)
        #expect(try s.resolve(tokenID: "accent", mode: .light).hex.lowercased() == "#b4532a")

        // The doc 02 11.6 neutral ramp at hue 50 and peak 0.0115, as the build makes it without near-neutrals.
        let neutral = Ramp(id: "neutral", name: "neutral", kind: .neutral, anchors: [:], base: .neutral(hue: 50, peakChroma: 0.0115))
        #expect(neutral.steps.map(Self.hex) == Self.neutralTable)
        #expect(neutral.steps.map(Self.printed) == Self.neutralPrinted)
        for (k, c) in rust.steps.enumerated() { print("rust \(RampSteps.eleven.names[k]): \(Self.printed(c)) \(Self.hex(c))") }
    }

    // MARK: b) Merging

    @Test func merging() {
        let a = OKLCH(L: 0.55, C: 0.12, h: 40)
        let near = OKLCH(L: 0.75, C: 0.09, h: 50)    // 10° and 0.03 away
        let far = OKLCH(L: 0.75, C: 0.09, h: 60)     // 20° away
        let shared = F.build([F.white, a, near])
        let palette = shared.ramps.filter { $0.kind == .palette }
        #expect(palette.count == 1)
        #expect(palette[0].anchors.keys.sorted() == [4, 6])
        #expect(palette[0].steps[6] == a && palette[0].steps[4] == near)

        let two = F.build([F.white, a, far]).ramps.filter { $0.kind == .palette }
        #expect(two.map(\.id) == ["ramp-1", "ramp-2"])
        #expect(two[0].steps[6] == a && two[1].steps[4] == far)

        // Ramp order follows the first anchor's tone order.
        let swapped = F.build([F.white, far, a]).ramps.filter { $0.kind == .palette }
        #expect(swapped[0].anchors.values.first?.color == far && swapped[1].anchors.values.first?.color == a)
        // Same step: never shared, even when hue and chroma are close.
        let sameStep = F.build([F.white, a, OKLCH(L: 0.56, C: 0.11, h: 45)]).ramps.filter { $0.kind == .palette }
        #expect(sameStep.count == 2)
        for s in [shared, F.build([F.white, a, far])] { #expect(s.ramps.allSatisfy { $0.steps.count == 11 }) }
    }

    // MARK: c) Neutral ramp

    @Test func neutralAnchor() throws {
        let bg = OKLCH(L: 0.97, C: 0.01, h: 60)
        let dark = OKLCH(L: 0.22, C: 0.012, h: 65)       // joins: 5° and 0.002 away, its own step
        let stray = OKLCH(L: 0.50, C: 0.02, h: 200)      // dropped: 140° away
        let s = F.build([F.rust, bg, dark, stray])
        let n = s.ramps.last!
        #expect(n.id == "neutral" && n.kind == .neutral && n.name == "neutral")
        #expect(n.base == .anchor(step: 0))
        #expect(n.anchors.keys.sorted() == [0, 10])
        #expect(n.steps[0] == bg && n.steps[10] == dark)
        #expect(try s.resolve(tokenID: "bg", mode: .light) == bg)
        #expect(!n.anchors.values.contains { $0.color == stray })
        #expect(s.ramps.filter { $0.kind == .palette }.count == 1)

        // The background anchors the neutral ramp even when another near-neutral tone comes first.
        let first = F.build([F.rust, dark, bg]).ramps.last!
        #expect(first.base == .anchor(step: 0) && first.steps[0] == bg)

        // Without near-neutral tones: doc 02 11.6.
        let chromatic = [F.rust, OKLCH(L: 0.90, C: 0.06, h: 90), OKLCH(L: 0.30, C: 0.08, h: 250)]
        let p = F.palette(chromatic)
        let plain = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming).ramps.last!
        #expect(plain.anchors.isEmpty)
        #expect(plain.steps == RampBuilder.neutral(for: p).map(\.color))
        #expect(plain.steps.count == 11)
    }

    // MARK: d) Names

    @Test func names() throws {
        let s = F.build(F.example)
        #expect(s.ramps[0].name == TokenSystem.hueName(of: F.rust, naming: F.naming))
        #expect(s.ramps[1].name == "neutral")
        print("example ramp name: \(s.ramps[0].name)")

        // Three deep rust tones on the same step: separate ramps, named rust, deep-rust, rust-2.
        let deep = [OKLCH(L: 0.36, C: 0.05, h: 40), OKLCH(L: 0.36, C: 0.06, h: 45), OKLCH(L: 0.36, C: 0.07, h: 50)]
        let clash = F.build([F.white] + deep).ramps
        #expect(clash.map(\.name) == ["rust", "deep-rust", "rust-2", "neutral"])
        #expect(clash.map(\.id) == ["ramp-1", "ramp-2", "ramp-3", "neutral"])

        // A space in a name becomes a hyphen.
        #expect(!TokenSystem.hueName(of: OKLCH(L: 0.6, C: 0.06, h: 5), naming: F.naming).contains(" "))

        #expect(throws: TokenError.neutralRename) { try s.rename(rampID: "neutral", to: "grey") }
        #expect(throws: TokenError.unknownRamp("ramp-9")) { try s.rename(rampID: "ramp-9", to: "grey") }
    }

    // MARK: e) Renaming

    @Test func renaming() throws {
        let s = F.build([F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250)])
        let before = try Self.allColours(s)
        let renamed = try s.rename(rampID: "ramp-1", to: "rust")
        #expect(renamed.ramps[0].name == "rust" && renamed.ramps[0].id == "ramp-1")
        #expect(try Self.allColours(renamed) == before)
        #expect(renamed.semantic == s.semantic)

        let cases: [(String, TokenError)] = [
            ("accent", .reservedName("accent")),
            ("Rust", .invalidName("Rust", reason: "use only lowercase letters, digits and hyphens")),
            ("r", .invalidName("r", reason: "use 2 to 24 characters")),
            ("rust-", .invalidName("rust-", reason: "don’t end with a hyphen")),
            ("a--b", .invalidName("a--b", reason: "use single hyphens only")),
            ("rust", .duplicateName("rust")),
        ]
        for (name, error) in cases {
            do {
                _ = try renamed.rename(rampID: "ramp-2", to: name)
                Issue.record("\(name) accepted")
            } catch let e as TokenError {
                #expect(e == error, "\(name)")
                #expect(!e.message.isEmpty)
                print("rename to \(name): \(e.message)")
            }
        }
        #expect(throws: TokenError.invalidName("2tone", reason: "start with a letter")) { try s.rename(rampID: "ramp-1", to: "2tone") }
        #expect(throws: TokenError.invalidName(String(repeating: "a", count: 25), reason: "use 2 to 24 characters")) {
            try s.rename(rampID: "ramp-1", to: String(repeating: "a", count: 25))
        }
        // Keeping its own name is fine.
        #expect(try renamed.rename(rampID: "ramp-1", to: "rust") == renamed)
    }

    // MARK: f) The v1 semantic tokens

    @Test func defaultTokens() throws {
        let s = F.build(F.example)
        typealias Row = (String, String, Int, String, Int, Double?, [String])
        let table: [Row] = [
            ("bg", "N", 50, "N", 950, nil, []),
            ("surface", "N", 100, "N", 900, nil, []),
            ("surface.strong", "N", 200, "N", 800, nil, []),
            ("border", "N", 200, "N", 800, nil, []),
            ("border.strong", "N", 500, "N", 600, 3.0, ["bg", "surface"]),
            ("text.primary", "N", 950, "N", 50, 7.0, ["bg", "surface", "surface.strong"]),
            ("text.secondary", "N", 700, "N", 300, 4.5, ["bg", "surface", "surface.strong"]),
            ("text.muted", "N", 600, "N", 400, 4.5, ["bg", "surface"]),
            ("text.inverse", "N", 50, "N", 950, 4.5, ["text.primary"]),
            ("text.accent", "A", 700, "A", 300, 4.5, ["bg", "surface"]),
            ("text.on-accent", "N", 50, "N", 950, 4.5, ["accent"]),
            ("accent", "A", 600, "A", 400, 3.0, ["bg", "surface"]),
            ("accent.hover", "A", 700, "A", 300, 3.0, ["bg"]),
            ("accent.pressed", "A", 800, "A", 200, 3.0, ["bg"]),
            ("accent.subtle", "A", 100, "A", 900, nil, []),
            ("focus.ring", "A", 500, "A", 400, 3.0, ["bg", "surface"]),
        ]
        let ramp = ["N": "neutral", "A": "ramp-1"]
        #expect(s.semantic.count == 16)
        for (token, row) in zip(s.semantic, table) {
            let expected = SemanticToken(id: row.0, name: row.0,
                                         light: StepRef(rampID: ramp[row.1]!, step: RampSteps.eleven.names.firstIndex(of: row.2)!),
                                         dark: StepRef(rampID: ramp[row.3]!, step: RampSteps.eleven.names.firstIndex(of: row.4)!),
                                         target: row.5, measuredAgainst: row.6, pinned: row.0 == "accent")
            #expect(token == expected, "\(row.0)")
        }
        // Build-time notices only (enforcement notices are tested in EnforcementTests).
        #expect(s.notices.filter { $0.kind == .accentOnNeutral }.isEmpty)

        // Accent tone near-neutral: A is the neutral ramp, with a notice.
        let grey = F.build([F.white, OKLCH(L: 0.2, C: 0.01, h: 60), OKLCH(L: 0.6, C: 0.02, h: 70)])
        #expect(grey.ramps.map(\.id) == ["neutral"])
        #expect(grey.semantic.first { $0.id == "accent" }!.light == StepRef(rampID: "neutral", step: 6))
        #expect(grey.notices.filter { $0.kind == .accentOnNeutral } == [Notice(kind: .accentOnNeutral, message: "accent sits on the neutral ramp")])
    }

    // MARK: g) Editing

    @Test func editing() throws {
        let s = F.build([F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250)])

        // Re-point, per mode.
        let moved = try s.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 7))
        #expect(moved.semantic.first { $0.id == "text.muted" }!.light == StepRef(rampID: "neutral", step: 7))
        #expect(moved.semantic.first { $0.id == "text.muted" }!.dark == StepRef(rampID: "neutral", step: 4))
        #expect(try moved.resolve(tokenID: "text.muted", mode: .light) == s.ramps.last!.steps[7])
        #expect(throws: TokenError.stepOutOfRange(11)) { try s.repoint(tokenID: "bg", mode: .light, to: StepRef(rampID: "neutral", step: 11)) }
        #expect(throws: TokenError.unknownRamp("x")) { try s.repoint(tokenID: "bg", mode: .dark, to: StepRef(rampID: "x", step: 0)) }
        #expect(throws: TokenError.unknownToken("nope")) { try s.repoint(tokenID: "nope", mode: .dark, to: StepRef(rampID: "neutral", step: 0)) }

        // Pin.
        let pinned = try s.setPinned(tokenID: "accent", true)
        #expect(pinned.semantic.first { $0.id == "accent" }!.pinned)
        #expect(try !pinned.setPinned(tokenID: "accent", false).semantic.first { $0.id == "accent" }!.pinned)

        // Rename a token: ID kept, dots allowed.
        let renamed = try s.renameToken(tokenID: "text.muted", to: "text.quiet")
        #expect(renamed.semantic.first { $0.id == "text.muted" }!.name == "text.quiet")
        #expect(try renamed.resolve(tokenID: "text.muted", mode: .dark) == s.resolve(tokenID: "text.muted", mode: .dark))
        #expect(throws: TokenError.duplicateName("text.primary")) { try s.renameToken(tokenID: "text.muted", to: "text.primary") }
        #expect(throws: TokenError.invalidName("text..muted", reason: "a dot needs a name part on both sides")) {
            try s.renameToken(tokenID: "text.muted", to: "text..muted")
        }
        #expect(throws: TokenError.invalidName("text.", reason: "a dot needs a name part on both sides")) {
            try s.renameToken(tokenID: "text.muted", to: "text.")
        }
        #expect(throws: TokenError.invalidName("Text.muted", reason: "use only lowercase letters, digits and hyphens")) {
            try s.renameToken(tokenID: "text.muted", to: "Text.muted")
        }
        let long = "a." + String(repeating: "b", count: 47)
        #expect(throws: TokenError.invalidName(long, reason: "use 2 to 48 characters")) { try s.renameToken(tokenID: "bg", to: long) }
        #expect(try s.renameToken(tokenID: "bg", to: "page.bg-2").semantic[0].name == "page.bg-2")

        // Add custom tokens.
        let one = try s.addToken(name: "chart.line", light: StepRef(rampID: "ramp-2", step: 6),
                                 dark: StepRef(rampID: "ramp-2", step: 3), target: 3.0, measuredAgainst: ["bg"])
        let two = try one.addToken(name: "chart.fill", light: StepRef(rampID: "ramp-2", step: 1),
                                   dark: StepRef(rampID: "ramp-2", step: 9), target: nil, measuredAgainst: ["custom-1"])
        #expect(two.semantic.suffix(2).map(\.id) == ["custom-1", "custom-2"])
        #expect(two.semantic.last!.measuredAgainst == ["custom-1"])
        #expect(try two.resolve(tokenID: "custom-1", mode: .light) == s.ramps[1].steps[6])
        #expect(throws: TokenError.unknownMeasuredAgainst("ghost")) {
            try s.addToken(name: "chart.x", light: StepRef(rampID: "neutral", step: 0), dark: StepRef(rampID: "neutral", step: 0),
                           target: nil, measuredAgainst: ["ghost"])
        }
        #expect(throws: TokenError.duplicateName("chart.line")) {
            try one.addToken(name: "chart.line", light: StepRef(rampID: "neutral", step: 0), dark: StepRef(rampID: "neutral", step: 0),
                             target: nil, measuredAgainst: [])
        }
        #expect(throws: TokenError.stepOutOfRange(-1)) {
            try s.addToken(name: "chart.y", light: StepRef(rampID: "neutral", step: -1), dark: StepRef(rampID: "neutral", step: 0),
                           target: nil, measuredAgainst: [])
        }

        // Resolve a step reference directly.
        #expect(try s.resolve(StepRef(rampID: "ramp-1", step: 6)) == F.rust)
        #expect(throws: TokenError.unknownRamp("x")) { try s.resolve(StepRef(rampID: "x", step: 0)) }

        // Override a step: it wins, it anchors the recomputed ramp, and clearing restores the computed ramp.
        let edit = OKLCH(L: 0.80, C: 0.09, h: 41.94)
        let over = try s.setOverride(rampID: "ramp-1", step: 3, edit)
        #expect(over.ramps[0].overrides == [3: edit])
        #expect(try over.resolve(StepRef(rampID: "ramp-1", step: 3)) == edit)
        #expect(over.ramps[0].steps == RampBuilder.palette(base: F.rust, overrides: [300: edit]).map(\.color))
        #expect(over.ramps[0].steps[6] == F.rust)
        #expect(over.ramps[0].steps[2] != s.ramps[0].steps[2])
        let cleared = try over.clearOverride(rampID: "ramp-1", step: 3)
        #expect(cleared == s)
        #expect(throws: TokenError.noOverride(rampID: "ramp-1", step: 3)) { try s.clearOverride(rampID: "ramp-1", step: 3) }
        #expect(throws: TokenError.stepOutOfRange(11)) { try s.setOverride(rampID: "ramp-1", step: 11, edit) }

        // An override that breaks the lightness order is clamped, and the stored override is the clamped step.
        let clamped = try s.setOverride(rampID: "ramp-1", step: 5, OKLCH(L: 0.50, C: 0.10, h: 41.94))
        #expect(abs(clamped.ramps[0].overrides[5]!.L - (F.rust.L + 0.015)) < 1e-9)
        #expect(try clamped.resolve(StepRef(rampID: "ramp-1", step: 5)) == clamped.ramps[0].steps[5])

        // Overriding a step of the 11.6 neutral ramp, then clearing it, gives the plain ramp back.
        let p = F.palette([F.rust, OKLCH(L: 0.90, C: 0.06, h: 90)])
        let plain = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        let nEdit = try plain.setOverride(rampID: "neutral", step: 2, OKLCH(L: 0.88, C: 0.01, h: 90))
        #expect(nEdit.ramps.last!.steps[2] == OKLCH(L: 0.88, C: 0.01, h: 90))
        for (a, b) in zip(nEdit.ramps.last!.steps, nEdit.ramps.last!.steps.dropFirst()) { #expect(a.L - b.L >= 0.015 - 1e-12) }
        #expect(try nEdit.clearOverride(rampID: "neutral", step: 2) == plain)
    }

    // MARK: h) Determinism

    @Test func determinism() throws {
        let colours = [F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250), OKLCH(L: 0.2, C: 0.01, h: 60)]
        let a = try F.build(colours).setOverride(rampID: "ramp-2", step: 2, OKLCH(L: 0.85, C: 0.05, h: 250))
        let b = try F.build(colours).setOverride(rampID: "ramp-2", step: 2, OKLCH(L: 0.85, C: 0.05, h: 250))
        #expect(a == b)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytesA = try encoder.encode(a), bytesB = try encoder.encode(b)
        #expect(bytesA == bytesB)
        #expect(try JSONDecoder().decode(TokenSystem.self, from: bytesA) == a)
        let plist = PropertyListEncoder()
        plist.outputFormat = .binary
        #expect(try plist.encode(a) == plist.encode(b))
    }
}

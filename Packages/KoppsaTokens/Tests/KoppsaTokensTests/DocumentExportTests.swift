import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// Design Tokens JSON (doc 05, 8.3) and colors.md (doc 05, 8.4) against golden files. KOPPSA_WRITE_GOLDEN=1 writes
/// the golden files instead of comparing.
@Suite struct DocumentExportTests {
    typealias X = ExportTests
    static var golden: TokenSystem { ExportTests.golden }
    static let fujiContext = ExportContext(appVersion: "1.0", paletteName: "Fuji dawn", date: "2026-12-20")

    static func dtcg(_ s: TokenSystem = golden, legacy: Bool = false) throws -> [ExportFile] {
        try DTCGExporter.export(s, context: X.context, options: DTCGOptions(legacyHex: legacy))
    }

    static let cases: [(String, @Sendable () throws -> String)] = [
        ("dtcg-primitives.tokens.json", { try dtcg()[0].contents }),
        ("dtcg-light.tokens.json", { try dtcg()[1].contents }),
        ("dtcg-dark.tokens.json", { try dtcg()[2].contents }),
        ("dtcg-legacy-light.tokens.json", { try dtcg(legacy: true)[1].contents }),
        ("colors-default.md", { try MarkdownExporter.export(golden, context: X.context, options: MarkdownOptions()) }),
        ("colors-attribute.md", {
            try MarkdownExporter.export(golden, context: X.context, options: MarkdownOptions(css: CSSOptions(darkSwitch: .attribute)))
        }),
        ("colors-fuji.md", { try MarkdownExporter.export(EnforcementTests.fujiAutoNamed, context: fujiContext, options: MarkdownOptions()) }),
    ]

    // MARK: a) Golden files (the de_DE run is in ExportTests.germanLocaleGivesTheSameBytes)

    @Test func goldenFiles() throws {
        let write = ProcessInfo.processInfo.environment["KOPPSA_WRITE_GOLDEN"] == "1"
        for (name, make) in Self.cases {
            let out = try make()
            if write {
                try Data(out.utf8).write(to: X.sourceGolden.appendingPathComponent(name))
                print("wrote \(name)")
                continue
            }
            #expect(Data(out.utf8) == Data(try X.goldenText(name).utf8), "\(name)")
        }
        #expect(try Self.dtcg().map(\.name) == ["primitives.tokens.json", "light.tokens.json", "dark.tokens.json"])
        // Legacy hex changes the primitives only; aliases are the same.
        let legacy = try Self.dtcg(legacy: true)
        #expect(legacy[0].contents.contains("\"$value\": \"#b4532a\""))
        #expect(!legacy[0].contents.contains("colorSpace"))
        let plain = try Self.dtcg()
        #expect(legacy[1] == plain[1] && legacy[2] == plain[2])
    }

    // MARK: b) Aliases and values

    static func json(_ text: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    /// Every token (an object with $value) by its dotted path.
    static func tokens(_ object: [String: Any], path: [String] = []) -> [String: [String: Any]] {
        var out = [String: [String: Any]]()
        if object["$value"] != nil { out[path.joined(separator: ".")] = object }
        for (k, v) in object where !k.hasPrefix("$") || k == "$root" {
            if let child = v as? [String: Any] { out.merge(tokens(child, path: path + [k])) { a, _ in a } }
        }
        return out
    }

    @Test func aliasesResolveAndValuesAreInRange() throws {
        let files = try Self.dtcg()
        let primitives = Self.tokens(try Self.json(files[0].contents))
        // 22 ramp steps, plus the fill ramps the dark large fills use (doc 05 4.3): neutral-fill 800, 900, 950 and
        // rust-fill 900.
        #expect(primitives.count == 26)
        for (path, token) in primitives {
            let value = try #require(token["$value"] as? [String: Any])
            #expect(value["colorSpace"] as? String == "oklch")
            let c = try #require(value["components"] as? [Double])
            #expect(c.count == 3 && (0...1).contains(c[0]) && c[1] >= 0 && (0..<360).contains(c[2]), "\(path)")
            let hex = try #require(value["hex"] as? String)
            #expect(hex.range(of: "^#[0-9a-f]{6}$", options: .regularExpression) != nil, "\(path)")
        }
        for file in files.dropFirst() {
            let semantic = Self.tokens(try Self.json(file.contents))
            #expect(semantic.count == 16)
            for (path, token) in semantic {
                let alias = try #require(token["$value"] as? String)
                #expect(alias.hasPrefix("{") && alias.hasSuffix("}"))
                #expect(primitives[String(alias.dropFirst().dropLast())] != nil, "\(file.name) \(path): \(alias)")
            }
        }
    }

    // MARK: c) Parsing and key order

    /// Positions of the keys in the raw text, in the order they appear.
    static func position(_ text: String, _ needle: String) -> Int {
        text.range(of: needle).map { text.distance(from: text.startIndex, to: $0.lowerBound) } ?? -1
    }

    @Test func parsesAndKeepsKeyOrder() throws {
        let files = try Self.dtcg() + [try Self.dtcg(legacy: true)[0]]
        for file in files {
            let object = try Self.json(file.contents)
            #expect(object["$schema"] as? String == "https://www.designtokens.org/schemas/2025.10/format.json")
            #expect(object["$description"] as? String == "Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20.")
            let t = file.contents
            let order = ["\"$schema\"", "\"$description\"", "\"color\"", "\"$type\": \"color\""].map { Self.position(t, $0) }
            #expect(order.allSatisfy { $0 >= 0 } && order == order.sorted(), "\(file.name)")
            #expect(t.hasPrefix("{\n  \"$schema\": "))
            #expect(t.hasSuffix("}\n") && !t.contains("\r") && !t.contains("\t"))
            // $value before $extensions in every token that has both.
            for line in t.split(separator: "\n") where line.contains("$extensions") { #expect(!line.contains("$value")) }
        }
        let primitives = files[0].contents
        #expect(Self.position(primitives, "\"rust\"") < Self.position(primitives, "\"neutral\""))
        #expect(Self.position(primitives, "\"50\"") < Self.position(primitives, "\"100\""))
        #expect(primitives.contains("\"$value\": { \"colorSpace\": \"oklch\", \"components\": [0.5574, 0.1375, 41.94], \"hex\": \"#b4532a\" }"))
        #expect(primitives.contains("\"components\": [0.9750, 0.0046, 50.00]"))
        // Groups in token-table order.
        let light = files[1].contents
        let groups = ["\"bg\"", "\"surface\"", "\"border\"", "\"text\"", "\"accent\"", "\"focus\""].map { Self.position(light, $0) }
        #expect(groups == groups.sorted())

        // Escaping.
        let odd = ExportContext(appVersion: "1.0", paletteName: "Say \"hi\" \\ tab\there\nnext\u{01}", date: "2026-12-20")
        for file in try DTCGExporter.export(Self.golden, context: odd, options: DTCGOptions()) {
            let object = try Self.json(file.contents)
            #expect(object["$description"] as? String == "Generated by Koppsa 1.0. Palette: \(odd.paletteName). 2026-12-20.")
        }
        #expect(DTCGExporter.string("a\"b\\c\u{1f}") == "\"a\\\"b\\\\c\\u001f\"")
    }

    // MARK: d) Group roots

    @Test func groupRoots() throws {
        for file in try Self.dtcg().dropFirst() {
            let color = try #require(try Self.json(file.contents)["color"] as? [String: Any])
            for (group, children) in [("accent", ["hover", "pressed", "subtle"]), ("surface", ["strong"]), ("border", ["strong"])] {
                let g = try #require(color[group] as? [String: Any], "\(group)")
                let root = try #require(g["$root"] as? [String: Any], "\(group).$root")
                #expect(root["$value"] is String)
                #expect(g["$value"] == nil)
                for c in children { #expect((g[c] as? [String: Any])?["$value"] is String, "\(group).\(c)") }
            }
            #expect(file.contents.contains("    \"accent\": {\n      \"$root\": {"))
        }
    }

    // MARK: e) Extensions

    @Test func extensions() throws {
        let light = Self.tokens(try #require(try Self.json(try Self.dtcg()[1].contents)["color"] as? [String: Any]))
        func ext(_ path: String) -> [String: Any]? {
            (light[path]?["$extensions"] as? [String: Any])?["app.koppsa"] as? [String: Any]
        }
        let muted = try #require(ext("text.muted"))
        #expect(muted["contrastTarget"] as? Double == 4.5 && muted["moved"] as? String == "from neutral.600" && muted["pinned"] == nil)
        let accent = try #require(ext("accent.$root"))
        #expect(accent["pinned"] as? Bool == true && accent["contrastTarget"] as? Double == 3.0 && accent["moved"] == nil)
        for path in ["bg", "surface.$root", "surface.strong", "border.$root", "accent.subtle"] {
            #expect(light[path]?["$extensions"] == nil, "\(path)")
        }
        let raw = try Self.dtcg()[1].contents
        #expect(raw.contains("\"$extensions\": { \"app.koppsa\": { \"contrastTarget\": 4.5, \"moved\": \"from neutral.600\" } }"))
        #expect(raw.contains("\"$extensions\": { \"app.koppsa\": { \"contrastTarget\": 3.0, \"pinned\": true } }"))
        // Dark mode: nothing moved.
        #expect(!(try Self.dtcg()[2].contents).contains("\"moved\""))
    }

    // MARK: f) Markdown

    @Test func markdown() throws {
        let md = try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions())
        let notices = try #require(md.components(separatedBy: "## Notices\n\n").last)
        #expect(notices.contains("- text.muted moved from N 600 to N 700 in light to reach 4.5:1\n"))
        #expect(notices.contains("- text.muted now shares N 700 with text.secondary\n"))
        #expect(md.contains("| text.muted | --color-text-muted | neutral.700 | neutral.400 | 5.57 on surface / 6.12 on surface |"))
        #expect(md.contains("| bg | --color-bg | neutral.50 | neutral-fill.950 | |"))
        #expect(md.contains("6. Dark mode switches with the data-theme=\"dark\" attribute or the system setting. Never hard-code dark colours."))
        let attribute = try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions(css: CSSOptions(darkSwitch: .attribute)))
        #expect(attribute.contains("6. Dark mode switches with the data-theme=\"dark\" attribute. Never hard-code dark colours."))
        let system = try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions(css: CSSOptions(darkSwitch: .system)))
        #expect(system.contains("6. Dark mode follows the system setting. Never hard-code dark colours."))
        let prefixed = try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions(css: CSSOptions(prefix: "kp")))
        #expect(prefixed.contains("| bg | --kp-color-bg |"))

        let sentence = " Never use accent as a text colour on bg; use fg-accent."
        #expect(!md.contains(sentence))
        let fuji = try MarkdownExporter.export(EnforcementTests.fuji, context: Self.fujiContext, options: MarkdownOptions())
        #expect(fuji.contains("4. Accent is for primary actions, links (fg-accent) and the focus ring. Never use it for large backgrounds." + sentence + "\n"))
        #expect(fuji.contains("- text.on-accent fails 4.5 against accent in light: best 3.55 at N 50\n"))

        #expect(MarkdownExporter.cell("a|b") == "a\\|b")
        #expect(MarkdownExporter.row(["a|b", "", "c"]) == "| a\\|b | | c |")
        #expect(throws: TokenError.invalidPrefix("Kp")) {
            try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions(css: CSSOptions(prefix: "Kp")))
        }
        // No notices: no section.
        let quiet = try Self.golden.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 7))
            .repoint(tokenID: "border.strong", mode: .light, to: StepRef(rampID: "neutral", step: 6))
            .repoint(tokenID: "focus.ring", mode: .light, to: StepRef(rampID: "ramp-1", step: 6))
        #expect(quiet.notices.isEmpty)
        #expect(!(try MarkdownExporter.export(quiet, context: X.context, options: MarkdownOptions())).contains("## Notices"))
    }

    // MARK: g) Renaming

    @Test func renaming() throws {
        let renamed = try Self.golden.rename(rampID: "ramp-1", to: "clay")
        let before = try Self.dtcg().map(\.contents) + [try MarkdownExporter.export(Self.golden, context: X.context, options: MarkdownOptions())]
        let after = try Self.dtcg(renamed).map(\.contents) + [try MarkdownExporter.export(renamed, context: X.context, options: MarkdownOptions())]
        for (old, new) in zip(before, after) {
            #expect(old.contains("rust"))
            #expect(new == old.replacingOccurrences(of: "rust", with: "clay"))
        }
        #expect(after[1].contains("\"moved\": \"from clay.500\"") && after[0].contains("\"clay\": {"))
        #expect(after[3].contains("### clay") && after[3].contains("| accent | --color-accent | clay.600 | clay.400 |"))
    }
}

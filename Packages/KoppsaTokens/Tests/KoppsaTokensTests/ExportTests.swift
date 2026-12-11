import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// CSS and Tailwind v4 exports (doc 05, 8.1 and 8.2) against golden files in Golden/. Run with
/// KOPPSA_WRITE_GOLDEN=1 to write the golden files from the current output instead of comparing.
@Suite struct ExportTests {
    static let context = ExportContext(appVersion: "1.0", paletteName: "Roasted dusk", date: "2026-12-20")

    /// The golden system of F1b test a.
    static var golden: TokenSystem { EnforcementTests.golden }

    /// The golden system with rust 300 hand-set outside sRGB (inside Display P3).
    static var wide: TokenSystem {
        let base = golden
        var ramps = base.ramps
        ramps[0] = Ramp(id: "ramp-1", name: "rust", kind: .palette, anchors: ramps[0].anchors,
                        overrides: [3: OKLCH(L: 0.8255, C: 0.115, h: 41.94)], base: .anchor(step: 6))
        return TokenSystem(ramps: ramps, semantic: base.semantic)
    }

    static let cases: [(String, @Sendable () throws -> String)] = [
        ("css-default.css", { try CSSExporter.export(golden, context: context, options: CSSOptions()) }),
        ("css-attribute.css", { try CSSExporter.export(golden, context: context, options: CSSOptions(darkSwitch: .attribute)) }),
        ("css-system.css", { try CSSExporter.export(golden, context: context, options: CSSOptions(darkSwitch: .system)) }),
        ("css-prefix-inuse-p3.css", {
            try CSSExporter.export(wide, context: context, options: CSSOptions(prefix: "kp", onlyStepsInUse: true, p3Block: true))
        }),
        ("tailwind-default.css", { try TailwindExporter.export(golden, context: context, options: TailwindOptions()) }),
        ("tailwind-attribute.css", { try TailwindExporter.export(golden, context: context, options: TailwindOptions(darkSwitch: .attribute)) }),
        ("tailwind-replace.css", { try TailwindExporter.export(golden, context: context, options: TailwindOptions(replaceDefaultColors: true)) }),
    ]

    static let sourceGolden = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden")

    static func goldenText(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Golden"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: a) Golden files

    @Test func goldenFiles() throws {
        let write = ProcessInfo.processInfo.environment["KOPPSA_WRITE_GOLDEN"] == "1"
        for (name, make) in Self.cases {
            let out = try make()
            if write {
                try Data(out.utf8).write(to: Self.sourceGolden.appendingPathComponent(name))
                print("wrote \(name)")
                continue
            }
            #expect(Data(out.utf8) == Data(try Self.goldenText(name).utf8), "\(name)")
        }
    }

    // MARK: b) Locale

    @Test func germanLocaleGivesTheSameBytes() throws {
        let all = Self.cases + DocumentExportTests.cases
        let before = try all.map { try $0.1() }
        let saved = String(cString: setlocale(LC_ALL, nil))
        let savedLang = ProcessInfo.processInfo.environment["LANG"]
        let defaults = UserDefaults.standard
        let savedAppleLocale = defaults.object(forKey: "AppleLocale"), savedLanguages = defaults.object(forKey: "AppleLanguages")
        defer {
            setlocale(LC_ALL, saved)
            if let savedLang { setenv("LANG", savedLang, 1) } else { unsetenv("LANG") }
            defaults.set(savedAppleLocale, forKey: "AppleLocale")
            defaults.set(savedLanguages, forKey: "AppleLanguages")
        }
        setenv("LANG", "de_DE.UTF-8", 1)
        defaults.set("de_DE", forKey: "AppleLocale")
        defaults.set(["de-DE"], forKey: "AppleLanguages")
        #expect(setlocale(LC_ALL, "de_DE.UTF-8") != nil)
        // The C locale really writes decimal commas now.
        #expect(String(cString: localeconv().pointee.decimal_point) == ",")
        #expect(String(format: "%.2f", locale: Locale(identifier: "de_DE"), 1.5) == "1,50")
        let after = try all.map { try $0.1() }
        #expect(after == before)
        #expect(after.joined().range(of: "[0-9],[0-9]", options: .regularExpression) == nil)
    }

    // MARK: c) Doc 05 example lines

    /// The code block after a heading in doc 05, without blank lines and placeholder comments.
    static func docExample(_ heading: String) throws -> [String] {
        let doc = try String(contentsOf: TokenFixtures.repo.appendingPathComponent("docs/05-tokens-export.md"), encoding: .utf8)
        let section = doc.components(separatedBy: heading)[1]
        let block = section.components(separatedBy: "```css\n")[1].components(separatedBy: "```")[0]
        return block.split(separator: "\n").map(String.init).filter { !$0.isEmpty && !$0.contains("/* every step") }
    }

    /// Lines of `example` that do not appear in `output` in the same order.
    static func missingInOrder(_ example: [String], _ output: String) -> [String] {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var i = 0, missing = [String]()
        for line in example {
            if let k = lines[i...].firstIndex(of: line) { i = k + 1 } else { missing.append(line) }
        }
        return missing
    }

    @Test func docExampleLinesInOrder() throws {
        let css = Self.missingInOrder(try Self.docExample("### 8.1 CSS custom properties"), try Self.goldenText("css-default.css"))
        let tw = Self.missingInOrder(try Self.docExample("### 8.2 Tailwind v4"), try Self.goldenText("tailwind-attribute.css"))
        print("doc 05 8.1 lines missing in order: \(css)")
        print("doc 05 8.2 lines missing in order: \(tw)")
        #expect(css.isEmpty)
        #expect(tw.isEmpty)
        // Every doc line is contained somewhere.
        for line in try Self.docExample("### 8.1 CSS custom properties") { #expect(try Self.goldenText("css-default.css").contains(line)) }
        for line in try Self.docExample("### 8.2 Tailwind v4") { #expect(try Self.goldenText("tailwind-attribute.css").contains(line)) }
    }

    // MARK: d) Renaming

    @Test func renamingChangesOnlyReferences() throws {
        let renamed = try Self.golden.rename(rampID: "ramp-1", to: "clay")
        for (old, new) in [
            (try CSSExporter.export(Self.golden, context: Self.context, options: CSSOptions()),
             try CSSExporter.export(renamed, context: Self.context, options: CSSOptions())),
            (try TailwindExporter.export(Self.golden, context: Self.context, options: TailwindOptions()),
             try TailwindExporter.export(renamed, context: Self.context, options: TailwindOptions())),
        ] {
            #expect(old.components(separatedBy: "-rust-").count > 20)
            #expect(new == old.replacingOccurrences(of: "-rust-", with: "-clay-"))
            #expect(!new.contains("rust"))
        }
    }

    // MARK: e) Errors

    @Test func invalidOptionsThrow() throws {
        let s = Self.golden, c = Self.context
        for prefix in ["Kp", "1kp", "kp_", "-kp", "k p"] {
            #expect(throws: TokenError.invalidPrefix(prefix)) { try CSSExporter.export(s, context: c, options: CSSOptions(prefix: prefix)) }
        }
        for selector in [".dark", "[data-theme=\"dark\"] {", "html[data-theme]", "[data theme]", "[data-theme=\"a\";]"] {
            #expect(throws: TokenError.invalidSelector(selector)) {
                try CSSExporter.export(s, context: c, options: CSSOptions(darkSelector: selector))
            }
            #expect(throws: TokenError.invalidSelector(selector)) {
                try TailwindExporter.export(s, context: c, options: TailwindOptions(lightSelector: selector))
            }
        }
        for ok in ["[data-dark]", "[data-mode='night']", "[class~=dark]"] {
            _ = try CSSExporter.export(s, context: c, options: CSSOptions(darkSelector: ok))
        }
        let ref = StepRef(rampID: "neutral", step: 0)
        for name in ["page", "fg.on-accent", "rust-50", "neutral-950"] {
            let custom = try s.addToken(name: name, light: ref, dark: ref, target: nil, measuredAgainst: [])
            let expected = name.replacingOccurrences(of: ".", with: "-")
            #expect(throws: TokenError.tailwindNameCollision(expected)) { try TailwindExporter.export(custom, context: c, options: TailwindOptions()) }
        }
        let fine = try s.addToken(name: "chart.line", light: ref, dark: ref, target: nil, measuredAgainst: [])
        let out = try TailwindExporter.export(fine, context: c, options: TailwindOptions())
        #expect(out.contains("  --color-chart-line: var(--kp-chart-line);"))
    }

    // MARK: f) File form

    @Test func fileForm() throws {
        for (name, make) in Self.cases {
            let out = try make()
            #expect(out.hasSuffix("\n") && !out.hasSuffix("\n\n"), "\(name)")
            #expect(!out.contains("\r") && !out.contains("\t"), "\(name)")
            #expect(out.hasPrefix("/* Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20. Do not edit by hand. */\n"))
        }
        let odd = ExportContext(appVersion: "1.0", paletteName: "a */ b", date: "2026-12-20")
        #expect(try CSSExporter.export(Self.golden, context: odd, options: CSSOptions()).hasPrefix("/* Generated by Koppsa 1.0. Palette: a * / b."))
        #expect(NumberFormat.fixed(-0.0001, 2) == "0.00")
        #expect(NumberFormat.oklch(TokenFixtures.rust) == "oklch(55.74% 0.1375 41.94)")
        #expect(NumberFormat.hex(TokenFixtures.rust) == "#b4532a")
    }
}

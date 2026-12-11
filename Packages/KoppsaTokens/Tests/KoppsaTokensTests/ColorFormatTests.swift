import Foundation
import Testing
@testable import KoppsaTokens

/// H13b: the shared colour format (doc 05, 8): hex, oklch or both (the default, today's output). Golden files for hex
/// and oklch in every format; KOPPSA_WRITE_GOLDEN=1 writes them instead of comparing.
@Suite struct ColorFormatTests {
    typealias X = ExportTests
    static var golden: TokenSystem { X.golden }
    static let ctx = X.context

    static func css(_ f: ColorFormat) throws -> String {
        try CSSExporter.export(golden, context: ctx, options: CSSOptions(), colorFormat: f)
    }
    static func tailwind(_ f: ColorFormat) throws -> String {
        try TailwindExporter.export(golden, context: ctx, options: TailwindOptions(), colorFormat: f)
    }
    static func dtcg(_ f: ColorFormat) throws -> [ExportFile] {
        try DTCGExporter.export(golden, context: ctx, options: DTCGOptions(), colorFormat: f)
    }
    static func markdown(_ f: ColorFormat) throws -> String {
        try MarkdownExporter.export(golden, context: ctx, options: MarkdownOptions(), colorFormat: f)
    }

    static let cases: [(String, @Sendable () throws -> String)] = [
        ("css-hex.css", { try css(.hex) }),
        ("css-oklch.css", { try css(.oklch) }),
        ("tailwind-hex.css", { try tailwind(.hex) }),
        ("tailwind-oklch.css", { try tailwind(.oklch) }),
        ("dtcg-hex-primitives.tokens.json", { try dtcg(.hex)[0].contents }),
        ("dtcg-oklch-primitives.tokens.json", { try dtcg(.oklch)[0].contents }),
        ("colors-hex.md", { try markdown(.hex) }),
        ("colors-oklch.md", { try markdown(.oklch) }),
    ]

    @Test func goldenFiles() throws {
        let write = ProcessInfo.processInfo.environment["KOPPSA_WRITE_GOLDEN"] == "1"
        for (name, make) in Self.cases {
            let out = try make()
            if write {
                try Data(out.utf8).write(to: X.sourceGolden.appendingPathComponent(name))
                continue
            }
            #expect(Data(out.utf8) == Data(try X.goldenText(name).utf8), "\(name)")
        }
    }

    @Test func bothIsTodaysOutputByteForByte() throws {
        #expect(ColorFormat() == .both)
        #expect(try Self.css(.both) == CSSExporter.export(Self.golden, context: Self.ctx, options: CSSOptions()))
        #expect(try Self.css(.both) == X.goldenText("css-default.css"))
        #expect(try Self.tailwind(.both) == X.goldenText("tailwind-default.css"))
        #expect(try Self.dtcg(.both).map(\.contents)
                == [X.goldenText("dtcg-primitives.tokens.json"), X.goldenText("dtcg-light.tokens.json"),
                    X.goldenText("dtcg-dark.tokens.json")])
        #expect(try Self.markdown(.both) == X.goldenText("colors-default.md"))
    }

    @Test func eachFormatKeepsOnlyItsValues() throws {
        // CSS: hex keeps only the hex block; oklch writes the OKLCH values in a plain :root where the hex block was.
        let hex = try Self.css(.hex), oklch = try Self.css(.oklch), both = try Self.css(.both)
        #expect(!hex.contains("@supports") && !hex.contains("oklch(") && hex.contains("--color-rust-50: #"))
        #expect(!oklch.contains("@supports") && !oklch.contains(": #") && oklch.contains("--color-rust-50: oklch("))
        let start = both.range(of: "/* Semantic, light */")!.lowerBound
        #expect(hex[hex.range(of: "/* Semantic, light */")!.lowerBound...] == both[start...])
        #expect(oklch[oklch.range(of: "/* Semantic, light */")!.lowerBound...] == both[start...])
        // Tailwind: oklch is today's output, hex writes hex in @theme.
        #expect(try Self.tailwind(.oklch) == Self.tailwind(.both))
        #expect(try Self.tailwind(.hex).contains("--color-rust-50: #") && !Self.tailwind(.hex).contains("oklch("))
        // DTCG: hex is the legacy string form; oklch drops "hex" from the colour object; semantic files never change.
        let legacy = try DTCGExporter.export(Self.golden, context: Self.ctx, options: DTCGOptions(legacyHex: true))
        #expect(try Self.dtcg(.hex) == legacy)
        #expect(try !Self.dtcg(.oklch)[0].contents.contains("\"hex\"") && Self.dtcg(.oklch)[0].contents.contains("\"components\""))
        #expect(try Self.dtcg(.oklch)[1...] == Self.dtcg(.both)[1...])
        // colors.md: one value column.
        #expect(try Self.markdown(.hex).contains("| Step | Hex |") && !Self.markdown(.hex).contains("OKLCH"))
        #expect(try Self.markdown(.oklch).contains("| Step | OKLCH |") && !Self.markdown(.oklch).contains("| Hex |"))
        // Codable as its raw value.
        #expect(try JSONDecoder().decode(ColorFormat.self, from: Data("\"hex\"".utf8)) == .hex)
    }
}

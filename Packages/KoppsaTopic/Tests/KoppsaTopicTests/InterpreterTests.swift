import Foundation
import Testing
@testable import KoppsaTopic

@Suite struct InterpreterTests {
    static let data = try! RepoFiles.topicData()

    static func parse(_ text: String, embedding: Bool = true) async -> ParseResult {
        await KeywordInterpreter(useEmbedding: embedding).interpret(text, data: data)
    }

    static func describe(_ r: ParseResult) -> String {
        let terms = r.matched.map { m -> String in
            let word = Self.substring(r.text, m.span)
            return "\(m.id) (\(m.kind.rawValue), \(m.modifier.rawValue), \(m.method.rawValue), \"\(word)\")"
        }
        let ignored = r.ignored.map { "\"\(Self.substring(r.text, $0))\"" }
        return "\"\(r.text)\" → [\(terms.joined(separator: ", "))] ignored [\(ignored.joined(separator: ", "))]"
    }

    static func substring(_ text: String, _ span: TextSpan) -> String {
        String(Array(text)[span.start..<(span.start + span.length)])
    }

    static func ids(_ r: ParseResult) -> [String] { r.matched.map(\.id) }

    @Test func mountFujiAtDawn() async {
        let r = await Self.parse("mount fuji at dawn")
        print(Self.describe(r))
        #expect(Self.ids(r) == ["mountain-landscape", "dawn"])
        #expect(r.matched[0].kind == .industry && r.matched[0].span == TextSpan(start: 0, length: 10))
        #expect(r.matched[1].kind == .vocabulary)
        #expect(r.ignored.isEmpty)
    }

    @Test func fintechForTeenagers() async {
        let r = await Self.parse("fintech for teenagers")
        print(Self.describe(r))
        #expect(Self.ids(r) == ["fintech", "youthful"])
        #expect(r.matched.map(\.kind) == [.industry, .vocabulary])
        #expect(r.matched[1].method == .exact)
    }

    @Test func nordicDentalClinic() async {
        let r = await Self.parse("nordic dental clinic")
        print(Self.describe(r))
        #expect(Self.ids(r) == ["nordic", "dental", "clinical"])
        #expect(r.matched[1].kind == .industry)
    }

    @Test func specialtyCoffeeRoaster() async {
        let r = await Self.parse("specialty coffee roaster, calm, autumn")
        print(Self.describe(r))
        #expect(Self.ids(r).filter { $0 != "specialty" }.suffix(3) == ["coffee", "calm", "autumn"])
        let coffee = r.matched.first { $0.id == "coffee" }
        #expect(coffee.map { Self.substring(r.text, $0.span) } == "coffee roaster")
    }

    @Test(arguments: [
        ("not warm", "warm", Modifier.not), ("very calm", "calm", .very),
        ("a bit moody", "moody", .slightly), ("slightly playful", "playful", .slightly),
    ])
    func modifiers(text: String, id: String, modifier: Modifier) async {
        let r = await Self.parse(text, embedding: false)
        print(Self.describe(r))
        #expect(Self.ids(r) == [id])
        #expect(r.matched.first?.modifier == modifier)
        #expect(r.ignored.isEmpty)
    }

    @Test func accentsAndPunctuation() async {
        let r = await Self.parse("Café!!", embedding: false)
        print(Self.describe(r))
        #expect(Self.ids(r) == ["coffee"])
        #expect(r.matched.first?.span == TextSpan(start: 0, length: 4))
        let r2 = await Self.parse("Warm, très calm — Café au lait", embedding: false)
        print(Self.describe(r2))
        for m in r2.matched {
            let word = Self.substring(r2.text, m.span).lowercased()
            #expect(["warm", "calm", "café"].contains(word), "\(m.id): \(word)")
        }
    }

    @Test func plainKeywordPath() async {
        let r = await Self.parse("calming autumnal colours", embedding: false)
        print(Self.describe(r))
        #expect(r.matched.first?.id == "calm" && r.matched.first?.method == .exact)
        #expect(r.matched.allSatisfy { $0.method != .embedding })
    }

    @Test func embeddingReport() async {
        for text in ["autumnal", "cozy cabin", "sleek startup", "zen garden", "candy", "brutalist"] {
            print("embedding: " + Self.describe(await Self.parse(text)))
        }
    }

    @Test func deterministic() async {
        for text in ["specialty coffee roaster, calm, autumn", "sleek startup", "not warm nordic dental clinic"] {
            let a = await Self.parse(text), b = await Self.parse(text)
            #expect(a == b)
        }
    }

    @Test func duplicatesKeepFirstWithStrongerModifier() async {
        let r = await Self.parse("calm and very calm", embedding: false)
        print(Self.describe(r))
        #expect(Self.ids(r) == ["calm"])
        #expect(r.matched.first?.modifier == .very)
        #expect(r.matched.first?.span == TextSpan(start: 0, length: 4))
    }
}

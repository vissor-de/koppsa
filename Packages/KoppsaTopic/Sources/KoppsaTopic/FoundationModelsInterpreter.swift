import Foundation
import KoppsaEngine
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Maps the words the keyword pass left unresolved to vocabulary or industry IDs (doc 08, 7.3).
protocol UnknownWordResolver: Sendable {
    func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)]
}

/// The hybrid logic of the Foundation Models interpreter, independent of FoundationModels so it can be tested with
/// stub resolvers: keyword pass without embedding, then the resolver for the unresolved words only, under a timeout,
/// with a silent fallback to the keyword and embedding interpreter.
struct HybridInterpreter: TopicInterpreter {
    static let defaultTimeout = 3.0
    static let log = Logger(subsystem: "app.koppsa.topic", category: "interpreter")

    let resolver: any UnknownWordResolver
    let timeout: Double

    struct Timeout: Error {}

    func interpret(_ text: String, data: TopicData) async -> ParseResult {
        let keyword = KeywordInterpreter(useEmbedding: false).parse(text, data: data)
        let chars = Array(text)
        func word(_ s: TextSpan) -> String { String(chars[s.start..<(s.start + s.length)]) }

        // Unresolved non-stop words (stop words and modifiers are never listed as ignored), first span per word.
        var unknown = [String]()
        var firstSpan = [String: TextSpan]()
        for s in keyword.ignored {
            let w = word(s)
            if firstSpan[w] == nil {
                firstSpan[w] = s
                unknown.append(w)
            }
        }
        guard !unknown.isEmpty else { return keyword }

        let ids = data.vocabulary.map(\.id) + data.industries.map(\.id)
        let items: [(word: String, id: String, modifier: Modifier)]
        do {
            items = try await withTimeout(timeout) { [resolver, unknown] in
                try await resolver.resolve(text: text, unknownWords: unknown, ids: ids)
            }
        } catch {
            Self.log.debug("Topic model path fell back to keywords: \(String(describing: error), privacy: .public)")
            return KeywordInterpreter().parse(text, data: data)
        }

        // Validate: known word, known ID, first item per word, IDs the keyword pass or an earlier item matched skipped.
        let vocabulary = Set(data.vocabulary.map(\.id)), industries = Set(data.industries.map(\.id))
        var matched = keyword.matched
        var resolved = Set<String>()
        for item in items {
            guard let span = firstSpan[item.word], !resolved.contains(item.word) else { continue }
            let kind: TermKind
            if vocabulary.contains(item.id) { kind = .vocabulary } else if industries.contains(item.id) { kind = .industry } else { continue }
            resolved.insert(item.word)
            guard !matched.contains(where: { $0.id == item.id && $0.kind == kind }) else { continue }
            matched.append(MatchedTerm(id: item.id, kind: kind, modifier: item.modifier, span: span, method: .model))
        }
        matched.sort { $0.span.start < $1.span.start }
        let ignored = keyword.ignored.filter { !resolved.contains(word($0)) }
        return ParseResult(text: text, matched: matched, ignored: ignored)
    }

    /// Races `operation` against a sleep; the loser is cancelled and never waited for.
    func withTimeout<T: Sendable>(_ seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        // Audit 1, S36: returns at the deadline even when the operation is slow to stop.
        try await Deadline.race(seconds, timeout: { Timeout() }, operation)
    }
}

#if canImport(FoundationModels)

/// Resolves unknown words with the on-device system language model and guided generation (doc 08, 7.3).
@available(macOS 26, *)
struct FoundationModelsResolver: UnknownWordResolver {
    struct Unavailable: Error {}
    struct UnexpectedContent: Error {}

    static let instructions = """
        You map words from a short design brief to IDs. For each listed word, choose the single closest ID from \
        the given list, reading the word in the context of the whole text, or leave the word out if no ID fits. \
        Use a modifier (very, slightly, not) only when the text attaches one to that word; otherwise use none.
        """

    static var isAvailable: Bool { SystemLanguageModel.default.availability == .available }

    func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)] {
        let model = SystemLanguageModel.default
        guard model.availability == .available else { throw Unavailable() }
        let session = LanguageModelSession(model: model, instructions: Self.instructions)

        let item = DynamicGenerationSchema(name: "Match", properties: [
            .init(name: "word", schema: DynamicGenerationSchema(name: "Word", anyOf: unknownWords)),
            .init(name: "id", schema: DynamicGenerationSchema(name: "ID", anyOf: ids)),
            .init(name: "modifier", schema: DynamicGenerationSchema(name: "Modifier", anyOf: ["none", "very", "slightly", "not"])),
        ])
        let schema = try GenerationSchema(root: DynamicGenerationSchema(arrayOf: item), dependencies: [])
        let prompt = "Text: \(text)\nWords: \(unknownWords.joined(separator: ", "))"
        let response = try await session.respond(to: prompt, schema: schema)

        guard case let .array(elements) = response.content.kind else { throw UnexpectedContent() }
        return try elements.map { e in
            let word = try e.value(String.self, forProperty: "word")
            let id = try e.value(String.self, forProperty: "id")
            let modifier = Modifier(rawValue: try e.value(String.self, forProperty: "modifier")) ?? .none
            return (word, id, modifier)
        }
    }
}

/// Foundation Models interpreter (doc 08, 7.3): keyword pass first, the model only for unresolved words,
/// 3 s timeout and a silent fallback to the keyword and embedding interpreter.
@available(macOS 26, *)
public struct FoundationModelsInterpreter: TopicInterpreter {
    let hybrid: HybridInterpreter

    public init() {
        self.init(resolver: FoundationModelsResolver())
    }

    init(resolver: any UnknownWordResolver, timeout: Double = HybridInterpreter.defaultTimeout) {
        hybrid = HybridInterpreter(resolver: resolver, timeout: timeout)
    }

    public func interpret(_ text: String, data: TopicData) async -> ParseResult {
        await hybrid.interpret(text, data: data)
    }
}

#endif

/// Runtime choice of interpreter (doc 08, 7.4).
public enum TopicInterpreters {
    /// User defaults key (Bool) that forces the keyword path.
    public static let forceKeywordDefaultsKey = "KoppsaForceKeywordInterpreter"

    public static func preferred(forceKeyword: Bool) -> any TopicInterpreter {
        #if canImport(FoundationModels)
        if !forceKeyword, #available(macOS 26, *), FoundationModelsResolver.isAvailable {
            return FoundationModelsInterpreter()
        }
        #endif
        return KeywordInterpreter()
    }
}

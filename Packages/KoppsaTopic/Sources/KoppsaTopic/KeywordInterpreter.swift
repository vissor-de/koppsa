import Foundation
import NaturalLanguage

/// The keyword and embedding interpreter (doc 03, 6.1 to 6.3; doc 08, 7.2).
public struct KeywordInterpreter: TopicInterpreter {
    public static let embeddingThreshold = 0.8

    /// Ignored and never reported. "more" and "less" only matter in Iterate's topic shuffle.
    public static let stopWords: Set<String> = TopicData.stopWords.union(["more", "less"])

    static let modifierPhrases: [([String], Modifier)] = [
        (["very"], .very), (["extremely"], .very),
        (["slightly"], .slightly), (["a", "bit"], .slightly), (["a", "little"], .slightly),
        (["not"], .not), (["no"], .not), (["without"], .not),
    ]

    public let useEmbedding: Bool

    public init(useEmbedding: Bool = true) {
        self.useEmbedding = useEmbedding
    }

    public func interpret(_ text: String, data: TopicData) async -> ParseResult {
        parse(text, data: data)
    }

    /// Audit 6, S21: loads what the first parse would load on its own (the English lemma model and the word
    /// embedding, about 35 ms), so the first search keystroke does not wait for it. Call it off the main actor.
    /// Neither depends on the vocabulary or on any palette, so it is done once per process.
    public static func prepare() {
        _ = Embedding.shared
        let word = "calm"
        _ = lemmas(word, tokens: tokenise(word))
    }

    // MARK: - Steps

    struct Token {
        let word: String
        /// Character offsets in the normalised text.
        let start: Int, end: Int
    }

    enum Item {
        case term(id: String, kind: TermKind, method: MatchMethod)
        case modifier(Modifier)
        case stop
        case unmatched
    }

    struct Form {
        let words: [String]
        let id: String
        let kind: TermKind
    }

    func parse(_ text: String, data: TopicData) -> ParseResult {
        let (normalised, origin) = Self.normalise(text)
        let tokens = Self.tokenise(normalised)

        // Forms of both files; multi-word forms are matched first, longest first.
        var single = [String: (String, TermKind)]()
        var phrases = [Form]()
        for e in data.vocabulary {
            for f in e.forms { Self.add(f, id: e.id, kind: .vocabulary, single: &single, phrases: &phrases) }
        }
        for e in data.industries {
            for f in e.forms { Self.add(f, id: e.id, kind: .industry, single: &single, phrases: &phrases) }
        }
        phrases.sort { $0.words.count > $1.words.count }

        // Phrases, modifiers, stop words and exact single words, left to right.
        var items = [(item: Item, first: Int, last: Int)]()
        var i = 0
        while i < tokens.count {
            let rest = tokens[i...].map(\.word)
            if let p = phrases.first(where: { rest.starts(with: $0.words) }) {
                items.append((.term(id: p.id, kind: p.kind, method: .exact), i, i + p.words.count - 1))
                i += p.words.count
                continue
            }
            if let m = Self.modifierPhrases.first(where: { rest.starts(with: $0.0) }) {
                items.append((.modifier(m.1), i, i + m.0.count - 1))
                i += m.0.count
                continue
            }
            let word = tokens[i].word
            if Self.stopWords.contains(word) {
                items.append((.stop, i, i))
            } else if let (id, kind) = single[word] {
                items.append((.term(id: id, kind: kind, method: .exact), i, i))
            } else {
                items.append((.unmatched, i, i))
            }
            i += 1
        }

        // Lemmas for the words still unmatched.
        let unmatched = items.indices.filter { if case .unmatched = items[$0].item { true } else { false } }
        if !unmatched.isEmpty {
            let lemmas = Self.lemmas(normalised, tokens: tokens)
            for k in unmatched {
                let t = items[k].first
                if let lemma = lemmas[t], lemma != tokens[t].word, let (id, kind) = single[lemma] {
                    items[k].item = .term(id: id, kind: kind, method: .lemma)
                }
            }
        }

        // Embedding for what is left. The model is only touched (and loaded, once per process) when a word is
        // still unmatched.
        let stillUnmatched = items.contains { if case .unmatched = $0.item { true } else { false } }
        if useEmbedding, stillUnmatched, let embedding = Embedding.shared {
            let candidates = single.keys.sorted()
            for k in items.indices {
                guard case .unmatched = items[k].item else { continue }
                let word = tokens[items[k].first].word
                if let form = embedding.nearest(to: word, among: candidates, below: Self.embeddingThreshold),
                   let (id, kind) = single[form] {
                    items[k].item = .term(id: id, kind: kind, method: .embedding)
                }
            }
        }

        // Attach modifiers, collect terms and ignored words, merge duplicates.
        var matched = [MatchedTerm]()
        var ignored = [TextSpan]()
        var pending = Modifier.none
        for entry in items {
            let span = Self.span(tokens[entry.first].start, tokens[entry.last].end, origin)
            switch entry.item {
            case .modifier(let m):
                pending = m
            case .stop:
                break
            case .unmatched:
                ignored.append(span)
            case let .term(id, kind, method):
                let term = MatchedTerm(id: id, kind: kind, modifier: pending, span: span, method: method)
                pending = .none
                if let j = matched.firstIndex(where: { $0.id == id && $0.kind == kind }) {
                    if term.modifier.rank > matched[j].modifier.rank {
                        let first = matched[j]
                        matched[j] = MatchedTerm(id: id, kind: kind, modifier: term.modifier, span: first.span, method: first.method)
                    }
                } else {
                    matched.append(term)
                }
            }
        }
        return ParseResult(text: text, matched: matched, ignored: ignored)
    }

    static func add(_ form: String, id: String, kind: TermKind, single: inout [String: (String, TermKind)], phrases: inout [Form]) {
        let words = form.split(separator: " ").map(String.init)
        if words.count > 1 {
            phrases.append(Form(words: words, id: id, kind: kind))
        } else if let w = words.first {
            single[w] = (id, kind)
        }
    }

    /// Lowercase, diacritics folded, punctuation as spaces. `origin[k]` is the original Character offset of
    /// normalised Character `k`.
    static func normalise(_ text: String) -> (String, [Int]) {
        var out = [Character](), origin = [Int]()
        for (i, ch) in text.enumerated() {
            let folded = String(ch).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            for c in folded {
                let keep = c.isLetter || c.isNumber
                out.append(keep ? Character(c.lowercased()) : " ")
                origin.append(i)
            }
        }
        return (String(out), origin)
    }

    static func tokenise(_ s: String) -> [Token] {
        var tokens = [Token](), current = "", start = 0
        for (i, c) in s.enumerated() {
            if c == " " {
                if !current.isEmpty { tokens.append(Token(word: current, start: start, end: i)) }
                current = ""
            } else {
                if current.isEmpty { start = i }
                current.append(c)
            }
        }
        if !current.isEmpty { tokens.append(Token(word: current, start: start, end: s.count)) }
        return tokens
    }

    /// Span in the original text covering normalised Characters start..<end.
    static func span(_ start: Int, _ end: Int, _ origin: [Int]) -> TextSpan {
        let first = origin[start], last = origin[end - 1]
        return TextSpan(start: first, length: last - first + 1)
    }

    /// Lemma per token index, from NLTagger (lemma scheme, English) run over the whole normalised text.
    static func lemmas(_ s: String, tokens: [Token]) -> [Int: String] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = s
        tagger.setLanguage(.english, range: s.startIndex..<s.endIndex)
        var byStart = [Int: Int]()
        for (i, t) in tokens.enumerated() { byStart[t.start] = i }
        var out = [Int: String]()
        tagger.enumerateTags(in: s.startIndex..<s.endIndex, unit: .word, scheme: .lemma, options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let start = s.distance(from: s.startIndex, to: range.lowerBound)
            if let i = byStart[start], let lemma = tag?.rawValue.lowercased(), !lemma.isEmpty {
                out[i] = lemma
            }
            return true
        }
        return out
    }
}

/// NLEmbedding, loaded once. NaturalLanguage's embedding is read-only after loading; calls are serialised anyway.
final class Embedding: @unchecked Sendable {
    static let shared: Embedding? = NLEmbedding.wordEmbedding(for: .english).map(Embedding.init)

    private let embedding: NLEmbedding
    private let lock = NSLock()

    init(_ embedding: NLEmbedding) {
        self.embedding = embedding
    }

    /// The candidate with the smallest cosine distance to `word`, if below `threshold`. Ties go to the first
    /// candidate in order, so the result is deterministic.
    func nearest(to word: String, among candidates: [String], below threshold: Double) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard embedding.contains(word) else { return nil }
        var best: (String, Double)?
        for c in candidates where embedding.contains(c) {
            let d = embedding.distance(between: word, and: c, distanceType: .cosine)
            // Safe: best! runs only after best == nil is false.
            if d < threshold, best == nil || d < best!.1 { best = (c, d) }
        }
        return best?.0
    }
}

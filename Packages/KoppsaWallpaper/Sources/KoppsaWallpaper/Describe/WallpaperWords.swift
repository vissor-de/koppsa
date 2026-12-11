import Foundation
import NaturalLanguage

/// A range of Characters in the typed text.
public struct WallpaperWordSpan: Sendable, Hashable {
    public let start: Int
    public let length: Int

    public init(start: Int, length: Int) {
        self.start = start
        self.length = length
    }
}

/// What the keyword pass made of a description: the intent, and each word marked for the field (screen 92).
public struct WallpaperWordsResult: Sendable, Hashable {
    public enum Mark: Sendable, Hashable {
        /// In the vocabulary (primary text, dotted underline).
        case understood
        /// Not in it, ignored (greyed).
        case unknown
    }

    public let text: String
    public let intent: WallpaperIntent
    /// Understood and unknown words in text order; stop words, modifiers and spaces are left plain.
    public let marks: [(span: WallpaperWordSpan, mark: Mark)]
    /// The words (or phrases) understood, as typed, in text order.
    public var understood: [String] { words(.understood) }
    /// The words not understood, as typed, in text order.
    public var unknown: [String] { words(.unknown) }

    func words(_ m: Mark) -> [String] {
        let chars = Array(text)
        return marks.filter { $0.mark == m }.map { String(chars[$0.span.start..<($0.span.start + $0.span.length)]) }
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.text == b.text && a.intent == b.intent && a.marks.map(\.span) == b.marks.map(\.span)
            && a.marks.map(\.mark) == b.marks.map(\.mark)
    }

    public func hash(into h: inout Hasher) {
        h.combine(text)
        h.combine(intent)
    }
}

/// The keyword interpreter (doc 10 5.6): `wallpaper-words.json`, about 120 words and phrases, each with its intent
/// fields. Normalised and lemmatised as the topic keyword pass (lowercase, diacritics folded, NLTagger lemmas for
/// words not found as typed, phrases first, stop words ignored); "not", "very" and "slightly" (and "no", "without",
/// "extremely", "a bit", "a little") modify the next word. Later words win on conflicts; for the form, the most
/// mentioned wins, ties to the first.
public struct WallpaperWords: Sendable {
    /// One word or phrase of the table.
    public struct Entry: Sendable, Hashable, Codable {
        public var word: String
        /// mood, texture, shape, light, density, size, direction.
        public var category: String
        public var intent: Fields
    }

    /// An entry's intent fields as the file writes them (tones as "lightest" or "darkest").
    public struct Fields: Sendable, Hashable, Codable {
        public var form: WallpaperForm?
        public var softness, contrast, grain, blur, complexity, scale: Double?
        public var grainSize: Finish.GrainSize?
        public var blend: Finish.Blend?
        public var angle: Double?
        public var leadTone, groundTone: String?
        /// Describe it: colour requests. Relative tone steps (`WallpaperIntent.Adjust`).
        public var warmth, chroma, lightness, spread, soften: Double?

        var adjust: WallpaperIntent.Adjust {
            .init(warmth: warmth ?? 0, chroma: chroma ?? 0, lightness: lightness ?? 0, contrast: spread ?? 0,
                  soften: soften ?? 0)
        }
    }

    struct File: Codable {
        var version: Int
        var entries: [Entry]
    }

    public enum Modifier: Sendable { case none, very, slightly, not }

    public let entries: [Entry]
    let single: [String: Entry]
    let phrases: [(words: [String], entry: Entry)]

    /// Ignored and never marked (the topic list and the little words of a description).
    public static let stopWords: Set<String> = [
        "for", "a", "an", "the", "with", "and", "of", "in", "at", "to", "on", "my", "our", "over", "under", "by",
        "from", "into", "like", "is", "it", "its", "that", "this", "as", "or", "but", "so", "some", "feel", "feeling",
        "look", "looking", "vibe", "vibes", "kind", "sort", "through", "across", "above", "below", "near", "behind",
        "me", "i", "want", "make", "something", "more", "less", "quite", "really", "bit",
        // Describe it: colour requests ("make this purple and blue tones").
        "tone", "tones", "colour", "colours", "color", "colors", "shade", "shades", "hue", "hues", "please",
        "them", "these", "those", "all", "everything", "turn", "use", "give", "try", "let", "lets",
    ]

    static let modifierPhrases: [([String], Modifier)] = [
        (["very"], .very), (["extremely"], .very), (["super"], .very),
        (["slightly"], .slightly), (["a", "bit"], .slightly), (["a", "little"], .slightly),
        (["not"], .not), (["no"], .not), (["without"], .not),
    ]

    /// The table shipped with the package.
    public static let shared: WallpaperWords = {
        // Safe: the file is in the package's resources and its format is tested.
        let url = Bundle.module.url(forResource: "wallpaper-words", withExtension: "json")!
        // Safe: as above.
        return try! WallpaperWords(data: Data(contentsOf: url))
    }()

    public init(data: Data) throws {
        try self.init(entries: JSONDecoder().decode(File.self, from: data).entries)
    }

    public init(entries: [Entry]) {
        self.entries = entries
        var single = [String: Entry](), phrases = [([String], Entry)]()
        for e in entries {
            let words = Self.tokenise(Self.normalise(e.word).0).map(\.word)
            if words.count > 1 { phrases.append((words, e)) } else if let w = words.first { single[w] = e }
        }
        self.single = single
        self.phrases = phrases.sorted { $0.0.count > $1.0.count }
    }

    // MARK: Parsing

    enum Item { case term(Entry), colour(WallpaperIntent.NamedColour), modifier(Modifier), stop, unmatched }

    public func parse(_ text: String) -> WallpaperWordsResult {
        let (normalised, origin) = Self.normalise(text)
        let tokens = Self.tokenise(normalised)
        var items = [(item: Item, first: Int, last: Int)]()
        var i = 0
        while i < tokens.count {
            // Describe it: colour requests. A colour name, shaded by the word right before it ("warm orange").
            if let shade = WallpaperColours.shades[tokens[i].word], i + 1 < tokens.count,
               let c = WallpaperColours.colour(tokens[i + 1].word, shade: (tokens[i].word, shade)) {
                items.append((.colour(c), i, i + 1))
                i += 2
                continue
            }
            if let c = WallpaperColours.colour(tokens[i].word) {
                items.append((.colour(c), i, i))
                i += 1
                continue
            }
            let rest = tokens[i...].map(\.word)
            if let p = phrases.first(where: { rest.starts(with: $0.words) }) {
                items.append((.term(p.entry), i, i + p.words.count - 1))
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
            } else if let e = single[word] {
                items.append((.term(e), i, i))
            } else {
                items.append((.unmatched, i, i))
            }
            i += 1
        }
        // Lemmas for the words still unmatched ("ripples", "waving").
        let unmatched = items.indices.filter { if case .unmatched = items[$0].item { true } else { false } }
        if !unmatched.isEmpty {
            let lemmas = Self.lemmas(normalised, tokens: tokens)
            for k in unmatched {
                let t = items[k].first
                if let lemma = lemmas[t], lemma != tokens[t].word {
                    if let c = WallpaperColours.colour(lemma) { items[k].item = .colour(c) }
                    else if let e = single[lemma] { items[k].item = .term(e) } else if Self.stopWords.contains(lemma) { items[k].item = .stop }
                }
            }
        }

        var acc = WallpaperIntent()
        var formCounts: [WallpaperForm: Int] = [:], formFirst: [WallpaperForm: Int] = [:]
        var marks = [(span: WallpaperWordSpan, mark: WallpaperWordsResult.Mark)]()
        var used = [String]()
        let chars = Array(text)
        var pending = Modifier.none
        for (n, entry) in items.enumerated() {
            let span = Self.span(tokens[entry.first].start, tokens[entry.last].end, origin)
            switch entry.item {
            case .modifier(let m): pending = m
            case .stop: break
            case .unmatched: marks.append((span, .unknown))
            case .colour(let c):
                marks.append((span, .understood))
                used.append(String(chars[span.start..<(span.start + span.length)]).lowercased())
                pending = .none
                acc.colours.append(c)
            case .term(let e):
                marks.append((span, .understood))
                used.append(String(chars[span.start..<(span.start + span.length)]).lowercased())
                let f = Self.modified(e.intent, by: pending)
                pending = .none
                if let form = f.form {
                    formCounts[form, default: 0] += 1
                    if formFirst[form] == nil { formFirst[form] = n }
                }
                Self.merge(f, into: &acc)
            }
        }
        acc.form = formCounts.max { a, b in
            a.value != b.value ? a.value < b.value : (formFirst[a.key] ?? 0) > (formFirst[b.key] ?? 0)
        }?.key
        acc.usedWords = used
        return WallpaperWordsResult(text: text, intent: acc.validated(), marks: marks)
    }

    /// Later words win: every field the entry sets replaces the one before (the form is counted apart).
    static func merge(_ f: Fields, into i: inout WallpaperIntent) {
        if let v = f.softness { i.softness = v }
        if let v = f.contrast { i.contrast = v }
        if let v = f.grain { i.grain = v }
        if let v = f.blur { i.blur = v }
        if let v = f.complexity { i.complexity = v }
        if let v = f.scale { i.scale = v }
        if let v = f.grainSize { i.grainSize = v }
        if let v = f.blend { i.blend = v }
        if let v = f.angle { i.angle = v }
        if let v = f.leadTone.flatMap(tone) { i.leadTone = v }
        if let v = f.groundTone.flatMap(tone) { i.groundTone = v }
        i.adjust = i.adjust + f.adjust
    }

    static func tone(_ s: String) -> WallpaperIntent.ToneChoice? {
        switch s {
        case "lightest": .lightest
        case "darkest": .darkest
        default: nil
        }
    }

    /// A modifier on one entry. "very" pushes each number 1.5 times as far from its neutral value, "slightly" half
    /// as far (neutral: 0 for grain and blur, 0.5 for the rest). "not" turns grain and blur off, mirrors the other
    /// numbers about 0.5, swaps Vivid and Soft and the lightest and darkest tone, and drops the form, the angle, the
    /// grain size and a Natural blend.
    static func modified(_ f: Fields, by m: Modifier) -> Fields {
        guard m != .none else { return f }
        var o = f
        func scaled(_ v: Double?, neutral: Double) -> Double? {
            guard let v else { return nil }
            switch m {
            case .very: return min(max(neutral + (v - neutral) * 1.5, 0), 1)
            case .slightly: return neutral + (v - neutral) * 0.5
            case .not: return neutral == 0 ? 0 : 1 - v
            case .none: return v
            }
        }
        o.grain = scaled(f.grain, neutral: 0)
        o.blur = scaled(f.blur, neutral: 0)
        o.softness = scaled(f.softness, neutral: 0.5)
        o.contrast = scaled(f.contrast, neutral: 0.5)
        o.complexity = scaled(f.complexity, neutral: 0.5)
        o.scale = scaled(f.scale, neutral: 0.5)
        // Relative steps: very half again, slightly half, not the other way.
        let k: Double = switch m {
        case .very: 1.5
        case .slightly: 0.5
        case .not: -1
        case .none: 1
        }
        o.warmth = f.warmth.map { $0 * k }
        o.chroma = f.chroma.map { $0 * k }
        o.lightness = f.lightness.map { $0 * k }
        o.spread = f.spread.map { $0 * k }
        o.soften = f.soften.map { $0 * k }
        if m == .not {
            o.form = nil
            o.angle = nil
            o.grainSize = nil
            o.blend = switch f.blend {
            case .vivid: .soft
            case .soft: .vivid
            default: nil
            }
            func flip(_ t: String?) -> String? { t == "lightest" ? "darkest" : t == "darkest" ? "lightest" : nil }
            o.leadTone = flip(f.leadTone)
            o.groundTone = flip(f.groundTone)
        }
        return o
    }

    // MARK: Text (as the topic keyword pass)

    struct Token {
        let word: String
        let start: Int, end: Int
    }

    /// Lowercase, diacritics folded, punctuation as spaces; `origin[k]` is the original offset of Character `k`.
    static func normalise(_ text: String) -> (String, [Int]) {
        var out = [Character](), origin = [Int]()
        for (i, ch) in text.enumerated() {
            let folded = String(ch).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            for c in folded {
                out.append(c.isLetter || c.isNumber ? Character(c.lowercased()) : " ")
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

    static func span(_ start: Int, _ end: Int, _ origin: [Int]) -> WallpaperWordSpan {
        let first = origin[start], last = origin[end - 1]
        return WallpaperWordSpan(start: first, length: last - first + 1)
    }

    static func lemmas(_ s: String, tokens: [Token]) -> [Int: String] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = s
        tagger.setLanguage(.english, range: s.startIndex..<s.endIndex)
        var byStart = [Int: Int]()
        for (i, t) in tokens.enumerated() { byStart[t.start] = i }
        var out = [Int: String]()
        tagger.enumerateTags(in: s.startIndex..<s.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let start = s.distance(from: s.startIndex, to: range.lowerBound)
            if let i = byStart[start], let lemma = tag?.rawValue.lowercased(), !lemma.isEmpty { out[i] = lemma }
            return true
        }
        return out
    }
}

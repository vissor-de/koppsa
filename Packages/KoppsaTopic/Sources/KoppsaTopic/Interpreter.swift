import Foundation

/// A modifier attached to the next matched term (doc 03, 6.3; doc 08, 7.1).
public enum Modifier: String, Sendable, Hashable, Codable {
    case none, very, slightly, not

    /// Used when one term is matched twice: the stronger modifier wins.
    var rank: Int {
        switch self {
        case .none: 0
        case .slightly: 1
        case .very: 2
        case .not: 3
        }
    }
}

public enum TermKind: String, Sendable, Hashable, Codable {
    case vocabulary, industry
}

public enum MatchMethod: String, Sendable, Hashable, Codable {
    case exact, lemma, embedding
    /// Resolved by the Foundation Models interpreter (doc 08, 7.3).
    case model
}

/// A range in Characters of the original text.
public struct TextSpan: Sendable, Hashable, Codable {
    public let start: Int
    public let length: Int

    public init(start: Int, length: Int) {
        self.start = start
        self.length = length
    }
}

public struct MatchedTerm: Sendable, Hashable, Codable {
    public let id: String
    public let kind: TermKind
    public let modifier: Modifier
    public let span: TextSpan
    public let method: MatchMethod

    public init(id: String, kind: TermKind, modifier: Modifier, span: TextSpan, method: MatchMethod) {
        self.id = id
        self.kind = kind
        self.modifier = modifier
        self.span = span
        self.method = method
    }
}

public struct ParseResult: Sendable, Hashable, Codable {
    /// The original text.
    public let text: String
    /// In text order.
    public let matched: [MatchedTerm]
    /// Words that resolved to nothing (shown greyed out); stop words and modifiers are not listed.
    public let ignored: [TextSpan]

    public init(text: String, matched: [MatchedTerm], ignored: [TextSpan]) {
        self.text = text
        self.matched = matched
        self.ignored = ignored
    }
}

/// Turns topic text into vocabulary and industry IDs (doc 08, 7.1).
public protocol TopicInterpreter: Sendable {
    func interpret(_ text: String, data: TopicData) async -> ParseResult
}

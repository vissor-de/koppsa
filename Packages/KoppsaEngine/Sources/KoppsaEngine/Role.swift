/// The five roles a tone can take (doc 07, section 1; Highlight replaces Muted from doc 02).
public enum Role: String, Sendable, Hashable, Codable, CaseIterable {
    case background, surface, text, accent, highlight
}

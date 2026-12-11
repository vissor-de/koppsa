/// The RGB colour space a value is expressed in. Both use the sRGB transfer curve (doc 02, 3.1).
public enum Gamut: String, Sendable, Hashable, Codable, CaseIterable {
    case sRGB
    case displayP3
}

import Foundation
import KoppsaColor

/// The start door a palette came from.
public enum Source: Sendable, Hashable, Codable {
    case topic(text: String)
    case image(imageID: UUID, fileName: String)
    case library(paletteID: String)
    case seed(OKLCH)
    case harmony(structure: String, baseHue: Double)
    case manual
}

import Foundation

/// Where in an image a tone came from: x and y in 0...1 of the image's width and height (build step H9b).
public struct ImagePosition: Sendable, Hashable, Codable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Where a tone came from. Pixel region masks are not stored; they live in the extraction cache.
public enum Origin: Sendable, Hashable, Codable {
    /// `position` is the cluster's representative pixel; palettes saved before build step H9b decode with nil.
    case image(imageID: UUID, position: ImagePosition? = nil)
    case topic
    /// A built-in library palette, for example "kp-0117".
    case library(paletteID: String)
    case seed
    case harmony
    case manual
}

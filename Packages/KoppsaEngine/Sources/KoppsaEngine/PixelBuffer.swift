import KoppsaColor

/// An image in OKLab, as extraction sees it.
public struct LabImage: Sendable, Hashable, Codable {
    public let width: Int
    public let height: Int
    /// Row-major. nil = transparent (alpha < 0.5); ignored everywhere.
    public let pixels: [OKLab?]

    public init(width: Int, height: Int, pixels: [OKLab?]) {
        // Safe: ImageDecoder sizes the pixels width x height itself.
        precondition(width >= 0 && height >= 0 && pixels.count == width * height, "pixel count must be width x height")
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

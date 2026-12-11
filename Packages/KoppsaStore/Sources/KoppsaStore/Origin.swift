import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The origin thumbnail (doc 08, 5.2): origin.jpg, long edge at most 512 px, JPEG quality 0.8, sRGB.
/// Source images are never copied.
extension PaletteStore {
    public static let originMaxPixels = 512
    public static let originQuality = 0.8

    public func writeOrigin(_ image: CGImage, for id: UUID) throws {
        let folder = folder(id)
        guard Self.exists(folder) else { throw StoreError.notFound(id) }
        try writeAtomically(Self.originJPEG(image), to: folder.appendingPathComponent(Self.originName))
    }

    public func originURL(for id: UUID) -> URL? {
        let url = folder(id).appendingPathComponent(Self.originName)
        return Self.exists(url) ? url : nil
    }

    /// ImageIO scales (never up) and converts to sRGB while encoding.
    static func originJPEG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw StoreError.imageEncodingFailed }
        var options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: originQuality,
            kCGImageDestinationOptimizeColorForSharing: true,
        ]
        if max(image.width, image.height) > originMaxPixels {
            options[kCGImageDestinationImageMaxPixelSize] = originMaxPixels
        }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw StoreError.imageEncodingFailed }
        return data as Data
    }
}

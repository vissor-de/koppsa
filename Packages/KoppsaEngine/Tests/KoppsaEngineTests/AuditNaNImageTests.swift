import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor
import Testing
import UniformTypeIdentifiers
@testable import KoppsaEngine

/// Audit 1, S3: a float or HDR image holding NaN or infinite pixels goes through extraction without a trap; those
/// pixels are skipped entirely (as if transparent), the rest give finite tones.
@Suite struct AuditNaNImageTests {
    /// A 64 x 64 float RGBA image: the left half NaN or infinite, the right half a warm orange.
    static func floatImage(bad: Float) -> CGImage {
        let w = 64, h = 64
        var px = [Float](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if x < w / 2 {
                    px[i] = bad; px[i + 1] = x % 2 == 0 ? bad : 0.2; px[i + 2] = 0.1; px[i + 3] = 1
                } else {
                    px[i] = 0.9; px[i + 1] = 0.4; px[i + 2] = 0.1; px[i + 3] = 1
                }
            }
        }
        let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue
        let provider = CGDataProvider(data: Data(bytes: px, count: px.count * 4) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: w * 16,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)!
    }

    /// The same image as a float TIFF file, as a user would drop it.
    static func floatTIFF(bad: Float) throws -> Data {
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, floatImage(bad: bad), nil)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    @Test(arguments: [Float.nan, .infinity, -.infinity])
    func badPixelsAreSkippedAndTheRestExtract(_ bad: Float) throws {
        // Straight through the decoder's float stage.
        let buffer = ImageDecoder.FloatBuffer(width: 64, height: 64, rgba: {
            var px = [Float](repeating: 0, count: 64 * 64 * 4)
            for i in stride(from: 0, to: px.count, by: 4) {
                let x = (i / 4) % 64
                if x < 32 { px[i] = bad; px[i + 1] = bad; px[i + 2] = bad; px[i + 3] = 1 }
                else { px[i] = 0.9; px[i + 1] = 0.4; px[i + 2] = 0.1; px[i + 3] = 1 }
            }
            return px
        }())
        let image = ImageDecoder.stageTwo(buffer, longEdge: 32)
        let opaque = image.pixels.compactMap { $0 }
        #expect(!opaque.isEmpty && opaque.allSatisfy { $0.L.isFinite && $0.a.isFinite && $0.b.isFinite })
        #expect(image.pixels.filter { $0 == nil }.count >= image.pixels.count / 2 - image.height)
        // Through clustering and selection to hex.
        let tones = Extraction.select(Extraction.clusters(image, seed: 7), count: 5, imageID: UUID())
        #expect(!tones.isEmpty)
        for t in tones { #expect(t.color.L.isFinite && t.color.hex.count == 7) }
    }

    @Test(arguments: [Float.nan, .infinity])
    func aFloatTIFFWithBadPixelsDecodesAndExtracts(_ bad: Float) throws {
        let decoded = try ImageDecoder.decode(try Self.floatTIFF(bad: bad))
        let opaque = decoded.image.pixels.compactMap { $0 }
        #expect(opaque.allSatisfy { $0.L.isFinite && $0.a.isFinite && $0.b.isFinite })
        let tones = Extraction.select(Extraction.clusters(decoded.image, seed: 7), count: 5, imageID: UUID())
        for t in tones { #expect(t.color.hex.hasPrefix("#")) }
    }
}

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import KoppsaEngine

/// In-memory PNGs for decoder tests.
enum TestImages {
    /// RGBA bytes, row-major from the top, straight (non-premultiplied) alpha.
    static func png(width: Int, height: Int, rgba: (Int, Int) -> (UInt8, UInt8, UInt8, UInt8)) -> Data {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b, a) = rgba(x, y)
                let i = (y * width + x) * 4
                // Premultiply for the bitmap context.
                bytes[i] = UInt8((Int(r) * Int(a) + 127) / 255)
                bytes[i + 1] = UInt8((Int(g) * Int(a) + 127) / 255)
                bytes[i + 2] = UInt8((Int(b) * Int(a) + 127) / 255)
                bytes[i + 3] = a
            }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let image: CGImage = bytes.withUnsafeMutableBytes { buffer in
            let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            return ctx.makeImage()!
        }
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        precondition(CGImageDestinationFinalize(dest))
        return data as Data
    }

    static func hexBytes(_ hex: String) -> (UInt8, UInt8, UInt8, UInt8) {
        let v = UInt32(hex.dropFirst(), radix: 16)!
        return (UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF), 255)
    }

    static func fujiData() throws -> Data {
        let url = try #require(Bundle.module.url(forResource: "fuji", withExtension: "jpg", subdirectory: "Resources"))
        return try Data(contentsOf: url)
    }
}

import CoreGraphics
import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct ImageDecoderTests {
    @Test func decodeKeepsTheThumbnail() throws {
        let data = try TestImages.fujiData()
        let decoded = try ImageDecoder.decode(data)
        #expect(decoded.image == (try ImageDecoder.labImage(from: data)))
        #expect(max(decoded.thumbnail.width, decoded.thumbnail.height) <= ImageDecoder.thumbnailLongEdge)
        #expect(Double(decoded.thumbnail.width) / Double(decoded.thumbnail.height)
                    == Double(decoded.image.width) / Double(decoded.image.height))
    }

    @Test func twoByTwoColoursSurvive() throws {
        let hexes = ["#FF0000", "#00FF00", "#0000FF", "#FFFFFF"]
        let data = TestImages.png(width: 2, height: 2) { x, y in TestImages.hexBytes(hexes[y * 2 + x]) }
        let image = try ImageDecoder.labImage(from: data)
        #expect(image.width == 2 && image.height == 2)
        for (i, hex) in hexes.enumerated() {
            let expected = try #require(OKLCH(hex: hex))
            let lab = try #require(image.pixels[i])
            let got = OKLCH(lab)
            print("\(hex): decoded \(got), expected \(expected)")
            #expect(abs(got.L - expected.L) <= 0.001, "\(hex) L \(got.L) vs \(expected.L)")
            #expect(abs(got.C - expected.C) <= 0.001, "\(hex) C \(got.C) vs \(expected.C)")
            if expected.hasHue {
                #expect(abs(Hue.difference(from: expected.h, to: got.h)) <= 0.1, "\(hex) h \(got.h) vs \(expected.h)")
            }
        }
    }

    @Test func transparentHalfIsNil() throws {
        let data = TestImages.png(width: 4, height: 4) { x, _ in x < 2 ? (0, 0, 0, 0) : (200, 120, 40, 255) }
        let image = try ImageDecoder.labImage(from: data)
        #expect(image.width == 4 && image.height == 4)
        for y in 0..<4 {
            for x in 0..<4 {
                let p = image.pixels[y * 4 + x]
                if x < 2 { #expect(p == nil, "pixel \(x),\(y)") } else { #expect(p != nil, "pixel \(x),\(y)") }
            }
        }
    }

    @Test func downsamplesToLongEdge() throws {
        let data = TestImages.png(width: 1000, height: 500) { x, y in (UInt8(x % 256), UInt8(y % 256), 90, 255) }
        let image = try ImageDecoder.labImage(from: data)
        #expect(image.width == 320 && image.height == 160)
        #expect(image.pixels.allSatisfy { $0 != nil })
    }

    @Test func neverUpscales() throws {
        let data = TestImages.png(width: 40, height: 30) { _, _ in (10, 20, 30, 255) }
        let image = try ImageDecoder.labImage(from: data)
        #expect(image.width == 40 && image.height == 30)
    }

    @Test func randomBytesAreUnreadable() {
        var rng = SplitMix64(seed: 1)
        let bytes = Data((0..<4096).map { _ in UInt8(truncatingIfNeeded: rng.next()) })
        #expect(throws: ImageDecoder.DecodeError.unreadable) { try ImageDecoder.labImage(from: bytes) }
    }

    @Test func emptyDataIsUnreadable() {
        #expect(throws: ImageDecoder.DecodeError.unreadable) { try ImageDecoder.labImage(from: Data()) }
    }

    @Test func pdfFirstPageRenders() throws {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 100)
        let consumer = CGDataConsumer(data: data)!
        let ctx = CGContext(consumer: consumer, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(srgbRed: 0.1, green: 0.3, blue: 0.7, alpha: 1))
        ctx.fill(box)
        ctx.endPDFPage()
        ctx.closePDF()
        let image = try ImageDecoder.labImage(from: data as Data)
        #expect(image.width == 320 && image.height == 160)
        let centre = try #require(image.pixels[80 * 320 + 160])
        let expected = OKLCH(RGB(r: 0.1, g: 0.3, b: 0.7))
        #expect(abs(OKLCH(centre).L - expected.L) <= 0.002)
    }
}

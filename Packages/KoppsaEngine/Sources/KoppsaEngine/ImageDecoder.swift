import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor

/// Decodes image data into the OKLab image that extraction works on (doc 02, 4.1; doc 08, 6.2).
public enum ImageDecoder: Sendable, Hashable {
    public enum DecodeError: Error, Equatable, Sendable {
        case unreadable
        case noImage
    }

    /// Long edge of the stage-1 thumbnail.
    public static let thumbnailLongEdge = 1280

    /// Decodes PNG, JPEG, HEIC, TIFF or WebP through ImageIO, or the first page of a PDF,
    /// then downsamples in linear Display P3 so the long edge is at most `longEdge`. Never upscales.
    public static func labImage(from data: Data, longEdge: Int = 320) throws -> LabImage {
        try decode(data, longEdge: longEdge).image
    }

    /// The stage-1 thumbnail (long edge at most 1280, orientation applied) and the OKLab image made from it.
    /// The Image door shows the thumbnail and writes the origin from it, so the file is decoded once.
    public struct Decoded: @unchecked Sendable {
        public let thumbnail: CGImage
        public let image: LabImage
    }

    public static func decode(_ data: Data, longEdge: Int = 320) throws -> Decoded {
        let thumbnail = try stageOne(data)
        let buffer = try linearDisplayP3(thumbnail)
        return Decoded(thumbnail: thumbnail, image: stageTwo(buffer, longEdge: longEdge))
    }

    // MARK: - Stage 1: a thumbnail with a long edge of at most 1280

    static func stageOne(_ data: Data) throws -> CGImage {
        if data.starts(with: Array("%PDF".utf8)) {
            return try renderPDF(data)
        }
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetType(source) != nil
        else { throw DecodeError.unreadable }
        guard CGImageSourceGetCount(source) > 0 else { throw DecodeError.noImage }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: thumbnailLongEdge,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw DecodeError.noImage
        }
        return image
    }

    /// Renders the first PDF page so its long edge is `longEdge` (1280 for the stage-1 thumbnail).
    public static func renderPDF(_ data: Data, longEdge: Int = thumbnailLongEdge) throws -> CGImage {
        guard let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider)
        else { throw DecodeError.unreadable }
        guard document.numberOfPages >= 1, let page = document.page(at: 1) else { throw DecodeError.noImage }
        let box = page.getBoxRect(.mediaBox)
        guard box.width > 0, box.height > 0 else { throw DecodeError.noImage }
        let scale = Double(longEdge) / Double(max(box.width, box.height))
        let width = max(1, Int((box.width * scale).rounded()))
        let height = max(1, Int((box.height * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw DecodeError.unreadable }
        ctx.scaleBy(x: CGFloat(width) / box.width, y: CGFloat(height) / box.height)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        ctx.drawPDFPage(page)
        guard let image = ctx.makeImage() else { throw DecodeError.noImage }
        return image
    }

    // MARK: - Conversion to linear Display P3 float

    /// Premultiplied RGBA in extended linear Display P3, row-major from the top.
    struct FloatBuffer {
        let width: Int
        let height: Int
        let rgba: [Float]
    }

    static func linearDisplayP3(_ image: CGImage) throws -> FloatBuffer {
        let width = image.width, height = image.height
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) else {
            throw DecodeError.noImage
        }
        var rgba = [Float](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            let info = CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.floatComponents.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 32,
                bytesPerRow: width * 16, space: space, bitmapInfo: info)
            else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw DecodeError.unreadable }
        return FloatBuffer(width: width, height: height, rgba: rgba)
    }

    // MARK: - Stage 2: exact area average in linear light

    /// For each output index along one axis, the source indices it covers and their overlap.
    static func areaWeights(source: Int, target: Int) -> [[(index: Int, weight: Double)]] {
        let scale = Double(source) / Double(target)
        return (0..<target).map { i in
            let start = Double(i) * scale, end = Double(i + 1) * scale
            var cells = [(index: Int, weight: Double)]()
            var s = Int(start.rounded(.down))
            while Double(s) < end, s < source {
                let overlap = min(end, Double(s + 1)) - max(start, Double(s))
                if overlap > 0 { cells.append((s, overlap)) }
                s += 1
            }
            return cells
        }
    }

    static func stageTwo(_ buffer: FloatBuffer, longEdge: Int) -> LabImage {
        let sw = buffer.width, sh = buffer.height
        let long = max(1, min(longEdge, max(sw, sh)))
        let (tw, th): (Int, Int)
        if sw >= sh {
            tw = long
            th = max(1, Int((Double(sh) * Double(long) / Double(sw)).rounded()))
        } else {
            th = long
            tw = max(1, Int((Double(sw) * Double(long) / Double(sh)).rounded()))
        }
        let xs = areaWeights(source: sw, target: tw)
        let ys = areaWeights(source: sh, target: th)

        // Horizontal pass: premultiplied sums per source row and output column.
        var rows = [Double](repeating: 0, count: sh * tw * 4)
        buffer.rgba.withUnsafeBufferPointer { src in
            for y in 0..<sh {
                for (x, cells) in xs.enumerated() {
                    var r = 0.0, g = 0.0, b = 0.0, a = 0.0
                    for (sx, w) in cells {
                        let i = (y * sw + sx) * 4
                        // A float or HDR pixel holding NaN or infinity is skipped, as if transparent (audit 1, S3).
                        guard src[i].isFinite, src[i + 1].isFinite, src[i + 2].isFinite, src[i + 3].isFinite else {
                            continue
                        }
                        r += Double(src[i]) * w
                        g += Double(src[i + 1]) * w
                        b += Double(src[i + 2]) * w
                        a += Double(src[i + 3]) * w
                    }
                    let o = (y * tw + x) * 4
                    rows[o] = r; rows[o + 1] = g; rows[o + 2] = b; rows[o + 3] = a
                }
            }
        }

        // Vertical pass, normalise by covered area, un-premultiply, convert.
        var pixels = [OKLab?]()
        pixels.reserveCapacity(tw * th)
        for (y, cellsY) in ys.enumerated() {
            let areaY = cellsY.reduce(0) { $0 + $1.weight }
            for (x, cellsX) in xs.enumerated() {
                let area = areaY * cellsX.reduce(0) { $0 + $1.weight }
                var r = 0.0, g = 0.0, b = 0.0, a = 0.0
                for (sy, w) in cellsY {
                    let i = (sy * tw + x) * 4
                    r += rows[i] * w
                    g += rows[i + 1] * w
                    b += rows[i + 2] * w
                    a += rows[i + 3] * w
                }
                a /= area
                guard a >= 0.5, r.isFinite, g.isFinite, b.isFinite else { pixels.append(nil); continue }
                let scale = 1 / (area * a)  // averaged premultiplied colour divided by averaged alpha
                let linear = LinearRGB(r: r * scale, g: g * scale, b: b * scale, gamut: .displayP3)
                pixels.append(OKLab(linear))
            }
        }
        return LabImage(width: tw, height: th, pixels: pixels)
    }
}

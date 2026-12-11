import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
import UniformTypeIdentifiers

/// The photo's working copy for the Image door (C20, C25, C26): the file decoded once with its long side at most
/// 4096 px (a PDF's first page rendered at 3000), turned upright as the extraction's thumbnail is (EXIF orientation
/// applied), and converted by Core Graphics from the file's embedded profile into Display P3. The photo is drawn
/// from the same bytes, so one copy is held. A sample is the mean of a square of pixels, averaged in linear light
/// and read back as OKLCH.
final class ImageSampler: @unchecked Sendable {
    /// The working copy's longest side.
    static let maxLongSide = 4096
    /// A PDF's first page is rendered with this long side.
    static let pdfLongSide = 3000
    /// The analysis size the 5 x 5 square is measured at (doc 02 4.8).
    static let analysisLongSide = 320
    /// Pixels either side of the centre at the analysis size: 2 gives the 5 x 5 square.
    static let reach = 2

    let width: Int
    let height: Int
    /// Display P3 RGBA, 8 bits a channel, premultiplied (opaque photos keep their values).
    private let pixels: Data
    /// The photo as drawn, over the same bytes.
    let image: CGImage

    /// Draws `image` into Display P3 (Core Graphics converts from the image's own colour space).
    init?(image source: CGImage) {
        let w = source.width, h = source.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.displayP3) else { return nil }
        var buffer = Data(count: w * h * 4)
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: info) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn, let provider = CGDataProvider(data: buffer as CFData),
              let drawnImage = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                       space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider,
                                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        width = w
        height = h
        pixels = buffer
        image = drawnImage
    }

    /// The file at `url`, upright, its long side at most 4096 (never upscaled). Nil when it cannot be read.
    static func load(_ url: URL) -> ImageSampler? {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        guard let decoded = decode(url) else { return nil }
        return ImageSampler(image: decoded)
    }

    /// The working copy's pixels before conversion: one decode, released once drawn.
    static func decode(_ url: URL) -> CGImage? {
        let isPDF = UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true
            || (try? FileHandle(forReadingFrom: url).read(upToCount: 4)) == Data("%PDF".utf8)
        if isPDF {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            return try? ImageDecoder.renderPDF(data, longEdge: pdfLongSide)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let w = props?[kCGImagePropertyPixelWidth] as? Int ?? 0, h = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
        // A file that gives no pixel size is read at the most the working copy holds.
        let long = max(w, h) > 0 ? min(max(w, h), maxLongSide) : maxLongSide
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: long,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: false,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Pixels either side of the centre for `area`: none for 1 px; for 5 px the 5 x 5 square at the analysis size,
    /// scaled to the working copy (at least 5 x 5).
    func reach(for area: PickArea) -> Int {
        guard area == .area else { return 0 }
        let side = Double(Self.reach * 2 + 1) * Double(max(width, height)) / Double(Self.analysisLongSide)
        return max(Self.reach, Int(((side - 1) / 2).rounded()))
    }

    /// The pixel under a point given in 0...1 of the image's width and height (y down), kept inside the image.
    func pixel(at p: CGPoint) -> (x: Int, y: Int) {
        let x = Int((min(max(p.x, 0), 1) * CGFloat(width)).rounded(.down))
        let y = Int((min(max(p.y, 0), 1) * CGFloat(height)).rounded(.down))
        return (min(x, width - 1), min(y, height - 1))
    }

    private static let linearTable: [Double] = (0...255).map { linear(Double($0) / 255) }

    /// The colour at `p` (0...1, y down): the mean of the square round it (cut at the image's edges), in linear
    /// Display P3, encoded again and read as OKLCH.
    func sample(at p: CGPoint, area: PickArea = .area) -> OKLCH {
        let c = pixel(at: p)
        let r = reach(for: area)
        // Row 0 in the bitmap's memory is the image's top row (the context draws the image upright).
        var sum = (r: 0.0, g: 0.0, b: 0.0)
        var n = 0.0
        pixels.withUnsafeBytes { raw in
            let px = raw.bindMemory(to: UInt8.self)
            for y in max(0, c.y - r)...min(height - 1, c.y + r) {
                for x in max(0, c.x - r)...min(width - 1, c.x + r) {
                    let i = (y * width + x) * 4
                    let alpha = px[i + 3]
                    guard alpha > 0 else { continue }
                    if alpha == 255 {
                        sum.r += Self.linearTable[Int(px[i])]
                        sum.g += Self.linearTable[Int(px[i + 1])]
                        sum.b += Self.linearTable[Int(px[i + 2])]
                    } else {
                        let a = Double(alpha) / 255
                        sum.r += Self.linear(Double(px[i]) / 255 / a)
                        sum.g += Self.linear(Double(px[i + 1]) / 255 / a)
                        sum.b += Self.linear(Double(px[i + 2]) / 255 / a)
                    }
                    n += 1
                }
            }
        }
        guard n > 0 else { return OKLCH(L: 0, C: 0, h: 0) }
        let rgb = RGB(r: Self.encoded(sum.r / n), g: Self.encoded(sum.g / n), b: Self.encoded(sum.b / n), gamut: .displayP3)
        return OKLCH(rgb)
    }

    /// C42: which of `tones` each cell of a grid over the photo is nearest (OKLab), the grid's long side `longSide`
    /// cells, each cell read at its centre pixel. Row 0 is the photo's top.
    func regions(nearest tones: [OKLab], longSide: Int = 160) -> RegionMap? {
        guard !tones.isEmpty, tones.count < 255 else { return nil }
        let scale = Double(max(width, height)) / Double(max(longSide, 1))
        let w = max(1, Int((Double(width) / scale).rounded())), h = max(1, Int((Double(height) / scale).rounded()))
        var labels = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let c = sample(at: CGPoint(x: (Double(x) + 0.5) / Double(w), y: (Double(y) + 0.5) / Double(h)), area: .point)
                let lab = c.lab
                var best = 0, bestD = Double.infinity
                for (k, t) in tones.enumerated() {
                    let d = lab.distance(to: t)
                    if d < bestD { bestD = d; best = k }
                }
                labels[y * w + x] = UInt8(best)
            }
        }
        return RegionMap(width: w, height: h, labels: labels)
    }

    /// Display P3 uses the sRGB transfer curve.
    static func linear(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    static func encoded(_ v: Double) -> Double {
        let v = min(max(v, 0), 1)
        return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}

/// C42: the photo's grid of nearest tones (ImageSampler.regions), and a tone's mask from it.
struct RegionMap: Sendable, Hashable {
    let width: Int
    let height: Int
    let labels: [UInt8]

    /// The cells of tone `index`.
    func count(_ index: Int) -> Int { labels.filter { Int($0) == index }.count }

    /// A mask the size of the grid, opaque where the photo is NOT tone `index` (that is what is dimmed), clear
    /// where it is.
    func outsideMask(_ index: Int) -> CGImage? {
        let bytes = labels.map { Int($0) == index ? UInt8(0) : UInt8(255) }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

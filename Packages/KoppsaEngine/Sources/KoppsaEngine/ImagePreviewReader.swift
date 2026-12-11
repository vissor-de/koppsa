import CoreGraphics
import Dispatch
import Foundation
import ImageIO

/// An image file's size and a small picture of it, from its header where the file has one (a file without an
/// embedded thumbnail is decoded whole, which can take seconds for a very large PNG, TIFF or PDF).
///
/// Audit 1, S33: it must never run on the main thread. In debug builds and tests a main-thread call traps at once;
/// release builds are unchanged.
public enum ImagePreviewReader {
    /// Traps (debug builds only) when called on the main thread.
    @inline(__always) public static func requireOffMain() {
        #if DEBUG
        dispatchPrecondition(condition: .notOnQueue(.main))
        #endif
    }

    /// The pixel size from the header, and a picture whose long edge is at most `maxPixelSize` of that size.
    public static func read(_ url: URL, maxPixelSize: (CGSize?) -> Double) -> (pixelSize: CGSize?, image: CGImage?) {
        requireOffMain()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return (nil, nil) }
        var size: CGSize?
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
            size = CGSize(width: w, height: h)
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize(size)]
        return (size, CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
    }
}

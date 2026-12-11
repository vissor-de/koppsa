import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// K0: does setting the desktop picture work from the signed, sandboxed app? Behind the app's hidden launch argument
/// `-KoppsaDesktopProbe` (docs/notes/wallpaper-k0.md): sets a small test image on every screen, reads it back,
/// puts each screen's own picture and options back, and writes what happened as JSON. Kept for support.
public enum WallpaperProbe {
    public static let argument = "-KoppsaDesktopProbe"

    public struct ScreenResult: Codable, Sendable, Equatable {
        public var name: String
        public var pixelWidth: Int
        public var pixelHeight: Int
        /// The picture this screen showed before the probe, so it can be put back by hand if the restore failed.
        public var originalURL: String?
        public var setOK: Bool
        public var error: String?
        public var readBackOK: Bool
        /// What desktopImageURL(for:) returned after the set (nil when it returned nothing).
        public var readBackURL: String?
        public var restoredOK: Bool
        public var restoreError: String?
        /// What desktopImageURL(for:) returned after the restore.
        public var restoredURL: String?
    }

    public struct Result: Codable, Sendable, Equatable {
        public var macOS: String
        public var date: Date
        public var sandboxed: Bool
        public var screens: [ScreenResult]
        public var probeFolderDeleted: Bool
    }

    /// `Application Support/Koppsa/Wallpapers` (inside the app's container when sandboxed).
    public static func wallpapersFolder() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return support.appendingPathComponent("Koppsa/Wallpapers", isDirectory: true)
    }

    /// Runs the probe and writes `probe-result.json` into `folder`. Blocks for about a second; no window.
    @MainActor @discardableResult
    public static func run(folder: URL, wait: TimeInterval = 1) throws -> Result {
        let fm = FileManager.default
        let probeFolder = folder.appendingPathComponent("_probe", isDirectory: true)
        try fm.createDirectory(at: probeFolder, withIntermediateDirectories: true)
        let image = probeFolder.appendingPathComponent("probe.png")
        try writeTestImage(to: image)

        let workspace = NSWorkspace.shared
        let screens = NSScreen.screens
        // 1. What every screen shows now, kept to put back.
        let originals = screens.map { (url: workspace.desktopImageURL(for: $0), options: workspace.desktopImageOptions(for: $0)) }
        var results = screens.enumerated().map { i, s in
            let scale = s.backingScaleFactor
            return ScreenResult(name: s.localizedName, pixelWidth: Int(s.frame.width * scale),
                                pixelHeight: Int(s.frame.height * scale), originalURL: originals[i].url?.path,
                                setOK: false, error: nil, readBackOK: false, readBackURL: nil, restoredOK: false,
                                restoreError: nil, restoredURL: nil)
        }
        // 3, 4. Set the test image and read it back.
        for (i, screen) in screens.enumerated() {
            do {
                try workspace.setDesktopImageURL(image, for: screen, options: originals[i].options ?? [:])
                results[i].setOK = true
            } catch {
                results[i].error = String(describing: error)
            }
            // The system applies the picture a moment later: desktopImageURL(for:) gives the old one until then.
            let back = settle { workspace.desktopImageURL(for: screen) } until: { same($0, image) }
            results[i].readBackURL = back?.absoluteString
            results[i].readBackOK = same(back, image)
        }
        // 5. A second on screen, then each screen's own picture and options back.
        RunLoop.current.run(until: Date().addingTimeInterval(wait))
        for (i, screen) in screens.enumerated() {
            guard let url = originals[i].url else {
                results[i].restoreError = "No picture was read before the probe"
                continue
            }
            do {
                try workspace.setDesktopImageURL(url, for: screen, options: originals[i].options ?? [:])
            } catch {
                results[i].restoreError = String(describing: error)
            }
            let back = settle { workspace.desktopImageURL(for: screen) } until: { same($0, url) }
            results[i].restoredURL = back?.absoluteString
            results[i].restoredOK = same(back, url)
        }
        // 6. The test image goes only when every screen has its own picture back.
        var deleted = false
        if !results.isEmpty, results.allSatisfy(\.restoredOK) {
            try? fm.removeItem(at: probeFolder)
            deleted = !fm.fileExists(atPath: probeFolder.path)
        }
        // 7. The result.
        let result = Result(macOS: ProcessInfo.processInfo.operatingSystemVersionString, date: Date(),
                            sandboxed: ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil,
                            screens: results, probeFolderDeleted: deleted)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(result).write(to: folder.appendingPathComponent("probe-result.json"), options: .atomic)
        return result
    }

    /// Reads `value` until `done` holds, for up to `timeout` seconds (the run loop turns meanwhile); the last read.
    @MainActor static func settle(timeout: TimeInterval = 5, _ value: () -> URL?, until done: (URL?) -> Bool) -> URL? {
        let end = Date().addingTimeInterval(timeout)
        var v = value()
        while !done(v), Date() < end {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            v = value()
        }
        return v
    }

    static func same(_ a: URL?, _ b: URL) -> Bool {
        guard let a else { return false }
        return a.standardizedFileURL.resolvingSymlinksInPath().path == b.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// A 256 x 256 PNG, two flat tones split on the diagonal.
    static func writeTestImage(to url: URL) throws {
        let size = 256
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw ProbeError.render }
        context.setFillColor(CGColor(srgbRed: 0.12, green: 0.25, blue: 0.71, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        context.setFillColor(CGColor(srgbRed: 0.99, green: 0.67, blue: 0.14, alpha: 1))
        context.move(to: .zero)
        context.addLine(to: CGPoint(x: size, y: 0))
        context.addLine(to: CGPoint(x: size, y: size))
        context.closePath()
        context.fillPath()
        guard let image = context.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw ProbeError.render }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw ProbeError.render }
    }

    enum ProbeError: Error { case render }
}

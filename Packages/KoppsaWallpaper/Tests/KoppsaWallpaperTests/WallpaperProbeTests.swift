import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import KoppsaWallpaper

/// The probe's parts that do not touch the desktop (the probe itself runs only from the installed app).
final class WallpaperProbeTests: XCTestCase {
    func testTheTestImageIsA256PNG() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-k0-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("probe.png")
        try WallpaperProbe.writeTestImage(to: url)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.png")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 256)
        XCTAssertEqual(image.height, 256)
    }

    func testURLsAreComparedAsFiles() {
        let a = URL(fileURLWithPath: "/tmp/a b/probe.png")
        XCTAssertTrue(WallpaperProbe.same(URL(string: "file:///tmp/a%20b/probe.png"), a))
        XCTAssertFalse(WallpaperProbe.same(nil, a))
        XCTAssertFalse(WallpaperProbe.same(URL(fileURLWithPath: "/tmp/other.png"), a))
    }

    func testTheArgumentIsTheDocumentedOne() {
        XCTAssertEqual(WallpaperProbe.argument, "-KoppsaDesktopProbe")
    }

    /// A result decodes as it was written (support reads probe-result.json).
    func testTheResultRoundTrips() throws {
        let r = WallpaperProbe.Result(macOS: "27.0.1", date: Date(timeIntervalSince1970: 0), sandboxed: true, screens: [
            .init(name: "Built-in", pixelWidth: 4112, pixelHeight: 2658, originalURL: "/x.jpg", setOK: true, error: nil,
                  readBackOK: true, readBackURL: "file:///p.png", restoredOK: true, restoreError: nil,
                  restoredURL: "file:///x.jpg")], probeFolderDeleted: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try d.decode(WallpaperProbe.Result.self, from: e.encode(r)), r)
    }
}

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import KoppsaEngine

/// Audit 1, S33: the image preview reader never runs on the main thread. A main-thread call traps (debug builds and
/// tests), checked in a child process so the trap does not take down the run.
@Suite struct AuditRisks2Tests {
    @Test func s33ThePreviewReaderTrapsOnTheMainThread() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                _ = ImagePreviewReader.read(URL(fileURLWithPath: "/nonexistent/huge.png")) { _ in 440 }
            }
        }
    }

    @Test func s33ThePreviewReaderReadsOffTheMainThread() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-s33-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try #require(CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), nil)
        #expect(CGImageDestinationFinalize(dest))
        let read = await Task.detached { ImagePreviewReader.read(url) { _ in 60 } }.value
        #expect(read.pixelSize == CGSize(width: 300, height: 200))
        #expect(read.image.map { max($0.width, $0.height) } == 60)
    }
}

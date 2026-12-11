import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import KoppsaStore

@Suite struct OriginTests {
    typealias F = StoreFixtures

    static func image(width: Int, height: Int, space: CFString = CGColorSpace.displayP3) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: space)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0.8, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.1, green: 0.2, blue: 0.7, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        return context.makeImage()!
    }

    static func read(_ url: URL) -> (type: String, image: CGImage)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (type as String, image)
    }

    // g) 2000×1000 becomes 512×256, 300×200 stays; the file is an sRGB JPEG.
    @Test func thumbnails() async throws {
        let root = F.root()
        let store = F.store(root)
        let big = try await F.create(store, name: "Big")
        let small = try await F.create(store, name: "Small")
        #expect(await store.originURL(for: big.id) == nil)

        try await store.writeOrigin(Self.image(width: 2000, height: 1000), for: big.id)
        try await store.writeOrigin(Self.image(width: 300, height: 200, space: CGColorSpace.sRGB), for: small.id)

        let bigURL = try #require(await store.originURL(for: big.id))
        #expect(bigURL.lastPathComponent == "origin.jpg")
        let b = try #require(Self.read(bigURL))
        #expect(b.type == "public.jpeg")
        #expect(b.image.width == 512 && b.image.height == 256)
        #expect(b.image.colorSpace?.name == CGColorSpace.sRGB)
        let header = try Data(contentsOf: bigURL).prefix(3)
        #expect(header == Data([0xFF, 0xD8, 0xFF]))

        let smallURL = try #require(await store.originURL(for: small.id))
        let s = try #require(Self.read(smallURL))
        #expect(s.type == "public.jpeg")
        #expect(s.image.width == 300 && s.image.height == 200)
        #expect(s.image.colorSpace?.name == CGColorSpace.sRGB)

        // Tall images scale by their long edge.
        try await store.writeOrigin(Self.image(width: 600, height: 1200), for: small.id)
        let t = try #require(Self.read(smallURL))
        #expect(t.image.width == 256 && t.image.height == 512)

        // Only the thumbnail is in the folder.
        let files = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Palettes/\(big.id.uuidString)").path)
        #expect(files.sorted() == ["origin.jpg", "palette.json"])
        await #expect(throws: StoreError.notFound(F.id(5))) {
            try await store.writeOrigin(Self.image(width: 10, height: 10), for: F.id(5))
        }
        try? FileManager.default.removeItem(at: root)
    }
}

import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step H9b: each extracted tone keeps where its cluster sits in the image.
@Suite struct ImagePositionTests {
    static let imageID = UUID(uuidString: "22222222-3333-4444-5555-666666666666")!

    @Test func fujiStoresAPositionForEveryTone() throws {
        let image = try ImageDecoder.labImage(from: TestImages.fujiData())
        let set = Extraction.clusters(image, seed: 42)
        let tones = Extraction.select(set, count: 5, imageID: Self.imageID)
        #expect(tones.count == 5)
        for t in tones {
            guard case let .image(id, position) = t.origin else { Issue.record("origin \(t.origin)"); continue }
            #expect(id == Self.imageID)
            let p = try #require(position)
            #expect((0...1).contains(p.x) && (0...1).contains(p.y), "\(p)")
            // The position is one of the cluster's own pixels.
            let cluster = try #require(set.clusters.first { Extraction.toneID(seed: 42, clusterIndex: $0.index) == t.id })
            let px = Int(p.x * Double(set.width)), py = Int(p.y * Double(set.height))
            #expect(cluster.mask[py * set.width + px])
        }
    }

    @Test func positionIsTheClusterCentreOrItsNearestPixel() {
        // A 4 × 2 image: a ring-like cluster whose centre pixel is not its own.
        var mask = [Bool](repeating: false, count: 8)
        mask[0] = true; mask[3] = true
        let c = Cluster(index: 0, centroid: OKLab(L: 0.5, a: 0, b: 0), pixelCount: 2, coverage: 0.25,
                        compactness: 0.5, salience: 0, mask: mask)
        let p = Extraction.position(of: c, width: 4, height: 2)
        #expect(p == ImagePosition(x: 0.125, y: 0.25))
        mask = [false, true, true, true, false, false, false, false]
        let d = Cluster(index: 0, centroid: OKLab(L: 0.5, a: 0, b: 0), pixelCount: 3, coverage: 0.375,
                        compactness: 1, salience: 0, mask: mask)
        #expect(Extraction.position(of: d, width: 4, height: 2) == ImagePosition(x: 0.625, y: 0.25))
    }

    @Test func olderPalettesDecodeWithoutAPosition() throws {
        let id = Fixtures.fujiDawnImageID.uuidString
        let json = #"{"image":{"imageID":"\#(id)"}}"#
        let origin = try JSONDecoder().decode(Origin.self, from: Data(json.utf8))
        #expect(origin == .image(imageID: Fixtures.fujiDawnImageID, position: nil))
        // A whole palette saved before this step: its tones' origins have no position.
        let saved = try JSONEncoder().encode(Fixtures.fujiDawn)
        let old = String(decoding: saved, as: UTF8.self)
        #expect(!old.contains("position"))
        let decoded = try JSONDecoder().decode(Palette.self, from: saved)
        for t in decoded.tones {
            guard case let .image(_, position) = t.origin else { Issue.record("origin"); continue }
            #expect(position == nil)
        }
    }

    @Test func positionRoundTrips() throws {
        let origin = Origin.image(imageID: Self.imageID, position: ImagePosition(x: 0.25, y: 0.75))
        let data = try JSONEncoder().encode(origin)
        #expect(try JSONDecoder().decode(Origin.self, from: data) == origin)
    }
}

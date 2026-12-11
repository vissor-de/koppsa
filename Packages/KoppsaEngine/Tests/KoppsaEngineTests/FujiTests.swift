import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct FujiTests {
    @Test func fujiPhotoGivesBlueWithSunriseAccent() throws {
        let image = try ImageDecoder.labImage(from: TestImages.fujiData())
        print("fuji.jpg decoded to \(image.width) x \(image.height)")
        let set = Extraction.clusters(image, seed: 42)
        let tones = Extraction.select(set, count: 5, imageID: Fixtures.fujiDawnImageID)
        for t in tones {
            print(String(format: "Fuji tone %@  L %.4f C %.4f h %.2f  weight %.4f  salience %.3f",
                         t.hex, t.color.L, t.color.C, t.color.h, t.weight, t.salience))
        }
        #expect(tones.count == 5)
        let top = try #require(tones.max { $0.weight < $1.weight })
        #expect(top.color.h >= 240 && top.color.h <= 285, "dominant hue \(top.color.h)")
        let accent = tones.first {
            $0.color.h >= 40 && $0.color.h <= 90 && $0.color.C >= 0.10 && $0.salience >= 0.6 && $0.weight <= 0.10
        }
        #expect(accent != nil, "no sunrise accent")
        #expect(abs(tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
    }

    @Test func fujiTonesSpanLightness() throws {
        let image = try ImageDecoder.labImage(from: TestImages.fujiData())
        let tones = Extraction.select(Extraction.clusters(image, seed: 42), count: 5, imageID: Fixtures.fujiDawnImageID)
        let L = tones.map(\.color.L)
        let range = L.max()! - L.min()!
        print("Fuji lightness range: \(range)")
        #expect(range >= 0.40)
    }
}

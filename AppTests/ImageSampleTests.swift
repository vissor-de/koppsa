import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import Koppsa

/// The Image door's photo, sample dots and Pick spot: the whole photo fitted, dots and labels inside it, samples
/// read from the source pixels, drags kept as one change, and pick mode. Nothing is put on screen.
@MainActor @Suite(.serialized) struct ImageSampleTests {
    // MARK: Fit

    @Test func thePhotoIsFittedWholeAndCentred() {
        let photo = CGSize(width: 4000, height: 3000)
        for box in [CGSize(width: 800, height: 400), CGSize(width: 600, height: 900), CGSize(width: 1044, height: 300)] {
            let r = ImageFit.rect(image: photo, in: box)
            // Whole: the photo's own shape, inside the box, touching it on one axis (the largest that fits).
            #expect(abs(r.width / r.height - 4.0 / 3) < 1e-9)
            #expect(r.minX >= -1e-9 && r.minY >= -1e-9 && r.maxX <= box.width + 1e-9 && r.maxY <= box.height + 1e-9)
            #expect(abs(r.width - box.width) < 1e-9 || abs(r.height - box.height) < 1e-9)
            // Centred.
            #expect(abs(r.midX - box.width / 2) < 1e-9 && abs(r.midY - box.height / 2) < 1e-9)
        }
        #expect(ImageFit.rect(image: photo, in: .zero) == .zero)
    }

    @Test func dotsShowTheirWholeRingAndLabelsStayInside() {
        let rect = CGRect(x: 100, y: 0, width: 400, height: 300)
        let d: CGFloat = 18
        for p in [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0),
                  CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.99, y: 0.01)] {
            let c = ImageFit.dot(p, diameter: d, in: rect)
            #expect(c.x - d / 2 >= rect.minX - 1e-9 && c.x + d / 2 <= rect.maxX + 1e-9, "\(p)")
            #expect(c.y - d / 2 >= rect.minY - 1e-9 && c.y + d / 2 <= rect.maxY + 1e-9, "\(p)")
            let size = CGSize(width: 140, height: 36)
            let o = ImageFit.label(size, dot: c, offset: 16, in: rect)
            #expect(o.x >= rect.minX - 1e-9 && o.x + size.width <= rect.maxX + 1e-9, "\(p)")
            #expect(o.y >= rect.minY - 1e-9 && o.y + size.height <= rect.maxY + 1e-9, "\(p)")
        }
        // A dot in the middle is where it was sampled; its label sits to the right; near the right edge, left.
        #expect(ImageFit.dot(CGPoint(x: 0.5, y: 0.5), diameter: d, in: rect) == CGPoint(x: 300, y: 150))
        #expect(ImageFit.label(CGSize(width: 140, height: 36), dot: CGPoint(x: 300, y: 150), offset: 16, in: rect).x == 316)
        let right = ImageFit.label(CGSize(width: 140, height: 36), dot: CGPoint(x: 480, y: 150), offset: 16, in: rect)
        #expect(right.x == CGFloat(480 - 16 - 140))
        // A point maps back to the photo and is kept inside it.
        #expect(ImageFit.position(of: CGPoint(x: 300, y: 150), in: rect) == CGPoint(x: 0.5, y: 0.5))
        #expect(ImageFit.position(of: CGPoint(x: -50, y: 999), in: rect) == CGPoint(x: 0, y: 1))
    }

    // MARK: Sampler

    /// An sRGB image drawn from `pixel(x, y)` (y down), 8 bits a channel.
    static func image(width: Int, height: Int, _ pixel: (Int, Int) -> (UInt8, UInt8, UInt8)) throws -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            let c = pixel(x, y), i = (y * width + x) * 4
            bytes[i] = c.0; bytes[i + 1] = c.1; bytes[i + 2] = c.2
        } }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        return try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                    bytesPerRow: width * 4, space: space,
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    @Test func theTopOfThePhotoIsTheTopOfTheSample() throws {
        // Red above, blue below.
        let image = try Self.image(width: 40, height: 40) { _, y in y < 20 ? (255, 0, 0) : (0, 0, 255) }
        let s = try #require(ImageSampler(image: image))
        let red = try #require(OKLCH(hex: "#ff0000")), blue = try #require(OKLCH(hex: "#0000ff"))
        let top = s.sample(at: CGPoint(x: 0.5, y: 0.2)), bottom = s.sample(at: CGPoint(x: 0.5, y: 0.8))
        #expect(top.lab.distance(to: red.lab) < 0.01, "\(top)")
        #expect(bottom.lab.distance(to: blue.lab) < 0.01, "\(bottom)")
    }

    @Test func aSampleIsTheFiveByFiveMeanInLinearLight() throws {
        // A one-pixel checkerboard: the 5 x 5 square round an even pixel holds 13 white and 12 black.
        let image = try Self.image(width: 21, height: 21) { x, y in (x + y) % 2 == 0 ? (255, 255, 255) : (0, 0, 0) }
        let s = try #require(ImageSampler(image: image))
        let c = s.sample(at: CGPoint(x: 10.5 / 21, y: 10.5 / 21))
        // Linear mean 13/25; OKLab L of a linear grey g is its cube root. Averaging the encoded values would
        // give 13/25 encoded instead, a much darker grey (L about 0.59).
        #expect(abs(c.L - cbrt(13.0 / 25)) < 0.005, "\(c.L)")
        #expect(c.C < 0.002)
        // At the corner the square is cut at the edges: 3 x 3 pixels, 5 white.
        let corner = s.sample(at: .zero)
        #expect(abs(corner.L - cbrt(5.0 / 9)) < 0.005, "\(corner.L)")
    }

    // MARK: Dragging a dot and Pick spot

    static func opened() async throws -> (ImageDoorModel, PaletteSession) {
        let model = try ImageDoorTests.model()
        let session = PaletteSession(destination: .image)
        session.pendingImageURL = try ImageDoorTests.fuji
        await model.consumePending(in: session)
        _ = try #require(model.result)
        _ = try #require(model.sampler)
        return (model, session)
    }

    @Test func draggingADotSamplesLiveAndKeepsOneChange() async throws {
        let (model, _) = try await Self.opened()
        let sampler = try #require(model.sampler)
        let tone = try #require(model.tones.first)
        model.select(tone.id)
        let before = model.edits
        let path = [CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.5, y: 0.8), CGPoint(x: 0.7, y: 0.9)]
        for p in path {
            model.previewSample(tone.id, at: p)
            // The card and the inspector follow while dragging; nothing is kept yet.
            let hex = sampler.sample(at: p).hex
            #expect(model.cards.first { $0.id == tone.id }?.hex == hex)
            #expect(model.detail?.hex == hex)
            #expect(model.pins.first { $0.id == tone.id }?.position == p)
            #expect(model.edits == before)
        }
        let end = path.last!
        model.commitSample(tone.id, at: end)
        #expect(model.edits == before + 1)
        #expect(model.samples[tone.id]?.position == end)
        #expect(model.tones.first { $0.id == tone.id }?.hex == sampler.sample(at: end).hex)
        // The Iterate palette takes the hand sample.
        let names = model.cards.map(\.name)
        #expect(Set(names).count == names.count, "\(names)")
    }

    /// Group 3 (C32, C36): a locked tone's dot can still be moved by hand, and stays locked.
    @Test func aLockedToneMovesByHandAndStaysLocked() async throws {
        let (model, _) = try await Self.opened()
        let sampler = try #require(model.sampler)
        let tone = try #require(model.tones.first)
        model.select(tone.id)
        await model.toggleLock()
        let locked = try #require(model.tones.first { $0.locked })
        let before = model.edits
        let p = CGPoint(x: 0.9, y: 0.9)
        model.commitSample(locked.id, at: p)
        #expect(model.edits == before + 1)
        #expect(model.tones.first { $0.id == locked.id }?.hex == sampler.sample(at: p).hex)
        #expect(model.isLocked(locked.id))
    }

    @Test func pickSpotSetsTheSelectedToneOrAddsOne() async throws {
        let (model, session) = try await Self.opened()
        let sampler = try #require(model.sampler)
        let tone = try #require(model.tones.first)
        model.select(tone.id)

        // I in the Image door enters pick mode; esc (cancel) leaves it and a click then does nothing.
        session.imageModel = model
        CommandRouter.pickFromScreen(session)
        #expect(model.picking)
        model.cancelPick()
        #expect(!model.picking)
        let before = model.edits
        model.pick(at: CGPoint(x: 0.2, y: 0.2))
        #expect(model.edits == before)

        // With a tone selected: it takes the spot, and pick mode ends after one pick.
        model.beginPick()
        let spot = CGPoint(x: 0.25, y: 0.75)
        model.pick(at: spot)
        #expect(!model.picking && model.edits == before + 1)
        #expect(model.tones.first { $0.id == tone.id }?.hex == sampler.sample(at: spot).hex)
        #expect(model.tones.count == 5)

        // With none selected: a tone is added there and selected, up to seven.
        for k in 0..<3 {
            model.deselect()
            model.beginPick()
            let p = CGPoint(x: 0.1 + 0.2 * Double(k), y: 0.5)
            model.pick(at: p)
            // At seven there is nothing to add: pick mode stays for a tone to be selected.
            #expect(model.picking == (k == 2))
            #expect(model.tones.count == min(6 + k, 7))
            if k < 2 {
                let added = try #require(model.tones.last)
                #expect(model.selectedID == added.id && added.hex == sampler.sample(at: p).hex)
            }
        }
        #expect(model.tones.count == ImageDoorModel.toneRange.upperBound)
        model.cancelPick()
        let names = model.cards.map(\.name)
        #expect(Set(names).count == names.count, "\(names)")
    }

    // MARK: Names

    @Test func autoNamesAreUniqueAndKeepTheUsersOwn() throws {
        let naming = try AppServices.bundledTopicData().naming
        var tones = try ["#77b4dc", "#6aa8d2", "#5e9cc6", "#808080", "#858585"].map {
            Tone(color: try #require(OKLCH(hex: $0)), weight: 0.2)
        }
        tones[2].name = "sky"
        let names = PaletteSession.autoToneNames(tones, naming: naming)
        #expect(names[tones[2].id] == nil)
        let all = tones.map { $0.name ?? names[$0.id]! }
        #expect(Set(all).count == all.count, "\(all)")
        #expect(!all.contains("slate"))
    }
}

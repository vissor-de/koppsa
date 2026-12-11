import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
import Testing
import UniformTypeIdentifiers
@testable import Koppsa

/// Group 3 of docs/notes/interaction-audit.md: the Image door's follow-ups. The images are made here in code and
/// written to a temporary folder; nothing is put on screen.
@MainActor @Suite(.serialized) struct ImageDoorFollowUpTests {
    // MARK: Generated images

    /// Six bands of distinct colours, each shaded top to bottom, so the extraction finds several tones.
    static let bands: [(Double, Double, Double)] = [
        (0.85, 0.20, 0.15), (0.95, 0.75, 0.20), (0.20, 0.60, 0.30), (0.15, 0.35, 0.75), (0.55, 0.25, 0.65),
        (0.92, 0.90, 0.85),
    ]

    static func cgImage(width: Int, height: Int, _ pixel: (Int, Int) -> (Double, Double, Double)) throws -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            let c = pixel(x, y), i = (y * width + x) * 4
            bytes[i] = UInt8(min(max(c.0, 0), 1) * 255)
            bytes[i + 1] = UInt8(min(max(c.1, 0), 1) * 255)
            bytes[i + 2] = UInt8(min(max(c.2, 0), 1) * 255)
        } }
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        return try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                    bytesPerRow: width * 4, space: space,
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-door-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func png(_ image: CGImage, name: String = "bands.png") throws -> URL {
        let url = try folder().appendingPathComponent(name)
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }

    /// The bands image, `shift` turning its colours so a second file differs.
    static func bandsFile(width: Int = 240, height: Int = 160, shift: Int = 0, name: String = "bands.png") throws -> URL {
        let image = try cgImage(width: width, height: height) { x, y in
            let b = bands[(x * bands.count / width + shift) % bands.count]
            let k = 0.8 + 0.2 * Double(y) / Double(height)
            return (b.0 * k, b.1 * k, b.2 * k)
        }
        return try png(image, name: name)
    }

    /// A one-page PDF, 600 x 400 points: blue, with a red square in the middle.
    static func pdfFile() throws -> URL {
        let url = try folder().appendingPathComponent("page.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 400)
        let ctx = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(box)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 200, y: 100, width: 200, height: 200))
        ctx.endPDFPage()
        ctx.closePDF()
        return url
    }

    static func opened(_ url: URL? = nil) async throws -> ImageDoorModel {
        let model = try ImageDoorTests.model()
        await model.open(try url ?? bandsFile())
        _ = try #require(model.result)
        _ = try #require(model.sampler)
        return model
    }

    // MARK: C43: New image and a dropped file

    @Test func newImageGoesBackToTheDropZone() async throws {
        let model = try await Self.opened()
        // No edits: nothing to take back.
        model.newImage()
        #expect(model.result == nil && model.sampler == nil && model.displayImage == nil)
        if case .empty = model.state {} else { Issue.record("not the drop zone") }
        #expect(!model.canUndo)

        // Edited tones: New image asks nothing, and ⌘Z brings them back.
        await model.open(try Self.bandsFile())
        let tone = try #require(model.tones.first)
        model.commitSample(tone.id, at: CGPoint(x: 0.5, y: 0.5))
        let edited = model.tones
        model.newImage()
        #expect(model.result == nil && model.canUndo)
        #expect(await model.undo())
        #expect(model.tones == edited)
        #expect(model.sampler != nil)
    }

    @Test func aDroppedFileReplacesThePhotoAsOneUndoStep() async throws {
        let first = try Self.bandsFile()
        let second = try Self.bandsFile(shift: 3, name: "other.png")
        let model = try await Self.opened(first)

        // Unedited: replaced, nothing to take back.
        await model.replace(with: second)
        #expect(model.result?.url == second && !model.canUndo)

        // Edited: replaced in one step, ⌘Z restores the photo and its edits.
        await model.replace(with: first)
        let tone = try #require(model.tones.first)
        model.commitSample(tone.id, at: CGPoint(x: 0.1, y: 0.5))
        let edited = model.tones
        await model.replace(with: second)
        #expect(model.result?.url == second && model.edits == 0 && model.samples.isEmpty)
        #expect(model.canUndo)
        #expect(await model.undo())
        #expect(model.result?.url == first && model.tones == edited)
        // Audit 1, S29: the sample moved before is the next step back, then nothing.
        #expect(model.undoActionName == "Move sample")
        #expect(await model.undo())
        #expect(!model.canUndo)

        // ⌘Z reaches the door when it is shown.
        let session = PaletteSession(destination: .image)
        session.imageModel = model
        #expect(!CommandState(session: session).isEnabled(.undo) || CommandRouter.textHasFocus)
        await model.setToneCount(model.toneCount + 1)
        #expect(CommandState(session: session).isEnabled(.undo))
    }

    // MARK: C36: hand samples lock; Re-sample keeps locked tones

    @Test func draggingOrPickingADotLocksTheTone() async throws {
        let model = try await Self.opened()
        let tones = model.tones
        #expect(!tones.contains { $0.locked })
        // A dragged dot.
        model.previewSample(tones[0].id, at: CGPoint(x: 0.3, y: 0.3))
        #expect(!model.isLocked(tones[0].id))
        model.commitSample(tones[0].id, at: CGPoint(x: 0.3, y: 0.3))
        #expect(model.isLocked(tones[0].id))
        // Pick spot for the selected tone.
        model.select(tones[1].id)
        model.beginPick()
        model.pick(at: CGPoint(x: 0.7, y: 0.4))
        #expect(model.isLocked(tones[1].id))
        // One click on the lock unlocks it.
        await model.toggleLock(tones[1].id)
        #expect(!model.isLocked(tones[1].id))
        #expect(model.isLocked(tones[0].id))
        // A tone added with Pick spot is locked too.
        model.deselect()
        model.beginPick()
        model.pick(at: CGPoint(x: 0.95, y: 0.9))
        let added = try #require(model.tones.first { $0.id == model.selectedID })
        #expect(added.locked && !tones.contains { $0.id == added.id })
    }

    @Test func resampleKeepsLockedTonesAndRereadsTheRest() async throws {
        let model = try await Self.opened()
        let before = model.tones
        let kept = before[0]
        let spot = CGPoint(x: 0.42, y: 0.37)
        model.commitSample(kept.id, at: spot)
        let keptNow = try #require(model.tones.first { $0.id == kept.id })
        let pin = try #require(model.pins.first { $0.id == kept.id })
        let unlocked = Set(before.dropFirst().map(\.id))

        await model.resample(seed: 7)
        let after = model.tones
        // The locked tone: same id, colour and sample point, still locked.
        let same = try #require(after.first { $0.id == kept.id })
        #expect(same.color == keptNow.color && same.locked)
        #expect(model.pins.first { $0.id == kept.id }?.position == pin.position)
        // The others were read again (a new seed gives new tones), and the count is kept.
        #expect(after.count == before.count)
        #expect(Set(after.map(\.id)).isDisjoint(with: unlocked))
        // No two tones the same.
        let hexes = after.map(\.hex)
        #expect(Set(hexes).count == hexes.count, "\(hexes)")
        // ⌘Z takes the Re-sample back.
        #expect(await model.undo())
        #expect(model.tones.map(\.id) == before.map(\.id))
        // A second Re-sample keeps it again (it is a hand-kept tone now).
        await model.resample(seed: 7)
        await model.resample(seed: 9)
        #expect(model.tones.first { $0.id == kept.id }?.color == keptNow.color)
    }

    // MARK: C24, C32, C33: selection and Pick spot

    @Test func aClickAwayFromTheDotsClearsTheSelectionSoPickAddsATone() async throws {
        let model = try await Self.opened()
        let count = model.tones.count
        #expect(model.selectedID != nil)
        // The photo's tap away from the dots (not in pick mode).
        model.deselect()
        #expect(model.selectedID == nil)
        #expect(model.pickTarget == "Click the photo to add a tone")
        model.beginPick()
        model.pick(at: CGPoint(x: 0.2, y: 0.8))
        #expect(!model.picking)
        #expect(model.tones.count == count + 1 && model.toneCount == count + 1)
        let added = try #require(model.selectedID)
        #expect(model.pickTarget.hasPrefix("Picking for "))
        // The readout names the nearest tone and its ΔE.
        let readout = try #require(model.pickReadout(at: CGPoint(x: 0.2, y: 0.8)))
        #expect(readout.nearest != nil && readout.deltaE?.hasPrefix("ΔE ") == true)
        // A locked tone is picked for too.
        model.beginPick()
        model.pick(at: CGPoint(x: 0.6, y: 0.2))
        #expect(model.selectedID == added && model.samples[added] != nil)
    }

    @Test func escInPickModeCancelsPickThenClearsTheSelection() async throws {
        let model = try await Self.opened()
        let session = PaletteSession(destination: .image)
        session.imageModel = model
        let selected = model.selectedID
        #expect(selected != nil)
        model.beginPick()
        #expect(EscapeRouter.escape(session))
        #expect(!model.picking && model.selectedID == selected)
        #expect(EscapeRouter.escape(session))
        #expect(model.selectedID == nil)
        #expect(!EscapeRouter.escape(session))
    }

    // MARK: C11: recent images

    @Test func recentImagesResolveTheirBookmarkAndDropAMissingFile() async throws {
        let url = try Self.bandsFile()
        let model = try await Self.opened(url)
        let recent = try #require(model.recents.first)
        #expect(recent.name == "bands.png" && recent.url?.standardizedFileURL.path == url.standardizedFileURL.path)
        #expect(ImageDoorModel.resolve(recent.bookmark) != nil)
        // Reopened from Recent.
        model.newImage()
        await model.openRecent(recent)
        #expect(model.result?.url.standardizedFileURL.path == url.standardizedFileURL.path)
        #expect(model.recents.count == 1)

        // The file is gone: the missing-file notice, and it leaves Recent.
        try FileManager.default.removeItem(at: url)
        #expect(ImageDoorModel.resolve(recent.bookmark) == nil)
        await model.openRecent(recent)
        #expect(model.result == nil)
        let notice = try #require(model.unreadable)
        #expect(notice.title == "Koppsa can’t find bands.png")
        #expect(notice.explanation.contains("no such file"))
        #expect(model.recents.isEmpty)
    }

    // MARK: C26: PDF

    @Test func aPDFsFirstPageLoadsAt3000() async throws {
        let url = try Self.pdfFile()
        let sampler = try #require(ImageSampler.load(url))
        #expect(max(sampler.width, sampler.height) == ImageSampler.pdfLongSide)
        #expect(sampler.width == 3000 && sampler.height == 2000)
        let red = try #require(OKLCH(hex: "#ff0000")), blue = try #require(OKLCH(hex: "#0000ff"))
        #expect(sampler.sample(at: CGPoint(x: 0.5, y: 0.5)).lab.distance(to: red.lab) < 0.02)
        #expect(sampler.sample(at: CGPoint(x: 0.05, y: 0.05)).lab.distance(to: blue.lab) < 0.02)
        #expect(ImageFileInfo.read(url).pixelSize == CGSize(width: 3000, height: 2000))
        // The door reads it and the dots sample it.
        let model = try await Self.opened(url)
        let tone = try #require(model.tones.first)
        model.commitSample(tone.id, at: CGPoint(x: 0.5, y: 0.5))
        #expect(model.tones.first { $0.id == tone.id }?.color.lab.distance(to: red.lab) ?? 1 < 0.02)
    }

    // MARK: C20, C25: the working copy

    @Test func theWorkingCopyIsCappedAt4096() async throws {
        let url = try Self.bandsFile(width: 5000, height: 300, name: "wide.png")
        let sampler = try #require(ImageSampler.load(url))
        #expect(sampler.width == ImageSampler.maxLongSide)
        #expect(abs(sampler.height - 246) <= 1)
        // The photo is drawn from the working copy, not the 1280 thumbnail.
        #expect(sampler.image.width == sampler.width && sampler.image.height == sampler.height)
        // The 5 px area is 5 x 5 at the 320 px analysis size: about 64 px wide here; 1 px reads one pixel.
        #expect(sampler.reach(for: .area) == 32)
        #expect(sampler.reach(for: .point) == 0)
        // A small image is never upscaled.
        let small = try #require(ImageSampler.load(try Self.bandsFile()))
        #expect(small.width == 240 && small.height == 160 && small.reach(for: .area) == 2)

        let model = try await Self.opened(url)
        #expect(model.displayImage?.width == 4096)
        #expect((model.result?.thumbnail.width ?? 0) <= 1280)
        // Replacing it lets the working copy go before the next is read.
        model.newImage()
        #expect(model.sampler == nil && model.displayImage == nil)
    }

    // MARK: C27, C29: the label pill

    @Test func theLabelPillFollowsTheSurfaceInLightMode() {
        #expect(KColor.imagePinLabelToken.light == KColor.panelTopToken.light)
        #expect(KColor.imagePinLabelToken.dark == RGBA(r: 11, g: 11, b: 12, a: 0.78))
        // Text on it: text.primary is dark on the light surface, light on the dark one.
        #expect(KColor.textPrimaryToken.light != KColor.imagePinLabelToken.light)
    }
}

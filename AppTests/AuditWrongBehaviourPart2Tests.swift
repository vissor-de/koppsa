import AppKit
import Foundation
import ImageIO
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
import UniformTypeIdentifiers
@testable import Koppsa

/// Audit 1, wrong behaviour part 2 (S18, S21, S23, S24 in the app; S19 and S22 are in the store's tests). Each test
/// drives the path the audit describes. Offscreen; no window is shown.
@MainActor @Suite(.serialized) struct AuditWrongBehaviourPart2Tests {
    typealias W = WallpaperTests

    // MARK: S18

    /// A PNG whose every pixel has alpha below 50%.
    static func transparentFile() throws -> URL {
        let width = 120, height = 80
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: bytes.count, by: 4) { bytes[i + 3] = 40 }  // premultiplied: colour 0
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                         bytesPerRow: width * 4, space: space,
                                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                         provider: provider, decode: nil, shouldInterpolate: false,
                                         intent: .defaultIntent))
        return try ImageDoorFollowUpTests.png(image, name: "clear.png")
    }

    /// Paper white with a faint warm shade: everything near white.
    static func nearWhiteFile() throws -> URL {
        let image = try ImageDoorFollowUpTests.cgImage(width: 160, height: 120) { x, _ in
            x < 80 ? (0.99, 0.98, 0.96) : (0.97, 0.97, 0.98)
        }
        return try ImageDoorFollowUpTests.png(image, name: "paper.png")
    }

    @Test func s18AFullyTransparentImageSaysNoColoursFound() async throws {
        let model = try ImageDoorTests.model()
        await model.open(try Self.transparentFile())
        // Before the fix: a result with no cards, and Open in Iterate and Make a wallpaper on, doing nothing.
        #expect(model.result != nil && model.result?.tones.isEmpty == true)
        #expect(model.noColours == .transparent && !model.canOpen)
        #expect(model.noColours?.reason == "The image is fully transparent.")
        // Another tone count: still nothing to read, said at once.
        await model.setToneCount(3)
        #expect(model.noColours == .transparent && !model.canOpen)
        // Another image: the state goes.
        await model.open(try ImageDoorFollowUpTests.bandsFile())
        #expect(model.noColours == nil && model.canOpen && !(model.result?.tones.isEmpty ?? true))
    }

    @Test func s18EverythingNearWhiteSaysSoAndRecoversWhenTheSettingIsOff() async throws {
        let model = try ImageDoorTests.model()
        await model.setIgnoreNearWhite(true)
        await model.open(try Self.nearWhiteFile())
        #expect(model.noColours == .nearWhite && !model.canOpen)
        #expect(model.noColours?.reason == "Everything is near white. Turn off Ignore near white to include it.")
        await model.setToneCount(4)
        #expect(model.noColours == .nearWhite && !model.canOpen)
        // Ignore near white off: the whites are tones again.
        await model.setIgnoreNearWhite(false)
        #expect(model.noColours == nil && model.canOpen)
        // On again, then a new image with colour.
        await model.setIgnoreNearWhite(true)
        #expect(model.noColours == .nearWhite)
        await model.open(try ImageDoorFollowUpTests.bandsFile())
        #expect(model.noColours == nil && model.canOpen)
        #expect(ImageDoorModel.noColoursTitle == "No colours found")
    }

    // MARK: S21

    @Test(arguments: [0, 1, 4, 16]) func s21TheLastWallpaperChosenIsTheOneOpen(_ yields: Int) async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let model = env.model()
        // A's palette is in Recently deleted: its open has one more step (screen 95's name), so it ends after B's.
        let pa = try await W.palette(env, 0), pb = try await W.palette(env, 1)
        let a = try #require(await model.create(form: .mesh, from: .yours(pa)))
        let b = try #require(await model.create(form: .aurora, from: .yours(pb)))
        try await env.palettes.delete(pa)
        let first = Task { await model.show(a, display: WallpaperDisplay.drawn) }
        for _ in 0 ..< yields { await Task.yield() }
        let second = Task { await model.show(b, display: WallpaperDisplay.drawn) }
        await first.value
        await second.value
        // Before the fix the slower, older open won: the sidebar on B, the editor on A.
        #expect(model.editor?.recipe.id == b, "yields \(yields)")
        #expect(model.selection == b && model.openFailed == nil)
        model.editor?.close()
    }

    // MARK: S23

    @Test func s23AHeaderReadAfterTheDragLeftDoesNotShowTheDropState() throws {
        let gate = DropPreviewGate()
        let url = try ImageDoorFollowUpTests.bandsFile()
        let read = ImageDropPreview(url: url, pixelSize: CGSize(width: 240, height: 160), thumbnail: nil)
        var shown: ImageDropPreview?
        // Entered, then left before the header was read.
        let late = gate.begin()
        gate.end()
        gate.deliver(read, token: late) { shown = $0 }
        #expect(shown == nil, "the drop state never comes back after the drag left")
        // Entered, dropped, then the read comes.
        let dropped = gate.begin()
        gate.end()
        gate.deliver(read, token: dropped) { shown = $0 }
        #expect(shown == nil)
        // A drag that left and came back: only the second read counts.
        let old = gate.begin()
        gate.end()
        let now = gate.begin()
        gate.deliver(read, token: old) { shown = $0 }
        #expect(shown == nil)
        gate.deliver(read, token: now) { shown = $0 }
        #expect(shown?.url == url)
    }

    // MARK: S24

    /// Answers when told to.
    final class HeldNamer: WallpaperNamer, @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: CheckedContinuation<Void, Never>?
        private var released = false

        func name(palette: String, form: WallpaperForm, tones: [String]) async throws -> String {
            await withCheckedContinuation { c in
                let go = lock.withLock { () -> Bool in
                    if released { return true }
                    waiting = c
                    return false
                }
                if go { c.resume() }
            }
            return "night haze"
        }

        func release() {
            let c = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                released = true
                defer { waiting = nil }
                return waiting
            }
            c?.resume()
        }
    }

    @Test func s24AModelNameThatComesWhileTheEditorOpensIsKept() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let model = env.model()
        let namer = HeldNamer()
        model.namer = namer
        model.nameDeadline = 30
        let id = try await W.palette(env)
        let w = try #require(await model.create(form: .mesh, from: .yours(id)))
        let rule = try #require(await env.wallpapers.list().entries.first { $0.id == w }?.recipe.name)
        // The editor starts opening; the name comes while it does.
        let show = Task { await model.show(w, display: WallpaperDisplay.drawn) }
        for _ in 0 ..< 10_000 where model.openingID != w { await Task.yield() }
        namer.release()
        await show.value
        await model.naming?.value
        let editor = try #require(model.editor)
        // Before the fix the store took the name, then the editor (opened with the rule's name) saved over it.
        #expect(editor.recipe.name == "Night haze" && editor.recipe.name != rule)
        await editor.flush()
        #expect(await env.wallpapers.list().entries.first { $0.id == w }?.recipe.name == "Night haze")
        editor.close()
    }
}

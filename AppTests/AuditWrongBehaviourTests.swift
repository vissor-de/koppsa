import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1, wrong behaviour part 1 (S12 to S18, S28): each test drives the path the audit describes, which went
/// wrong before the fix. Offscreen; no window is shown.
@MainActor @Suite(.serialized) struct AuditWrongBehaviourTests {
    typealias F = OpenPaletteTests
    typealias W = WallpaperTests

    /// Holds every extraction at its clustering step until released, and counts the calls.
    actor Gate {
        private(set) var calls = 0
        private var open = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func pass() async {
            calls += 1
            if open { return }
            await withCheckedContinuation { waiting.append($0) }
        }

        func close() { open = false }

        func release() {
            open = true
            waiting.forEach { $0.resume() }
            waiting = []
        }
    }

    /// Waits (yielding, no sleep) until the gate has seen `n` calls.
    static func waitFor(_ gate: Gate, calls n: Int) async {
        for _ in 0 ..< 10_000 where await gate.calls < n { await Task.yield() }
    }

    static func gatedService() -> (ExtractionService, Gate) {
        let gate = Gate()
        return (ExtractionService(beforeClustering: { await gate.pass() }), gate)
    }

    // MARK: S12

    @Test func s12ExportSetupSurvivesLeavingThePalette() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.setExportPrefix("brand")
        session.setExportColorFormat(.oklch)
        let format = session.exportDraft.colorFormat
        // Library and back: the palette closes and opens again.
        session.destination = .library
        await session.settled()
        session.destination = .palette(f.id)
        await session.settled()
        #expect(session.document?.id == f.id)
        #expect(session.exportDraft.css.prefix == "brand")
        #expect(session.exportDraft.colorFormat == format)
    }

    // MARK: S13

    @Test func s13ToneByToneDoesNotReopenAfterSwitchingPalettes() async throws {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let other = try await f.store.create(name: "Other", palette: Fixtures.fujiDawn, roles: Roles.automatic(for: Fixtures.fujiDawn),
                                             tokens: TokenSystem.build(palette: Fixtures.fujiDawn,
                                                                       roles: Roles.automatic(for: Fixtures.fujiDawn),
                                                                       naming: f.naming),
                                             topic: nil, libraryOrigin: nil)
        let first = try #require(session.document?.palette.tones.first?.id)
        session.clickCard(first)
        session.openToneByTone()
        #expect(session.showsToneAlternatives)
        session.destination = .palette(other.id)
        await session.settled()
        #expect(session.document?.id == other.id)
        let tone = try #require(session.document?.palette.tones.first?.id)
        session.clickCard(tone)
        #expect(!session.showsToneAlternatives, "one click selects; tone by tone opens only on purpose")
    }

    // MARK: S14

    /// A model that answers when the test says so.
    actor HeldModel: WallpaperIntentModel {
        private var waiting: CheckedContinuation<Void, Never>?
        private var started = false
        func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
            started = true
            await withCheckedContinuation { waiting = $0 }
            return WallpaperModelFields(form: "aurora")
        }
        var hasStarted: Bool { started }
        func answer() { waiting?.resume(); waiting = nil }
    }

    @Test func s14DescribeStopsRunningWhenTheTextChangedMeanwhile() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await WallpaperDescribeTests.describing(env)
        defer { _ = model }
        let held = HeldModel()
        d.describer = WallpaperHybridDescriber(model: held, timeout: 30)
        d.open()
        await WallpaperDescribeTests.type(d, "calm grainy")
        d.submit()
        #expect(d.running)
        for _ in 0 ..< 10_000 where await !held.hasStarted { await Task.yield() }
        // One more letter while the model reads.
        await WallpaperDescribeTests.type(d, "calm grainyx")
        await held.answer()
        await d.settle()
        #expect(!d.running, "the spinner stops")
        // Return works again.
        d.describer = WallpaperWordsDescriber()
        d.submit()
        await d.settle()
        #expect(d.applied != nil || d.nothingUnderstood)
        _ = editor
    }

    // MARK: S15

    @Test func s15AnImageInAnotherWindowDoesNotStopThisOne() async throws {
        let (service, gate) = Self.gatedService()
        let one = try ImageDoorTests.model(service)
        let two = try ImageDoorTests.model(service)
        let a = try ImageDoorFollowUpTests.bandsFile(name: "a.png")
        let b = try ImageDoorFollowUpTests.bandsFile(shift: 40, name: "b.png")
        let first = Task { await one.open(a) }
        await Self.waitFor(gate, calls: 1)
        let second = Task { await two.open(b) }
        await Self.waitFor(gate, calls: 2)
        await gate.release()
        await first.value
        await second.value
        #expect(one.result?.url == a && one.loading == nil, "window 1 is not left spinning")
        #expect(two.result?.url == b && two.loading == nil)
    }

    // MARK: S16

    @Test func s16AToneCountChangedWhileAnImageLoadsAppliesToThatImage() async throws {
        let (service, gate) = Self.gatedService()
        let model = try ImageDoorTests.model(service)
        let a = try ImageDoorFollowUpTests.bandsFile(name: "a.png")
        let b = try ImageDoorFollowUpTests.bandsFile(shift: 40, name: "b.png")
        await gate.release()
        await model.open(a)
        #expect(model.result?.url == a)
        await gate.close()

        // B loads slowly while A shows; Tones 6 is clicked at once.
        let calls = await gate.calls
        let dropB = Task { await model.open(b) }
        await Self.waitFor(gate, calls: calls + 1)
        let tones = Task { await model.setToneCount(6) }
        await Self.waitFor(gate, calls: calls + 2)
        await gate.release()
        await tones.value
        await dropB.value
        #expect(model.result?.url == b, "the new image is kept, not thrown away for the old one")
        #expect(model.toneCount == 6 && model.loading == nil)
        #expect(model.recents.first?.url == b)
    }

    // MARK: S17

    @Test func s17ASecondDropJoinsTheRunningImport() async throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let (extraction, gate) = Self.gatedService()
        let service = CuratorService(defaults: w.defaults.store, draftsFolder: w.drafts, extraction: extraction)
        let one = w.root.appendingPathComponent("one"), two = w.root.appendingPathComponent("two")
        for (folder, shift) in [(one, 0), (two, 100)] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for i in 0 ..< 3 {
                let file = try ImageDoorFollowUpTests.bandsFile(shift: shift + i * 7, name: "img\(i).png")
                try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("img\(i).png"))
            }
        }
        let first = Task { await service.importImages([one]) }
        await Self.waitFor(gate, calls: 1)
        // The second drop at once: before the fix it cancelled the first loop's image and both loops raced.
        let queued = await service.importImages([two])
        #expect(queued == 0)
        await gate.release()
        let added = await first.value
        #expect(added == 6 && service.drafts.count == 6, "no image is lost")
        #expect(!service.importing)
    }

    // MARK: S18

    @Test func s18DoorFailuresReachTheToast() async throws {
        let session = PaletteSession()
        DoorFailure.report(DoorFailure.open, in: session)
        let messages = session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
        #expect(messages == ["Couldn’t open the palette"])
        // Every door's Open and Make a wallpaper reports, as Start does, instead of only logging.
        for file in ["App/Image/ImageDoorView.swift", "App/Seed/SeedDoorView.swift", "App/Harmony/HarmonyDoorView.swift",
                     "App/Topic/TopicView.swift"] {
            let source = try AuditDataLossTests.source(file)
            #expect(source.contains("DoorFailure.report(DoorFailure.open, in: session)"), "\(file)")
            #expect(source.contains("DoorFailure.report(DoorFailure.makeWallpaper, in: session)"), "\(file)")
            let logs = source.components(separatedBy: "AppServices.log.error(\"Cannot ").count - 1
            let reports = source.components(separatedBy: "DoorFailure.report(").count - 1
            #expect(reports >= logs, "\(file): a failure that is only logged")
        }
    }

    // MARK: S28 in the app

    nonisolated static let longFileNames = [
        "the_quiet_harbour_at_dawn-with-fishing-boats-and-gulls.png",
        String(repeating: "k", count: 70) + ".png",
        String(repeating: "🌅", count: 45) + ".png",
    ]

    @Test(arguments: longFileNames) func s28APaletteFromAnImageFileHasAShortName(_ fileName: String) async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let source = try ImageDoorFollowUpTests.bandsFile()
        let url = source.deletingLastPathComponent().appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: url)
        let result = try await ExtractionService().extract(url: url, toneCount: 5)
        let id = try await env.factory.fromImage(result: result, url: url)
        let doc = try await env.palettes.load(id)
        #expect(doc.name == NameClip.fromFileName(fileName))
        #expect(doc.name.count <= 40 && !doc.name.contains("_") && !doc.name.hasSuffix(".png"))
        #expect(doc.palette.name == doc.name)
    }

    @Test func s28CuratorDraftsFromLongFileNamesHaveShortNames() async throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = w.service()
        let folder = w.root.appendingPathComponent("drop")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = try ImageDoorFollowUpTests.bandsFile()
        try FileManager.default.copyItem(at: source, to: folder.appendingPathComponent(Self.longFileNames[0]))
        #expect(await service.importImages([folder]) == 1)
        #expect(service.drafts.first?.name == "the quiet harbour at dawn with fishing")
    }
}

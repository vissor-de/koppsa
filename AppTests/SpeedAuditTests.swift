import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 6 (docs/audit/06-speed.md): timing harnesses. Off in the normal suite; they run only when the test runner
/// has KOPPSA_SPEED set (xcodebuild passes TEST_RUNNER_KOPPSA_SPEED=1 through). They print and assert nothing.
enum Speed {
    static let enabled = ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil

    /// Wall and this thread's CPU time of one run, in ms.
    static func time(_ body: () throws -> Void) rethrows -> (wall: Double, cpu: Double) {
        let cpu0 = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let wall0 = DispatchTime.now().uptimeNanoseconds
        try body()
        let wall = Double(DispatchTime.now().uptimeNanoseconds - wall0) / 1e6
        let cpu = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu0) / 1e6
        return (wall, cpu)
    }

    /// Median, 90th percentile and worst of `runs` runs after one warm-up, wall and CPU.
    static func report(_ name: String, runs: Int = 9, _ body: () throws -> Void) rethrows {
        try body()
        var w = [Double](), c = [Double]()
        for _ in 0..<runs {
            let t = try time(body)
            w.append(t.wall); c.append(t.cpu)
        }
        w.sort(); c.sort()
        func f(_ x: Double) -> String { String(format: "%.2f", x) }
        let p90 = min(w.count - 1, Int((Double(w.count) * 0.9).rounded(.down)))
        print("SPEED \(name): wall median \(f(w[w.count / 2])) p90 \(f(w[p90])) max \(f(w.last!)) ms; "
              + "cpu median \(f(c[c.count / 2])) ms; runs \(runs)")
    }

    static func line(_ s: String) { print("SPEED \(s)") }

    /// Resident memory of the process, MB.
    static func residentMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : -1
    }
}

@Suite(.serialized, .enabled(if: Speed.enabled)) struct SpeedExtractionTests {
    /// Area 9: the 120 ms photo-extraction test, split by stage, alone and with the cores busy.
    @Test func extractionStagesAloneAndUnderLoad() async throws {
        let url = try await ImageDoorTests.fuji
        let data = try Data(contentsOf: url)
        var image: LabImage?
        try Speed.report("extraction decode (fuji.jpg 1800x1125 to 320 px Lab)") {
            image = try ImageDecoder.decode(data).image
        }
        let lab = try #require(image)
        Speed.line("extraction Lab image \(lab.width) x \(lab.height) = \(lab.pixels.count) px")
        var set: ClusterSet?
        Speed.report("extraction clusters (k-means k=16 + merge)") { set = Extraction.clusters(lab, seed: 42) }
        let clusters = try #require(set)
        Speed.report("extraction select 5 tones") { _ = Extraction.select(clusters, count: 5, imageID: UUID()) }
        Speed.report("extraction select 12 tones") { _ = Extraction.select(clusters, count: 12, imageID: UUID()) }

        // The whole service, cold each time (a new service has no cache), as the app test measures it.
        var whole = [Double]()
        for _ in 0..<7 {
            let s = ExtractionService()
            let t0 = DispatchTime.now().uptimeNanoseconds
            _ = try await s.extract(url: url, toneCount: 5)
            whole.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        }
        whole.sort()
        Speed.line("extraction service cold, alone: median \(whole[3]) max \(whole.last!) ms")

        // The same with every core busy, as under the full suite (Swift Testing runs suites in parallel).
        let cores = ProcessInfo.processInfo.activeProcessorCount
        let stop = ManagedAtomicFlag()
        let burners = (0..<cores).map { _ in
            Thread { var x = 0.0; while !stop.isSet { for i in 0..<10_000 { x += sin(Double(i)) } }; _ = x }
        }
        burners.forEach { $0.start() }
        var loaded = [Double]()
        for _ in 0..<7 {
            let s = ExtractionService()
            let t0 = DispatchTime.now().uptimeNanoseconds
            _ = try await s.extract(url: url, toneCount: 5)
            loaded.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        }
        var loadedCPU = [Double]()
        for _ in 0..<5 { loadedCPU.append(Speed.time { _ = Extraction.clusters(lab, seed: 42) }.cpu) }
        var loadedWall = [Double]()
        for _ in 0..<5 { loadedWall.append(Speed.time { _ = Extraction.clusters(lab, seed: 42) }.wall) }
        stop.set()
        loaded.sort()
        Speed.line("extraction service cold, \(cores) cores busy: median \(loaded[3]) max \(loaded.last!) ms")
        Speed.line("extraction clusters with cores busy: wall \(loadedWall.sorted()) cpu \(loadedCPU.sorted()) ms")
    }
}

/// A flag the burner threads poll.
final class ManagedAtomicFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
}

/// Twelve chromatic tones spread round the hue circle: the largest palette (Palette.toneRange) at its hardest.
enum SpeedFixtures {
    static let twelve: Palette = {
        let tones = (0..<12).map { i in
            Tone(color: OKLCH(L: 0.25 + 0.05 * Double(i), C: 0.12 + 0.005 * Double(i % 4), h: Double(i) * 30),
                 weight: 1.0 / 12)
        }
        return try! Palette(name: "Twelve", tones: tones, source: .manual)
    }()
}

@MainActor @Suite(.serialized, .enabled(if: Speed.enabled)) struct SpeedInteractionTests {
    /// Area 2 and 3: what one tick of a drag costs on the main actor, 12 tones.
    @Test func dragTicksAndInspectors() async throws {
        let f = try await MissingSplitTests.fixture(SpeedFixtures.twelve, name: "Twelve")
        let session = await OpenPaletteTests.open(f)
        let naming = try AppServices.bundledTopicData().naming
        let p = try #require(session.palette)
        Speed.report("displayed, 12 tones, neutral dials") { _ = p.displayed }
        var bent = p
        bent.dials = DialState(temperature: 0.4, chroma: 1, contrast: 1, fade: 0)
        Speed.report("displayed, 12 tones, chroma +1 contrast +1") { _ = bent.displayed }
        Speed.report("DialInverse.offset chroma, 12 tones") {
            _ = DialInverse.offset(for: 0.2, dial: .chroma, palette: p)
        }
        var step = 0.0
        Speed.report("dialMove(.chroma) one tick, session, 12 tones", runs: 21) {
            step = step > 0 ? -0.01 : 0.01
            session.dialMove(.chroma, by: step)
        }
        session.dialEnd(.chroma)
        Speed.report("IterateCard.cards on displayed, 12 tones") {
            _ = IterateCard.cards(session.palette!.displayed, naming: naming)
        }
        Speed.report("autoToneNames, 12 tones") { _ = PaletteSession.autoToneNames(p.tones, naming: naming) }
        Speed.report("paletteInspector (no selection), 12 tones") { _ = session.paletteInspector }
        session.select(p.tones[5].id)
        Speed.report("toneInspector (one selected), 12 tones") { _ = session.toneInspector }
        Speed.report("canShowWhatsMissing, 12 tones") { _ = session.canShowWhatsMissing }

        // Shuffle (Space, key repeat ~30/s) and the rebuild every commit runs.
        let doc = try #require(session.document)
        Speed.report("Shuffle.palette keepMood, 12 unlocked tones") {
            _ = Shuffle.palette(p, mode: .keepMood, seed: 7)
        }
        Speed.report("TokenSystem.rebuild, 12 tones") {
            _ = TokenSystem.rebuild(from: doc.tokens, palette: p, roles: doc.roles, naming: naming)
        }
        let ramp = try #require(doc.tokens.ramps.first)
        Speed.report("TokenSystem.setOverride (Systemize ruler tick), 12 tones") {
            _ = try? doc.tokens.setOverride(rampID: ramp.id, step: 5, OKLCH(L: 0.55, C: 0.1, h: 40))
        }
        Speed.report("TokenSystem.matrix light, 12 tones") { _ = doc.tokens.matrix(mode: .light) }
        session.show(.systemize)
        Speed.report("session.systemize model, 12 tones") { _ = session.systemize }
        Speed.report("session.systemizeMatrix(.light), 12 tones") { _ = session.systemizeMatrix(.light) }
        session.show(.export)
        Speed.report("session.exportScreen, 12 tones") { _ = session.exportScreen }
    }

    /// Area 5: Your library and Recently deleted with 2,000 invented palettes on disk.
    @Test func yourLibraryAtTwoThousand() async throws {
        let naming = try AppServices.bundledTopicData().naming
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-speed-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PaletteStore(root: root)
        var rng = SystemRandomNumberGenerator()
        var ids = [UUID]()
        let seedStart = DispatchTime.now().uptimeNanoseconds
        for i in 0..<2000 {
            let n = 5 + i % 4
            let tones = (0..<n).map { k in
                Tone(color: OKLCH(L: 0.2 + 0.7 * Double(k) / Double(n), C: Double.random(in: 0.02...0.15, using: &rng),
                                  h: Double.random(in: 0..<360, using: &rng)), weight: 1 / Double(n))
            }
            let p = try Palette(name: "Palette \(i) \(["calm", "autumn", "sea", "night"][i % 4])", tones: tones,
                                source: .manual)
            let roles = Roles.automatic(for: p)
            let doc = try await store.create(name: p.name, palette: p, roles: roles,
                                             tokens: TokenSystem.build(palette: p, roles: roles, naming: naming),
                                             topic: nil, libraryOrigin: nil)
            ids.append(doc.id)
        }
        Speed.line("your library: wrote 2,000 palettes in \(Double(DispatchTime.now().uptimeNanoseconds - seedStart) / 1e9) s")
        var listCount = 0
        let t0 = DispatchTime.now().uptimeNanoseconds
        listCount = await store.list().summaries.count
        Speed.line("your library: PaletteStore.list() cold, \(listCount) palettes: \(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6) ms")
        var w = [Double]()
        for _ in 0..<3 {
            let t = DispatchTime.now().uptimeNanoseconds
            _ = await store.list()
            w.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
        }
        Speed.line("your library: PaletteStore.list() warm x3: \(w) ms")

        let model = YourLibraryModel(store: store)
        func timed(_ name: String, _ body: () async -> Void) async {
            var ms = [Double]()
            for _ in 0..<3 {
                let t = DispatchTime.now().uptimeNanoseconds
                await body()
                ms.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
            }
            Speed.line("your library: \(name): \(ms.map { String(format: "%.1f", $0) }) ms")
        }
        await timed("reload, 2,000 palettes") { await model.reload() }
        // The query's own main-actor share: recompute after the store data is in.
        await timed("setQuery words \"autumn\"") { await model.setQuery("autumn") }
        await timed("setQuery colour #2048bd") { await model.setQuery("#2048bd") }
        await timed("setQuery \"\"") { await model.setQuery("") }
        await timed("setSort lightness") { await model.setSort(.lightness) }
        await timed("setSort recent") { await model.setSort(.recent) }
        await timed("findSimilar") { await model.findSimilar(ids[17]) }

        // Recently deleted: 500 of them in the trash.
        for id in ids.prefix(500) { try await store.delete(id) }
        let tt = DispatchTime.now().uptimeNanoseconds
        let trashed = await store.trash().count
        Speed.line("recently deleted: PaletteStore.trash(), \(trashed) entries: \(Double(DispatchTime.now().uptimeNanoseconds - tt) / 1e6) ms")
        await timed("reload with 500 in the trash, 1,500 live") { await model.reload() }
    }

    /// Area 4: an 8K render and its file encode (export and Set as desktop run the encode on the main actor).
    @Test func eightKRenderAndEncode() async throws {
        let renderer = try WallpaperRenderer.shared()
        let before = Speed.residentMB()
        for form in [WallpaperForm.linear, .mesh, .flow] {
            var recipe = try WallpaperRecipe.makeDefault(form: form, palette: Fixtures.fujiDawn, seed: 3)
            recipe.set(\.finish.blur, 0)
            let size = WallpaperSize(width: 7680, height: 4320)
            var t = DispatchTime.now().uptimeNanoseconds
            let image = try await renderer.render(recipe: recipe, palette: Fixtures.fujiDawn, size: size)
            let render = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
            let peak = Speed.residentMB()
            for format in WallpaperFormat.allCases {
                t = DispatchTime.now().uptimeNanoseconds
                let data = try WallpaperImageFile.data(image, format: format, title: "Speed")
                Speed.line(String(format: "8K %@ encode %@: %.0f ms, %.1f MB", form.rawValue, format.rawValue,
                                  Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6, Double(data.count) / 1_048_576))
            }
            Speed.line(String(format: "8K %@ render (no blur, incl. CPU copy): %.0f ms; resident %.0f MB before, %.0f MB after",
                              form.rawValue, render, before, peak))
        }
    }
}

@MainActor @Suite(.serialized, .enabled(if: Speed.enabled)) struct SpeedLaunchTests {
    /// Area 1: the synchronous pieces that run on the main thread before the first window.
    @Test func launchPieces() throws {
        Speed.report("AppServices.bundledTopicData() (vocabulary, industries, naming)", runs: 5) {
            _ = try? AppServices.bundledTopicData()
        }
        Speed.report("SeedDoorModel() init (runs SeedGenerator.proposals)", runs: 5) { _ = SeedDoorModel() }
        Speed.report("PaletteSession() init", runs: 5) { _ = PaletteSession() }
        let t = DispatchTime.now().uptimeNanoseconds
        _ = try WallpaperRenderer.shared()
        Speed.line("WallpaperRenderer.shared() first call in this process (Metal library compile and pipelines): "
                   + "\(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6) ms (0 if already built by an earlier test)")
    }
}

@MainActor @Suite(.serialized, .enabled(if: Speed.enabled)) struct SpeedHistoryTests {
    /// Audit 6, batch 1 (S1, S7): a palette with 5,000 changes and 8 tones, History open. What the main actor reads
    /// after each save (the toolbar's undo name, the History panel, the branches), and how long opening and the
    /// panel take, now that the states are worked out off the main actor. Debug app test host.
    @Test func mainActorAfterASave() async throws {
        let palette = try Palette(name: "Eight", tones: Array(SpeedFixtures.twelve.tones.prefix(8)), source: .manual)
        let f = try await MissingSplitTests.fixture(palette, name: "Eight")
        defer { try? FileManager.default.removeItem(at: f.root) }
        let doc = try await f.store.load(f.id)
        let start = HistoryState(palette: doc.palette, roles: doc.roles, tokens: doc.tokens)
        var parent: UUID?
        var batch = [HistoryRecord]()
        for i in 0..<5000 {
            let tone = doc.palette.tones[i % 8]
            var c = tone.color
            c.L = min(0.95, max(0.1, c.L + (i % 2 == 0 ? 0.004 : -0.004)))
            let id = UUID()
            batch.append(HistoryRecord(id: id, parent: parent, seq: 0, date: Date(),
                                       change: .palette(.setColor(toneID: tone.id, color: c))))
            parent = id
            if batch.count == 1000 {
                _ = try await f.store.appendHistory(batch, for: f.id, start: start, naming: f.naming)
                batch = []
            }
        }
        var t = DispatchTime.now().uptimeNanoseconds
        let session = await OpenPaletteTests.open(f)
        Speed.line(String(format: "open a palette with %d records: %.0f ms (history work off the main actor)",
                          session.history?.records.count ?? 0, Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6))
        t = DispatchTime.now().uptimeNanoseconds
        await session.openHistory()
        Speed.line(String(format: "open History, first time (5,000 rows put in words off the main actor): %.0f ms",
                          Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6))
        #expect(session.historyPanel?.entries.count == 5001)

        var undo = [Double](), panel = [Double](), branches = [Double]()
        for _ in 0..<5 {
            let seq = session.history?.lastSeq ?? 0
            #expect(session.shuffleUnlocked())
            await session.flush()
            #expect(await OpenPaletteTests.eventually { session.history?.lastSeq != seq && !session.pendingRecords })
            // The first reads after the save, as the toolbar, the menus and the inspector make them.
            undo.append(Speed.time { _ = session.undoActionName }.wall)
            panel.append(Speed.time { _ = session.historyPanel }.wall)
            branches.append(Speed.time { _ = session.branchList }.wall)
            await session.historySettled()
        }
        func f2(_ v: [Double]) -> String { String(format: "median %.2f, max %.2f ms", v.sorted()[v.count / 2], v.max()!) }
        Speed.line("after a save, 5,000 records, History open: undo name \(f2(undo)); History panel \(f2(panel)); "
                   + "branch list \(f2(branches))")
        Speed.line(String(format: "history states held: %d checkpoints, %d recent; facts for %d records",
                          session.historyStates?.checkpoints.count ?? 0, session.historyStates?.recent.count ?? 0,
                          session.historyFacts.count))
    }
}

/// Audit 6, S2: how long the main actor is held during an 8K PNG export and a three-display Set as desktop, with
/// the real renderer and a fake desktop (the real one is never touched). A heartbeat on the main actor records the
/// longest gap between its beats. Gated by KOPPSA_SPEED.
@MainActor @Suite(.serialized, .enabled(if: Speed.enabled)) struct SpeedWallpaperMainActorTests {
    typealias O = WallpaperOutputTests

    /// Beats every millisecond on the main actor; `longest` is the longest gap between two beats, ms.
    @MainActor final class Heartbeat {
        var longest = 0.0
        var beats = 0
        private var task: Task<Void, Never>?
        func start() {
            task = Task { @MainActor [weak self] in
                var last = DispatchTime.now().uptimeNanoseconds
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(1))
                    let now = DispatchTime.now().uptimeNanoseconds
                    self?.longest = max(self?.longest ?? 0, Double(now - last) / 1e6)
                    self?.beats += 1
                    last = now
                }
            }
        }
        func stop() -> Double { task?.cancel(); return longest }
    }

    static func realRenderer(_ s: O.Setup) {
        s.model.outputs.render = { recipe, palette, size, space in
            try await Task.detached(priority: .userInitiated) {
                try await WallpaperRenderer.ready().render(recipe: recipe, palette: palette, size: size, colorSpace: space)
            }.value
        }
    }

    @Test func eightKExportAndThreeDisplaySetAsDesktop() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        Self.realRenderer(s)
        s.editor.output.target = .preset(name: "8k")
        s.editor.exportRecord = WallpaperExportRecord(lastFolderBookmark: Data("ok:\(s.folder.path)".utf8),
                                                      lastFolderPath: s.folder.path)
        _ = try await WallpaperRenderer.ready()
        let id = s.editor.recipe.id

        // Before: the old path encoded on the main actor; this is that encode, timed on the main actor.
        let (document, palette) = try #require(s.model.currentDocument(id))
        let image = try await s.model.outputs.render(document.recipe, palette, WallpaperPreset.all[0].size, .sRGB)
        let before = try Speed.time { _ = try WallpaperImageFile.data(image, format: .png, title: "Dawn") }
        Speed.line(String(format: "wallpaper 8K PNG encode on the main actor (before): %.0f ms held", before.wall))

        let beat = Heartbeat()
        beat.start()
        let start = DispatchTime.now().uptimeNanoseconds
        await s.model.export(id, present: s.probe.present)
        let exportMS = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        let exportHeld = beat.stop()
        #expect(O.files(s.folder) == ["Dawn 7680x4320.png"])
        Speed.line(String(format: "wallpaper 8K PNG export: %.0f ms, main actor held at most %.1f ms (%d beats)",
                          exportMS, exportHeld, beat.beats))

        s.model.outputs.screens = {
            [WallpaperScreen(id: 1, name: "One", pixels: WallpaperPreset.all[0].size, isMain: true),
             WallpaperScreen(id: 2, name: "Two", pixels: WallpaperPreset.all[1].size, isMain: false),
             WallpaperScreen(id: 3, name: "Three", pixels: WallpaperPreset.all[2].size, isMain: false)]
        }
        let beat2 = Heartbeat()
        beat2.start()
        let start2 = DispatchTime.now().uptimeNanoseconds
        await s.model.setDesktop(id, present: s.probe.present)
        let desktopMS = Double(DispatchTime.now().uptimeNanoseconds - start2) / 1e6
        let desktopHeld = beat2.stop()
        #expect(s.desktop.sets.count == 3)
        Speed.line(String(format: "wallpaper Set as desktop, 8K 6K 5K: %.0f ms, main actor held at most %.1f ms (%d beats)",
                          desktopMS, desktopHeld, beat2.beats))
        #expect(exportHeld < 16 && desktopHeld < 16)
    }
}

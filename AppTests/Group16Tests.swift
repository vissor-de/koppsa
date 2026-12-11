import AppKit
import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Testing
@testable import Koppsa

/// Group 16 of the interaction audit: Start and the doors (B11, B16, B24, B29, B33, B37, B40, B52, C3, C14, C42,
/// C64). Logic and source tests only: nothing is put on screen.
@MainActor @Suite(.serialized) struct Group16Tests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    // MARK: B11 a starting point that cannot open says so

    @Test func b11AStartingPointThatCannotOpenSaysSo() async throws {
        let p = StartPalette(libraryID: "no-such-palette", name: "Harbour fog", hex: ["#334455"], detail: "calm, cool")
        let session = PaletteSession(destination: .start)
        var changed = 0
        #expect(!(await StartView.open(p, factory: nil, session: session) { changed += 1 }))
        #expect(Self.messages(session) == [StartView.openFailure("Harbour fog")])
        // Audit 2, I66: a failure is an error toast.
        #expect(session.toastCenter.toasts.first?.kind == .error)

        // A library id the store cannot copy: the same toast, and the window stays on Start.
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-g16-\(UUID().uuidString)")
        let suite = "koppsa-g16-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let factory = PaletteFactory(store: PaletteStore(root: root), catalog: catalog, naming: data.naming,
                                     defaults: defaults)
        #expect(!(await StartView.open(p, factory: factory, session: session) { changed += 1 }))
        #expect(Self.messages(session).count == 2 && changed == 0)
        #expect(session.destination == .start)
        #expect(StartView.openFailure("Harbour fog") == "Couldn’t open Harbour fog. Try again, or find it in Library.")
    }

    // MARK: B16 a quick drop before the header is read

    @Test func b16AQuickDropIsTakenOnceTheURLLoads() async throws {
        let url = URL(fileURLWithPath: "/tmp/koppsa-g16/fuji-dawn.jpg")
        let provider = NSItemProvider()
        provider.registerObject(ofClass: NSURL.self, visibility: .all) { completion in
            // The header read has not finished; the URL arrives a little later.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { completion(url as NSURL, nil) }
            return nil
        }
        let session = PaletteSession(destination: .start)
        #expect(ImageDropDelegate.deliver(read: nil, providers: [provider], session: session))
        let deadline = ContinuousClock.now + .seconds(3)
        while session.pendingImageURL == nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(session.pendingImageURL == url)
        #expect(session.destination == .image)
        // Nothing to load: refused.
        #expect(!ImageDropDelegate.deliver(read: nil, providers: [], session: PaletteSession(destination: .start)))
        // The drop is proposed as a copy before anything is read.
        let delegate = try Self.source("App/Start/ImageDrop.swift")
        #expect(delegate.contains("func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }"))
    }

    // MARK: B24, B29 the industry is read as a place, by its name

    @Test func b24AndB29MountFujiIsAPlaceAndMountainsLookLikeTheirSummary() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await model.run("calm mount fuji at dawn")
        let result = try #require(model.result)
        let fuji = try #require(result.parse.matched.first { $0.kind == .industry })
        #expect(fuji.id == "mountain-landscape")
        #expect(TopicField.kind(of: fuji, data: f.data) == "place")
        let entry = try #require(f.data.industries.first { $0.id == "mountain-landscape" })
        #expect(entry.group == .place && entry.title == "Mountains")
        #expect(TopicExplain.categoryLine(result.set.targets, result: result, data: f.data)
                == "Mountains usually look like slate blues, snow whites and pine greens.")
    }

    // MARK: B33 1 to 8 select a proposal

    @Test func b33NumberKeysSelectAProposal() async throws {
        #expect(TopicKey.number("1") == 1 && TopicKey.number("8") == 8)
        #expect(TopicKey.number("0") == nil && TopicKey.number("9") == nil && TopicKey.number("a") == nil)
        #expect(TopicKey.number("12") == nil)

        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        #expect(!model.select(number: 1), "nothing to select before results")
        await model.run("calm warm bold playful mount fuji at dawn")
        let count = try #require(model.result?.set.proposals.count)
        #expect(count >= 3)
        #expect(model.select(number: 3) && model.selected == 2)
        #expect(!model.select(number: count + 1) && model.selected == 2)
        let view = try Self.source("App/Topic/TopicView.swift")
        #expect(view.contains("if press.modifiers.isEmpty, let n = TopicKey.number(press.characters) {"))
    }

    // MARK: B37 Explain says what each word brought, by its colours

    @Test func b37ExplainNamesTheTonesEachWordBrought() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await model.run("mount fuji at dawn")
        let result = try #require(model.result)
        let p = try #require(model.selectedProposal)
        let names = PaletteLabel.toneNames(p.palette.tones.map(\.color), naming: f.data.naming)
        var brought = false
        for m in result.parse.matched {
            let tones = TopicExplain.toneNames(for: m.id, in: p, data: f.data)
            // Every name is one of the proposal's tones (an accent word's tone carries " accent").
            for t in tones {
                #expect(names.contains(t) || names.contains(String(t.dropLast(" accent".count))), "\(t)")
            }
            brought = brought || !tones.isEmpty
        }
        #expect(brought, "a word names at least one tone")
        let sentences = TopicExplain.sentences(p, result: result, data: f.data)
        #expect(sentences.contains { $0.rest.hasPrefix(" brings ") })
        let words = TopicExplain.wordsRead(p, result: result, data: f.data)
        #expect(words.contains { $0.detail.hasPrefix("place, ") })
        #expect(TopicExplain.list(["a", "b", "c"]) == "a, b and c")
        #expect(TopicExplain.list(["a"]) == "a")
    }

    // MARK: B40 Esc while explaining (verified)

    @Test func b40EscClosesExplain() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await model.run("mount fuji at dawn")
        let session = PaletteSession(destination: .topic)
        model.explaining = true
        #expect(EscapeRouter.escape(session, topic: model))
        #expect(!model.explaining)
        #expect(!EscapeRouter.escape(session, topic: model))
    }

    // MARK: B52 a door whose service is missing says so

    @Test func b52AMissingDoorSaysWhy() throws {
        let t = MainArea.unavailableText("Topic")
        #expect(t.title == "Topic is not available")
        #expect(t.detail.contains("couldn’t read the files Topic needs"))
        let main = try Self.source("App/Shell/MainArea.swift")
        for name in ["Topic", "Library", "Image", "Seed colour", "Harmony", "Your library", "Recently deleted",
                     "Curator", "Collections"] {
            #expect(main.contains("unavailable(\"\(name)\")"), "\(name)")
        }
    }

    // MARK: C3 a file dropped anywhere goes to the Image door

    @Test func c3AnUnreadableFileGoesToTheImageDoor() {
        let psd = URL(fileURLWithPath: "/tmp/brief-final.psd")
        #expect(!ImageDrop.accepts(psd))
        #expect(ImageDrop.takes(psd))
        #expect(!ImageDrop.takes(URL(fileURLWithPath: "/tmp/folder", isDirectory: true)))
        #expect(!ImageDrop.takes(URL(string: "https://example.com/a.png")!))
        let session = PaletteSession(destination: .start)
        #expect(ImageDrop.receive(psd, in: session))
        #expect(session.pendingImageURL == psd && session.destination == .image)
    }

    // MARK: C14 reading a new file keeps the photo shown

    /// Lets the first request through and holds the second until released.
    actor HoldSecond {
        private var waiter: CheckedContinuation<Void, Never>?
        private var released = false
        private(set) var arrivals = 0
        func pass() async {
            arrivals += 1
            guard arrivals > 1, !released else { return }
            await withCheckedContinuation { waiter = $0 }
        }
        func release() {
            released = true
            waiter?.resume()
            waiter = nil
        }
    }

    @Test func c14ANewFileKeepsTheOldPhotoWhileItIsRead() async throws {
        let hold = HoldSecond()
        let model = try ImageDoorTests.model(ExtractionService(beforeClustering: { await hold.pass() }))
        let url = try ImageDoorTests.fuji
        // A second file (a copy, so the extraction cache does not answer it at once).
        let copy = try ImageDoorTests.temporaryFile("fuji-copy.jpg", bytes: Data(contentsOf: url))
        defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
        await model.open(url)
        let shown = try #require(model.result)
        #expect(model.loading == nil && model.extractingURL == nil)

        // The photo and tones stay while the second is read; its picture and size are in `loading`.
        let second = Task { await model.open(copy) }
        let deadline = ContinuousClock.now + .seconds(20)
        while await hold.arrivals < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await hold.arrivals == 2)
        #expect(model.result?.file == shown.file)
        #expect(model.extractingURL == nil)
        // Audit 1, S33: the picture and size are read off the main thread, alongside the extraction.
        while model.loading?.pixelSize == nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.loading?.url == copy && model.loading?.pixelSize != nil)
        await hold.release()
        await second.value
        #expect(model.result?.file.name == "fuji-copy.jpg" && model.loading == nil)

        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains("if let loading = model.loading { reading(loading) } else { zone(unreadable) }"))
        #expect(view.contains("if let loading = model.loading {\n                ProgressView().controlSize(.small)"))
    }

    @Test func c14TheFirstFileShowsItsPictureWhileItIsRead() async throws {
        let gate = Gate()
        let model = try ImageDoorTests.model(ExtractionService(beforeClustering: { await gate.pass() }))
        let url = try ImageDoorTests.fuji
        let first = Task { await model.open(url) }
        let deadline = ContinuousClock.now + .seconds(20)
        while await gate.arrivals < 1, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await gate.arrivals == 1)
        #expect(model.result == nil)
        #expect(model.extractingURL == url)
        while model.loading?.thumbnail == nil, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.loading?.url == url && model.loading?.thumbnail != nil)
        await gate.release()
        await first.value
        #expect(model.result != nil && model.loading == nil && model.extractingURL == nil)
    }

    // MARK: C42 hovering a tone lights its regions; hovering the photo finds the nearest tone

    @Test func c42RegionsAndTheirMask() throws {
        // Left half red, right half blue.
        let image = try ImageSampleTests.image(width: 40, height: 20) { x, _ in x < 20 ? (255, 0, 0) : (0, 0, 255) }
        let s = try #require(ImageSampler(image: image))
        let red = try #require(OKLCH(hex: "#ff0000")), blue = try #require(OKLCH(hex: "#0000ff"))
        let map = try #require(s.regions(nearest: [red.lab, blue.lab], longSide: 20))
        #expect(map.width == 20 && map.height == 10)
        #expect(map.count(0) == 100 && map.count(1) == 100)
        #expect(map.labels[0] == 0 && map.labels[19] == 1)
        let mask = try #require(map.outsideMask(0))
        #expect(mask.width == 20 && mask.height == 10)
        let bytes = try #require(mask.dataProvider?.data as Data?)
        #expect(bytes[0] == 0, "the red tone’s own region is clear")
        #expect(bytes[19] == 255, "the rest is dimmed")
        #expect(s.regions(nearest: []) == nil)
    }

    @Test func c42TheModelFollowsThePointer() async throws {
        let model = try ImageDoorTests.model()
        await model.open(try ImageDoorTests.fuji)
        let tones = model.tones
        let first = try #require(tones.first)
        model.hoverCard(first.id, true)
        #expect(model.hoveredToneID == first.id)
        #expect(model.hoveredRegionMask != nil)
        let map = try #require(model.regionMap)
        #expect(tones.indices.contains { map.count($0) > 0 })
        model.hoverCard(first.id, false)
        #expect(model.hoveredToneID == nil && model.hoveredRegionMask == nil)

        model.hoverPhoto(at: CGPoint(x: 0.5, y: 0.5))
        let nearest = try #require(model.nearestHoveredToneID)
        #expect(tones.contains { $0.id == nearest })
        model.hoverPhoto(at: nil)
        #expect(model.nearestHoveredToneID == nil)

        #expect(ImagePinPulse.scale(on: false, phase: true, reduceMotion: false) == 1)
        #expect(ImagePinPulse.scale(on: true, phase: true, reduceMotion: false) == KMetrics.Image.pinPulseScale)
        #expect(ImagePinPulse.scale(on: true, phase: false, reduceMotion: true) == KMetrics.Image.pinPulseScale)
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains(".onHover { model.hoverCard(card.id, $0) }"))
        #expect(view.contains("model.hoverPhoto(at: nil)"))
    }

    // MARK: C64 the harmony wheel scrolls and takes a typed hue

    @Test func c64TheWheelScrollsAndTakesATypedHue() throws {
        #expect(KHarmonyWheelModel.parseHue("210") == 210)
        #expect(KHarmonyWheelModel.parseHue(" 210° ") == 210)
        #expect(KHarmonyWheelModel.parseHue("370") == 10)
        #expect(KHarmonyWheelModel.parseHue("-30") == 330)
        #expect(KHarmonyWheelModel.parseHue("360") == 0)
        #expect(KHarmonyWheelModel.parseHue("blue") == nil)
        #expect(KHarmonyWheelModel.parseHue("") == nil)
        #expect(KHarmonyWheelModel.parseHue("°") == nil)

        var m = KHarmonyWheelModel(baseHue: 100, stretch: 1, structure: .triad)
        #expect(!m.setHue("nope") && m.baseHue == 100)
        #expect(m.setHue("45°") && m.baseHue == 45)
        m.scroll(steps: 2)
        #expect(abs(m.baseHue - (45 + 2 * KHarmonyWheelModel.hueStep)) < 1e-9)
        m.scroll(steps: -20)
        #expect(abs(m.baseHue - Hue.normalised(45 - 18 * KHarmonyWheelModel.hueStep)) < 1e-9)

        let wheel = try Self.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        #expect(wheel.contains(".kScrollWheel { input in"))
        #expect(wheel.contains("if model.setHue(typed) { onCommit(model) }"))
        #expect(wheel.contains(".onExitCommand { endTyping() }"))
    }
}

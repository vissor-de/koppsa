import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

/// H7: the Seed colour door (screen 11) and the Harmony door with its structures (12, 39 to 43).
@MainActor @Suite(.serialized) struct SeedHarmonyTests {
    static func topicData() throws -> TopicData { try AppServices.bundledTopicData() }

    static func harmony() throws -> HarmonyDoorModel {
        HarmonyDoorModel(moods: HarmonyMood.drawn(from: try topicData()))
    }

    // MARK: a) Hex and LCH parsing

    @Test func parsesHexAndTheLibraryForms() throws {
        let six = try #require(SeedDoorModel.parse("#1f40b6"))
        #expect(six == OKLCH(RGB(hex: "#1f40b6")!))
        #expect(SeedDoorModel.parse("#1F40B6") == six)
        #expect(SeedDoorModel.parse("  #1f40b6 ") == six)
        let three = try #require(SeedDoorModel.parse("#fa0"))
        #expect(three == OKLCH(RGB(hex: "#ffaa00")!))
        let lch = try #require(SeedDoorModel.parse("oklch(43.1% 0.190 266)"))
        #expect(abs(lch.L - 0.431) < 1e-12 && abs(lch.C - 0.190) < 1e-12 && abs(lch.h - 266) < 1e-12)
        let fraction = try #require(SeedDoorModel.parse("oklch(0.431 0.19 266)"))
        #expect(abs(fraction.L - 0.431) < 1e-12)
        // The parser is the library search's (H5).
        for text in ["#1f40b6", "#fa0", "oklch(43.1% 0.190 266)"] {
            guard case .colour(let c) = LibraryCatalog.detect(text) else { Issue.record("\(text)"); continue }
            #expect(SeedDoorModel.parse(text) == c)
        }
    }

    @Test func rejectsWhatIsNotAColour() {
        // Group 7A: hex without #, #rrggbbaa, named colours and rgb() are read now (SeedParserTests).
        for text in ["", "   ", "#1f40b", "#12345g", "blu", "oklch(143% 0.1 20)",
                     "oklch(0.5 0.1)", "oklch(a b c)", "rgb(1, 2)", "#"] {
            #expect(SeedDoorModel.parse(text) == nil, "\(text)")
        }
    }

    @Test func invalidInputKeepsTheLastValidSeed() {
        let model = SeedDoorModel()
        model.setText("#c85c2e")
        let proposals = model.proposals
        #expect(model.seed == OKLCH(RGB(hex: "#c85c2e")!))
        model.setText("#c85c2")
        #expect(model.text == "#c85c2")
        #expect(model.seed == OKLCH(RGB(hex: "#c85c2e")!))
        #expect(model.proposals == proposals)
        model.setText("oklch(60% 0.12 140)")
        model.commit()
        #expect(model.seed == OKLCH(L: 0.60, C: 0.12, h: 140))
        // Values show as L, C, H, never as the function (doc 07 8.1).
        #expect(model.lchText == "L 60.0 · C 0.120 · H 140")
        #expect(!model.lchText.lowercased().contains("ok"))
    }

    // MARK: b) The seed stays locked

    @Test(arguments: ["#1f40b6", "#fdaa24", "#efeeff", "#050d39", "#808080", "#ff0000"])
    func theSeedStaysLockedAndUnchanged(hex: String) {
        let model = SeedDoorModel()
        model.setText(hex)
        let seed = OKLCH(RGB(hex: hex)!)
        #expect(model.proposals == SeedGenerator.proposals(seed: seed))
        #expect(model.proposals.map(\.kind) == SeedProposalKind.allCases)
        #expect(model.cards.map(\.title) == ["Analogous", "Complementary", "Muted companion", "High contrast"])
        for (card, proposal) in zip(model.cards, model.proposals) {
            let first = proposal.palette.tones[0]
            #expect(first.locked && first.origin == .seed)
            #expect(first.color == seed)
            #expect(proposal.palette.tones.dropFirst().allSatisfy { !$0.locked })
            // The strip: lightest first, the seed's lock badge on the seed only.
            #expect(card.tones.map(\.colour.L) == card.tones.map(\.colour.L).sorted(by: >))
            #expect(card.tones.filter(\.locked).map(\.colour) == [seed])
            #expect(card.tones.count == proposal.palette.tones.count)
        }
    }

    @Test func contrastLineComesFromTheDefaultRoles() throws {
        let model = SeedDoorModel()
        #expect(model.hexText == "#1f40b6")
        #expect(model.lchText == "L 43.1 · C 0.190 · H 266")
        for (card, proposal) in zip(model.cards, model.proposals) {
            let p = proposal.palette
            let roles = Roles.automatic(for: p)
            let bg = try #require(Self.colour(roles.background, in: p))
            let text = try #require(Self.colour(roles.text, in: p))
            let want = String(format: "text %.1f:1 · seed %.1f:1", WCAG.ratio(text, bg), WCAG.ratio(p.tones[0].color, bg))
            #expect(card.contrast == want)
            print("H7 seed \(card.title): \(card.contrast) \(p.tones.map(\.hex).joined(separator: " "))")
        }
    }

    static func colour(_ source: RoleSource, in p: Palette) -> OKLCH? {
        switch source {
        case .tone(let id): p.displayed.tones.first { $0.id == id }?.color
        case .synthesised(let c): c
        }
    }

    // MARK: c) A picked colour handed over

    @Test func pickedColourOpensTheSeedDoorAndIsCleared() {
        let session = PaletteSession(destination: .image)
        let picked = OKLCH(L: 0.72, C: 0.15, h: 60)
        // What the Image door does with no image open (H6).
        session.pendingSeedColor = picked
        session.destination = .seed
        let model = SeedDoorModel()
        model.consumePending(in: session)
        #expect(session.pendingSeedColor == nil)
        #expect(session.destination == .seed)
        #expect(model.seed == picked)
        #expect(model.proposals == SeedGenerator.proposals(seed: picked))
        #expect(model.proposals.allSatisfy { $0.palette.tones[0].color == picked && $0.palette.tones[0].locked })
        // Nothing pending: nothing changes.
        model.consumePending(in: session)
        #expect(model.seed == picked)
    }

    // MARK: d) Structures

    @Test func drawnStructuresAreTheEngines() throws {
        let model = try Self.harmony()
        #expect(HarmonyDoorModel.structures == HarmonyStructure.allCases)
        #expect(HarmonyDoorModel.structures.map(HarmonyDoorModel.label)
                == ["Analogous", "Complementary", "Split", "Triad", "Square", "Rectangle"])
        #expect(model.structure == .triad && model.baseHue == 266)
        #expect(model.moods.map(\.id) == ["calm", "bold", "airy", "moody", "earthy"])
        #expect(model.mood?.id == "calm")
        for s in HarmonyDoorModel.structures {
            model.setStructure(s)
            #expect(model.palette == HarmonyGenerator.palette(model.settings))
            #expect(model.settings.structure == s && model.settings.baseHue == 266)
            let slots = model.palette.tones.prefix(s.offsets.count)
            for (tone, offset) in zip(slots, s.offsets) {
                let want = Hue.normalised(266 + offset * model.stretch)
                #expect(abs(Hue.difference(from: want, to: tone.color.h)) <= 0.5, "\(s)")
            }
            print("H7 harmony \(s): \(model.stretchText) \(model.palette.tones.map(\.hex).joined(separator: " "))")
        }
    }

    @Test func perStructureScreens() throws {
        let model = try Self.harmony()
        let want: [HarmonyStructure: (stretch: String, fixed: Bool, description: String, result: String)] = [
            .analogous: ("30°", false, "Neighbouring hues. Calm and close, with one colour family leading.",
                         "Result, 5 tones with light ground and dark anchor"),
            .complementary: ("fixed", true, "Opposite hues. The strongest contrast; keep one side small.",
                             "Result, 5 tones with light ground and dark anchor"),
            .split: ("30°", false, "The base and the two neighbours of its opposite. Contrast with less tension.",
                     "Result, 5 tones with light ground and dark anchor"),
            .triad: ("1.00×", false, "Three hues evenly spaced. Lively, so let one lead.", "Result, with light ground and dark anchor"),
            .square: ("fixed", true, "Four hues evenly spaced. Rich, so let one lead and the rest support.",
                      "Result, 5 tones with light ground and dark anchor"),
            .rectangle: ("60°", false, "Two opposite pairs. Stretch moves the pairs closer or further apart.",
                         "Result, 5 tones with light ground and dark anchor"),
        ]
        for s in HarmonyDoorModel.structures {
            model.setStructure(s)
            let w = try #require(want[s])
            #expect(model.stretchText == w.stretch, "\(s)")
            #expect(model.stretchFixed == w.fixed, "\(s)")
            // Audit 2, I36: the sentence is the segment's hover text and hint, one for every structure.
            #expect(model.structureDescription == w.description, "\(s)")
            #expect(model.resultLabel == w.result, "\(s)")
        }
        // A fixed structure keeps the stretch at 1, even when a handle is dragged.
        model.setStructure(.square)
        var wheel = model.wheel
        wheel.drag(handle: 1, to: 266 + 60)
        model.setWheel(wheel)
        #expect(model.stretch == 1)
        // A stretchable one follows the handle within the engine's range.
        model.setStructure(.analogous)
        wheel = model.wheel
        wheel.drag(handle: 2, to: 266 + 40)
        model.setWheel(wheel)
        #expect(abs(model.stretch - 40.0 / 30) < 1e-9)
        #expect(model.stretchText == "40°")
        model.setStretchDegrees(100)
        #expect(model.stretch == HarmonySettings.stretchRange.upperBound)
        #expect(model.palette == HarmonyGenerator.palette(model.settings))
    }

    @Test func keyboardStepTurnsEverySlotByTheSameAngle() throws {
        let model = try Self.harmony()
        for s in HarmonyDoorModel.structures {
            model.setStructure(s)
            let before = model.palette.tones.prefix(s.offsets.count).map(\.color.h)
            let handlesBefore = model.wheel.handleHues
            model.turn(by: KHarmonyWheelModel.hueStep)
            let after = model.palette.tones.prefix(s.offsets.count).map(\.color.h)
            #expect(model.palette == HarmonyGenerator.palette(model.settings))
            for (a, b) in zip(before, after) {
                #expect(abs(Hue.difference(from: a, to: b) - KHarmonyWheelModel.hueStep) <= 0.5, "\(s): \(a) -> \(b)")
            }
            for (a, b) in zip(handlesBefore, model.wheel.handleHues) {
                #expect(abs(Hue.difference(from: a, to: b) - KHarmonyWheelModel.hueStep) <= 1e-9)
            }
            model.turn(by: -KHarmonyWheelModel.hueStep)
            #expect(abs(model.baseHue - 266) <= 1e-9)
        }
    }

    @Test func moodSetsLightnessAndChromaFromItsAxes() throws {
        let data = try Self.topicData()
        let model = try Self.harmony()
        for mood in model.moods {
            let entry = try #require(data.vocabulary.first { $0.id == mood.id })
            let key = entry.axes[.key]?.ideal ?? Axis.key.neutralPoint
            let contrast = entry.axes[.contrast]?.ideal ?? Axis.contrast.neutralPoint
            let chroma = entry.axes[.chroma]?.ideal ?? Axis.chroma.neutralPoint
            #expect(abs(mood.lightness.lowerBound - max(key - contrast / 2, 0.08)) < 1e-12, "\(mood.id)")
            #expect(abs(mood.lightness.upperBound - min(key + contrast / 2, 0.97)) < 1e-12, "\(mood.id)")
            model.setMood(mood)
            #expect(model.settings.lightness == mood.lightness)
            #expect(model.baseChroma == chroma)
            #expect(model.palette == HarmonyGenerator.palette(model.settings))
            // The base hue slot sits at the middle of the span.
            let base = model.palette.tones[0].color.L
            print("H7 mood \(mood.id): L \(mood.lightness) C \(chroma), base L \(base)")
        }
        // The base chroma ruler still moves after a mood.
        model.setBaseChroma(0.2)
        #expect(model.settings.baseChroma == 0.2 && model.mood != nil)
        model.setBaseChroma(0.9)
        #expect(model.baseChroma == HarmonySettings.baseChromaRange.upperBound)
    }

    // MARK: e) fromGenerated

    @Test func fromGeneratedCreatesTheDocumentAndOpensIt() async throws {
        let data = try Self.topicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-h7-store-\(UUID().uuidString)")
        let suite = "koppsa-h7-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = PaletteStore(root: root)
        let factory = PaletteFactory(store: store, catalog: catalog, naming: data.naming, defaults: defaults)

        // Seed: each proposal opens with its own palette and name.
        let seed = SeedDoorModel()
        for card in seed.cards {
            let session = PaletteSession(destination: .seed)
            let id = try await seed.open(card.kind, factory: factory, session: session)
            #expect(session.destination == .palette(id))
            let doc = try await store.load(id)
            let palette = try #require(seed.proposals.first { $0.kind == card.kind }).palette
            #expect(doc.name == card.title)
            #expect(doc.palette.tones == palette.tones)
            #expect(doc.palette.source == palette.source)
            #expect(doc.palette.tones[0].locked)
            #expect(doc.roles == Roles.automatic(for: doc.palette))
            #expect(doc.tokens == TokenSystem.build(palette: doc.palette, roles: doc.roles, naming: data.naming))
            #expect(doc.topic == nil && doc.libraryOrigin == nil)
        }
        #expect(defaults.bool(forKey: PaletteFactory.createdFirstPaletteKey))

        // Harmony: the live palette.
        let harmony = try Self.harmony()
        harmony.setStructure(.split)
        let session = PaletteSession(destination: .harmony)
        let id = try await harmony.open(factory: factory, session: session)
        #expect(session.destination == .palette(id))
        let doc = try await store.load(id)
        #expect(doc.palette.tones == harmony.palette.tones)
        #expect(doc.palette.source == .harmony(structure: "split", baseHue: 266))
        #expect(doc.name == harmony.palette.name)
        #expect(doc.roles == Roles.automatic(for: doc.palette))
        #expect(doc.tokens == TokenSystem.build(palette: doc.palette, roles: doc.roles, naming: data.naming))
    }

    // MARK: f) Determinism

    @Test func sameInputSameOutput() throws {
        let a = SeedDoorModel(), b = SeedDoorModel()
        a.setText("#c85c2e")
        b.setText("#C85C2E")
        #expect(a.proposals == b.proposals)
        #expect(a.cards == b.cards)

        let h1 = try Self.harmony(), h2 = try Self.harmony()
        for h in [h1, h2] {
            h.setStructure(.rectangle)
            h.setMood(h.moods[3])
            h.turn(by: KHarmonyWheelModel.hueStep * 5)
            h.setStretchDegrees(45)
        }
        #expect(h1.palette == h2.palette)
        #expect(h1.palette.id == h2.palette.id)
        #expect(h1.strip == h2.strip)
    }
}

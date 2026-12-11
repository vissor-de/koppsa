import Foundation
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K6: Describe it (doc 10 5.6): the intent, the keyword interpreter, the mapper, the model path and the names.
@Suite struct DescribeTests {
    typealias I = WallpaperIntent

    static func parse(_ text: String) -> WallpaperWordsResult { WallpaperWords.shared.parse(text) }
    static func intent(_ text: String) -> I { parse(text).intent }

    // MARK: Keyword interpreter

    @Test func theTableIsAboutAHundredAndTwentyWordsInSevenCategories() {
        let e = WallpaperWords.shared.entries
        #expect((110...135).contains(e.count))
        #expect(Set(e.map(\.category)) == ["mood", "texture", "shape", "light", "density", "size", "direction"])
        #expect(Set(e.map { $0.word }).count == e.count, "each word once")
        for x in e {
            let fields = x.intent
            let numbers = [fields.softness, fields.contrast, fields.grain, fields.blur, fields.complexity, fields.scale]
            #expect(numbers.compactMap { $0 }.allSatisfy(I.unitRange.contains), "\(x.word)")
            for t in [fields.leadTone, fields.groundTone].compactMap({ $0 }) { #expect(["lightest", "darkest"].contains(t)) }
        }
        // Every form has words.
        #expect(Set(e.compactMap(\.intent.form)) == Set(WallpaperForm.allCases))
    }

    @Test func theBriefsSentence() {
        let r = Self.parse("calm foggy morning over the lake, soft and grainy")
        let i = r.intent
        #expect(i.form == nil, "no form word, so no form")
        #expect(i.softness == 0.85 && i.contrast == 0.3 && i.grain == 0.3 && i.grainSize == .medium)
        #expect(i.blend == .soft && i.blur == 0.3 && i.leadTone == .lightest)
        #expect(r.understood == ["calm", "foggy", "morning", "soft", "grainy"])
        #expect(r.unknown == ["lake"], "lake is not in the vocabulary, ignored")
        #expect(i.usedWords == ["calm", "foggy", "morning", "soft", "grainy"])
    }

    @Test(arguments: [
        ("calm", I(contrast: 0.3, blend: .soft)),
        ("quiet and still", I(contrast: 0.3, blend: .soft)),
        ("bold, loud", I(contrast: 0.85, blend: .vivid)),
        ("hazy", I(softness: 0.85, blur: 0.3)),
        ("misty", I(softness: 0.85, blur: 0.3)),
        ("grainy film", I(grain: 0.3, grainSize: .medium)),
        ("paper", I(grain: 0.3, grainSize: .medium)),
        ("rough", I(grain: 0.5, grainSize: .coarse)),
        ("waves", I(form: .bands)),
        ("by the sea shore", I(form: .bands)),
        ("ripples on a pond", I(form: .rings)),
        ("northern lights", I(form: .aurora)),
        ("glow", I(form: .aurora)),
        ("lines", I(form: .stripes)),
        ("mosaic", I(form: .tiles)),
        ("halftone", I(form: .dots)),
        ("smoke", I(form: .flow)),
        ("silk cloth", I(form: .mesh)),
        ("sweep", I(form: .linear)),
        ("sunburst", I(form: .conic)),
        ("halo", I(form: .radial)),
        ("deep night", I(leadTone: .darkest, groundTone: .darkest)),
        ("bright airy dawn", I(leadTone: .lightest)),
        ("simple minimal", I(complexity: 0.2)),
        ("busy and rich", I(complexity: 0.8)),
        ("big", I(scale: 0.8)),
        ("tiny", I(scale: 0.2)),
        ("vertical", I(angle: 180)),
        ("horizontal", I(angle: 90)),
        ("diagonal", I(angle: 135)),
        ("out of focus", I(softness: 0.9, blur: 0.6)),
        ("CALM, Foggy", I(softness: 0.85, contrast: 0.3, blur: 0.3, blend: .soft)),
    ])
    func eachPhraseGivesItsIntent(text: String, expected: I) {
        var got = Self.intent(text)
        got.usedWords = []
        #expect(got == expected, "\(text)")
    }

    @Test func modifiersChangeTheNextWord() {
        #expect(Self.intent("not calm").contrast == 0.7)
        #expect(Self.intent("not calm").blend == .vivid)
        #expect(abs((Self.intent("very grainy").grain ?? 0) - 0.45) < 1e-9)
        let slightly = Self.intent("slightly soft")
        #expect(abs((slightly.softness ?? 0) - 0.675) < 1e-9 && slightly.blur == 0.15)
        let notGrainy = Self.intent("not grainy")
        #expect(notGrainy.grain == 0 && notGrainy.grainSize == nil)
        #expect(Self.intent("a bit rough").grain == 0.25)
        #expect(Self.intent("not waves").form == nil)
        #expect(Self.intent("not dark").leadTone == .lightest)
        // A modifier reaches only the next word.
        #expect(Self.intent("very calm grainy").grain == 0.3)
    }

    @Test func laterWordsWinAndTheMostMentionedFormWins() {
        let i = Self.intent("rough paper")
        #expect(i.grain == 0.3 && i.grainSize == .medium, "paper comes later")
        #expect(Self.intent("paper rough").grainSize == .coarse)
        #expect(Self.intent("calm then bold").contrast == 0.85)
        #expect(Self.intent("waves of rings, ripples and a pond").form == .rings, "most mentioned")
        #expect(Self.intent("waves and rings").form == .bands, "a tie goes to the first")
        #expect(Self.intent("lake").isEmpty)
        #expect(Self.parse("lake").unknown == ["lake"])
        #expect(Self.parse("over the and").marks.isEmpty, "stop words stay plain")
    }

    // MARK: Mapper

    static let full = I(form: nil, softness: 0.9, contrast: 0.8, grain: 0.4, blur: 0.5, complexity: 1, scale: 1,
                        grainSize: .coarse, blend: .vivid, angle: 135, leadTone: .lightest, groundTone: .darkest)

    @Test func everyFormTakesAFullIntentInsideItsRanges() throws {
        let palette = WP.palette
        let ids = Set(palette.tones.map(\.id))
        for form in WallpaperForm.allCases {
            let start = try WallpaperRecipe.makeDefault(form: form, palette: palette, seed: 7)
            for intent in [Self.full, { var i = Self.full; i.complexity = 0; i.scale = 0; i.angle = 0; return i }()] {
                let r = try IntentMapper.apply(intent, to: start, palette: palette)
                #expect(r == r.validated(), "\(form): every value in its range")
                #expect(r.form == form)
                #expect(r.finish.grainAmount == intent.grain && r.finish.grainSize == .coarse && r.finish.blend == .vivid)
                #expect(r.finish.blur == 50)
                #expect(Set(IntentMapper.refs(r.formParams).map(\.tone)).isSubset(of: ids), "\(form): palette tones only")
                #expect(r.paletteID == start.paletteID && r.tones == start.tones && r.frozen == start.frozen)
            }
            // An empty intent changes nothing.
            #expect(try IntentMapper.apply(I(), to: start, palette: palette) == start, "\(form)")
        }
    }

    @Test func theMappingTables() throws {
        let palette = WP.palette
        func applied(_ form: WallpaperForm, _ i: I) throws -> WallpaperRecipe {
            try IntentMapper.apply(i, to: WallpaperRecipe.makeDefault(form: form, palette: palette, seed: 3), palette: palette)
        }
        guard case .mesh(let m) = try applied(.mesh, I(softness: 0.9, contrast: 0.6, complexity: 1)).formParams else { Issue.record(); return }
        #expect(m.columns == 6 && m.rows == 6 && m.smoothness == 0.9 && m.points.allSatisfy { $0.pinch == 0.6 })
        guard case .aurora(let a) = try applied(.aurora, I(softness: 0.3, complexity: 0)).formParams else { Issue.record(); return }
        #expect(a.shapes.count == 3 && a.softness == 0.3)
        guard case .bands(let b) = try applied(.bands, I(softness: 0.7, complexity: 1, angle: 90)).formParams else { Issue.record(); return }
        #expect(b.bands.count == 12 && b.edge == 0.7 && b.direction == 270)
        guard case .rings(let rr) = try applied(.rings, I(complexity: 0)).formParams else { Issue.record(); return }
        #expect(rr.rings.count == 2)
        guard case .stripes(let s) = try applied(.stripes, I(complexity: 1, angle: 90)).formParams else { Issue.record(); return }
        #expect(s.stripes.count == 30 && s.angle == 90)
        guard case .tiles(let t) = try applied(.tiles, I(scale: 1)).formParams else { Issue.record(); return }
        #expect(t.columns == 4)
        guard case .dots(let d) = try applied(.dots, I(scale: 0, angle: 90)).formParams else { Issue.record(); return }
        #expect(d.spacing == 10 && abs(d.start.y - d.end.y) < 1e-9 && d.end.x > d.start.x)
        guard case .flow(let f) = try applied(.flow, I(contrast: 0.2, complexity: 1, scale: 1)).formParams else { Issue.record(); return }
        #expect(f.detail == 6 && f.scale == 1 && f.contrast == 0.2)
        guard case .linear(let l) = try applied(.linear, I(angle: 180)).formParams else { Issue.record(); return }
        #expect(l.angle == 180)
        // Softness with no blur raises the blur.
        #expect(try applied(.mesh, I(softness: 0.5)).finish.blur == 10)
    }

    @Test func aFormSwitchesFirstAndTonesTradePlaces() throws {
        let palette = WP.palette
        let mesh = try WallpaperRecipe.makeDefault(form: .mesh, palette: palette, seed: 3)
        let r = try IntentMapper.apply(I(form: .aurora, groundTone: .lightest), to: mesh, palette: palette)
        #expect(r.form == .aurora && r.id == mesh.id && r.name == mesh.name)
        let tones = IntentTone.of(try ToneTable(recipe: r, palette: palette))
        let lightest = try #require(IntentTone.resolve(.lightest, in: tones))
        guard case .aurora(let a) = r.formParams else { Issue.record(); return }
        #expect(a.ground.tone == lightest.id)
        // The lead takes the first stop of a linear, by trading places: the same tones, the same count.
        let linear = try WallpaperRecipe.makeDefault(form: .linear, palette: palette, seed: 3)
        let led = try IntentMapper.apply(I(leadTone: .darkest), to: linear, palette: palette)
        let darkest = try #require(IntentTone.resolve(.darkest, in: tones))
        #expect(led.formParams.stops[0].tone.tone == darkest.id)
        let after: [String] = led.formParams.stops.map { $0.tone.tone.uuidString }.sorted()
        let before: [String] = linear.formParams.stops.map { $0.tone.tone.uuidString }.sorted()
        #expect(after == before)
        // What changed, for the applied line.
        let line = IntentMapper.changes(I(softness: 0.9, grain: 0.3, grainSize: .medium, blend: .soft, groundTone: .darkest),
                                        tones: tones)
        #expect(line == ["softness 0.90", "grain 0.30 medium", "blend Soft", "\(darkest.name) as ground"])
        // Screen 93: the brief's sentence with "glow": the form, then softness, contrast, grain, blend and the lead.
        let glow = Self.intent("calm foggy morning glow over the lake, soft and grainy")
        #expect(glow.form == .aurora)
        let lead = try #require(IntentTone.resolve(.lightest, in: tones))
        #expect(IntentMapper.changes(glow, tones: tones)
                == ["softness 0.85", "contrast 0.30", "grain 0.30 medium", "blend Soft", "\(lead.name) leads"])
        #expect(IntentMapper.changes(I(blur: 0.4), tones: tones) == ["blur 0.40"])
    }

    // MARK: Model path (a fake model)

    struct FakeModel: WallpaperIntentModel {
        var fields = WallpaperModelFields()
        var delay = 0.0
        var fails = false
        struct Failed: Error {}
        func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            if fails { throw Failed() }
            return fields
        }
    }

    static let tones = [IntentTone(id: UUID(), name: "Snow", lightness: 0.95), IntentTone(id: UUID(), name: "Night", lightness: 0.2)]

    @Test func theModelFillsAndTheWordsFillTheRest() async {
        let model = FakeModel(fields: WallpaperModelFields(form: "aurora", softness: 0.9, groundTone: "Night",
                                                           usedWords: ["foggy", "lake"]))
        let d = WallpaperHybridDescriber(model: model)
        #expect(d.engine == .model && d.engine.rawValue == "On-device model")
        let i = await d.interpret("calm foggy morning over the lake, soft and grainy", tones: Self.tones)
        #expect(i.form == .aurora && i.softness == 0.9 && i.groundTone == .tone(Self.tones[1].id))
        #expect(i.contrast == 0.3 && i.grain == 0.3, "the keyword pass fills what the model left empty")
        #expect(i.usedWords.starts(with: ["foggy", "lake"]))
    }

    @Test func timeoutsAndErrorsFallBackSilently() async {
        let keyword = Self.intent("calm grainy")
        let slow = WallpaperHybridDescriber(model: FakeModel(fields: WallpaperModelFields(form: "rings"), delay: 5), timeout: 0.1)
        #expect(await slow.interpret("calm grainy", tones: Self.tones) == keyword)
        let failing = WallpaperHybridDescriber(model: FakeModel(fails: true))
        #expect(await failing.interpret("calm grainy", tones: Self.tones) == keyword)
        #expect(WallpaperWordsDescriber().engine.rawValue == "Built-in words")
    }

    @Test func invalidValuesAreRejected() {
        let f = WallpaperModelFields(form: "spiral", softness: 1.4, contrast: -0.2, grain: .nan, blur: 0.5, angle: 400,
                                     grainSize: "huge", blend: "neon", leadTone: "Crimson", groundTone: "Snow",
                                     usedWords: ["calm", "volcano", "CALM"])
        let i = WallpaperHybridDescriber.checked(f, tones: Self.tones, textWords: ["calm", "lake"])
        #expect(i.form == nil && i.softness == nil && i.contrast == nil && i.grain == nil && i.angle == nil)
        #expect(i.grainSize == nil && i.blend == nil && i.leadTone == nil)
        #expect(i.blur == 0.5 && i.groundTone == .tone(Self.tones[0].id))
        #expect(i.usedWords == ["calm"], "words outside the text are dropped")
        #expect(WallpaperHybridDescriber.words(of: "Calm, calm LAKE") == ["calm", "lake"])
    }

    @Test func theModelPathRunsOnlyWhereAvailable() async {
        let preferred = WallpaperDescribers.preferred(forceKeyword: false)
        #expect(preferred.engine == (WallpaperDescribers.modelAvailable ? .model : .words))
        #expect(WallpaperDescribers.preferred(forceKeyword: true).engine == .words)
        #expect(WallpaperDescribers.forceKeywordDefaultsKey == "KoppsaForceKeywordInterpreter")
        guard WallpaperDescribers.modelAvailable else { return }
        // On a Mac with the model: a real request returns an intent the mapper accepts.
        let i = await preferred.interpret("calm foggy morning, soft and grainy", tones: Self.tones)
        #expect(i == i.validated())
    }

    // MARK: Names

    @Test func theNameRuleForEveryForm() {
        let expected: [WallpaperForm: String] = [
            .linear: "Dawn sweep", .radial: "Dawn glow", .conic: "Dawn dial", .mesh: "Dawn fabric", .aurora: "Dawn haze",
            .bands: "Dawn waves", .rings: "Dawn ripple", .stripes: "Dawn lines", .tiles: "Dawn grid", .dots: "Dawn field",
            .flow: "Dawn marble",
        ]
        for form in WallpaperForm.allCases { #expect(WallpaperNames.rule(palette: "Fuji dawn", form: form) == expected[form]) }
        #expect(WallpaperNames.rule(palette: "ocean", form: .mesh) == "Ocean fabric")
        #expect(WallpaperNames.rule(palette: "", form: .mesh) == "Wallpaper fabric")
        #expect(WallpaperNames.numbered("Dawn fabric", taken: ["Other"]) == "Dawn fabric")
        #expect(WallpaperNames.numbered("Dawn fabric", taken: ["dawn fabric", "Dawn fabric 2"]) == "Dawn fabric 3")
    }

    struct FakeNamer: WallpaperNamer {
        var name = "night haze"
        var delay = 0.0
        func name(palette: String, form: WallpaperForm, tones: [String]) async throws -> String {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            return name
        }
    }

    @Test func modelNamesAreCheckedAndMustArriveInTime() async {
        #expect(WallpaperNames.checkedModelName("night haze") == "Night haze")
        #expect(WallpaperNames.checkedModelName("  Quiet   Tide ") == "Quiet tide")
        #expect(WallpaperNames.checkedModelName("One") == nil)
        #expect(WallpaperNames.checkedModelName("Three word name") == nil)
        #expect(WallpaperNames.checkedModelName("Dawn 2") == nil, "letters only")
        #expect(WallpaperNames.checkedModelName("Extraordinarily luminescent") == nil, "at most 24 characters")
        #expect(WallpaperNames.checkedModelName("Blood moon") == nil, "blocklist")
        #expect(await WallpaperNames.modelName(FakeNamer(), palette: "Fuji dawn", form: .aurora, tones: []) == "Night haze")
        #expect(await WallpaperNames.modelName(FakeNamer(delay: 3), palette: "Fuji dawn", form: .aurora, tones: [],
                                               deadline: 0.2) == nil, "too late")
    }
}

import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// A mood word on the Harmony door (screen 12): the lightness span and chroma it sets, from its axes (doc 03 12).
/// The span is doc 03 9 step 4: key ± contrast / 2, clamped to 0.08 ... 0.97; an axis the word leaves out sits at
/// its neutral point. The chroma is the word's chroma ideal, within the engine's base chroma range.
struct HarmonyMood: Sendable, Hashable, Identifiable {
    let id: String
    let lightness: ClosedRange<Double>
    let chroma: Double

    /// The five words screen 12 draws, in its order.
    static let drawnIDs = ["calm", "bold", "airy", "moody", "earthy"]
    static let lightnessClamp = 0.08...0.97

    init(entry: VocabularyEntry) {
        id = entry.id
        let key = entry.axes[.key]?.ideal ?? Axis.key.neutralPoint
        let contrast = entry.axes[.contrast]?.ideal ?? Axis.contrast.neutralPoint
        let lo = max(key - contrast / 2, Self.lightnessClamp.lowerBound)
        let hi = min(key + contrast / 2, Self.lightnessClamp.upperBound)
        lightness = min(lo, hi)...max(lo, hi)
        let c = entry.axes[.chroma]?.ideal ?? Axis.chroma.neutralPoint
        chroma = min(max(c, HarmonySettings.baseChromaRange.lowerBound), HarmonySettings.baseChromaRange.upperBound)
    }

    /// The drawn words found in the vocabulary, in the drawn order.
    static func drawn(from data: TopicData) -> [HarmonyMood] {
        drawnIDs.compactMap { id in data.vocabulary.first { $0.id == id }.map(HarmonyMood.init(entry:)) }
    }
}

/// The Harmony door (screens 12 and 39 to 43, doc 02 8.2): the wheel's base hue, structure and stretch, the base
/// chroma and one mood word. Every change reruns the harmony generator.
@Observable @MainActor final class HarmonyDoorModel {
    /// Every structure the design draws, in its order.
    static let structures: [HarmonyStructure] = [.analogous, .complementary, .split, .triad, .square, .rectangle]
    /// Screen 12: triad on Fuji's hue (example content, doc 07 section 4).
    static let initialHue = 266.0
    static let initialStructure = HarmonyStructure.triad

    private(set) var wheel: KHarmonyWheelModel
    private(set) var baseChroma: Double
    private(set) var mood: HarmonyMood?
    let moods: [HarmonyMood]

    init(moods: [HarmonyMood]) {
        self.moods = moods
        wheel = KHarmonyWheelModel(baseHue: Self.initialHue, stretch: 1, structure: Self.initialStructure)
        baseChroma = HarmonySettings(baseHue: Self.initialHue, structure: Self.initialStructure).baseChroma
        // Screen 12 draws calm selected.
        if let calm = moods.first { setMood(calm) }
    }

    var structure: HarmonyStructure { wheel.structure }
    var baseHue: Double { wheel.baseHue }
    var stretch: Double { wheel.stretch }

    var settings: HarmonySettings {
        HarmonySettings(baseHue: wheel.baseHue, structure: wheel.structure, stretch: wheel.stretch,
                        baseChroma: baseChroma, lightness: mood?.lightness)
    }

    var palette: Palette { HarmonyGenerator.palette(settings) }

    // MARK: Changes

    func setStructure(_ s: HarmonyStructure) {
        wheel.structure = s
        if Self.isFixed(s) { wheel.stretch = 1 }
    }

    /// The wheel's turn and handle drags (H1b). A fixed structure keeps its stretch.
    func setWheel(_ m: KHarmonyWheelModel) {
        var m = m
        if Self.isFixed(m.structure) { m.stretch = 1 }
        wheel = m
    }

    func turn(by degrees: Double) { wheel.turn(by: degrees) }

    func setStretch(_ value: Double) {
        guard !stretchFixed else { return }
        let r = HarmonySettings.stretchRange
        wheel.stretch = min(max(value, r.lowerBound), r.upperBound)
    }

    /// The stretch ruler in degrees (analogous, split, rectangle).
    func setStretchDegrees(_ degrees: Double) {
        guard let unit = Self.unitAngle(structure) else { return setStretch(degrees) }
        setStretch(degrees / unit)
    }

    func setBaseChroma(_ value: Double) {
        let r = HarmonySettings.baseChromaRange
        baseChroma = min(max(value, r.lowerBound), r.upperBound)
    }

    func setMood(_ m: HarmonyMood) {
        mood = m
        baseChroma = m.chroma
    }

    /// Creates the live palette and opens it in Iterate.
    @discardableResult
    func open(factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        let id = try await createPalette(factory: factory)
        session.destination = .palette(id)
        return id
    }

    /// The live palette, saved in Your library as Open in Iterate saves it.
    func createPalette(factory: PaletteFactory) async throws -> UUID {
        let p = palette
        return try await factory.fromGenerated(palette: p, kind: .harmony(p.structure ?? structure))
    }

    /// The name the saved palette gets ("Triad").
    var paletteName: String { GeneratedKind.harmony(palette.structure ?? structure).name }

    /// The palette "Make a wallpaper" saved, per set of harmony settings.
    @ObservationIgnored let wallpaperMemo = ProposalPaletteMemo()

    /// "Make a wallpaper" (doc 10 2): the palette saved once for these settings, then a wallpaper from it; the door
    /// keeps its wheel and settings. Returns the palette's id.
    @discardableResult
    func makeWallpaper(factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        try await session.makeWallpaper(proposal: AnyHashable(settings), memo: wallpaperMemo) {
            try await createPalette(factory: factory)
        }
    }

    // MARK: What the screens show

    /// The segment labels (screen 12).
    static func label(_ s: HarmonyStructure) -> String {
        switch s {
        case .analogous: "Analogous"
        case .complementary: "Complementary"
        case .split: "Split"
        case .triad: "Triad"
        case .square: "Square"
        case .rectangle: "Rectangle"
        }
    }

    /// Complementary and square draw the stretch as "fixed" (screens 40 and 42).
    static func isFixed(_ s: HarmonyStructure) -> Bool { s == .complementary || s == .square }

    /// The angle a stretch of 1 shows, where the design writes the stretch in degrees: the analogous neighbours'
    /// offset (39), half the split partners' gap (41) and the rectangle's pair offset (43). Triad writes "1.00×".
    static func unitAngle(_ s: HarmonyStructure) -> Double? {
        switch s {
        case .analogous: 30
        case .split: 30
        case .rectangle: 60
        case .complementary, .triad, .square: nil
        }
    }

    var stretchFixed: Bool { Self.isFixed(structure) }

    /// "30°", "1.00×" or "fixed".
    var stretchText: String {
        if stretchFixed { return "fixed" }
        if let spec = stretchSpec { return spec.format.string(stretchValue) }
        return ""
    }

    /// The stretch ruler: degrees where the design writes degrees, else the H1b stretch dial. Nil when fixed.
    var stretchSpec: KDialSpec? {
        if stretchFixed { return nil }
        guard let unit = Self.unitAngle(structure) else { return .stretch }
        let r = HarmonySettings.stretchRange
        let range = unit * r.lowerBound...unit * r.upperBound
        return KDialSpec(name: "Stretch", range: range, zero: unit, step: KDialSpec.defaultStep(range),
                         format: KValueFormat(decimals: 0, suffix: "°"))
    }

    /// The stretch in the ruler's unit.
    var stretchValue: Double { (Self.unitAngle(structure) ?? 1) * stretch }

    func setStretchValue(_ v: Double) {
        if Self.unitAngle(structure) != nil { setStretchDegrees(v) } else { setStretch(v) }
    }

    static let baseChromaSpec = KDialSpec(name: "Base chroma", range: HarmonySettings.baseChromaRange,
                                          zero: HarmonySettings.baseChromaRange.lowerBound,
                                          step: KDialSpec.defaultStep(HarmonySettings.baseChromaRange),
                                          format: KValueFormat(decimals: 3))

    /// Audit 2, I36 (decided): each structure's sentence, one line for its segment's hover text and VoiceOver
    /// hint. The card draws none (screen 12b), so it keeps its height for every structure.
    static func description(_ structure: HarmonyStructure) -> String {
        switch structure {
        case .analogous: "Neighbouring hues. Calm and close, with one colour family leading."
        case .complementary: "Opposite hues. The strongest contrast; keep one side small."
        case .split: "The base and the two neighbours of its opposite. Contrast with less tension."
        case .triad: "Three hues evenly spaced. Lively, so let one lead."
        case .square: "Four hues evenly spaced. Rich, so let one lead and the rest support."
        case .rectangle: "Two opposite pairs. Stretch moves the pairs closer or further apart."
        }
    }

    var structureDescription: String { Self.description(structure) }

    /// "Result, 5 tones with light ground and dark anchor" (39 to 43, with the engine's count); the triad screen
    /// draws it without the count.
    var resultLabel: String {
        structure == .triad ? "Result, with light ground and dark anchor"
            : "Result, \(palette.tones.count) tones with light ground and dark anchor"
    }

    /// The result strip, lightest first.
    var strip: [OKLCH] { palette.tones.map(\.color).sorted { $0.L > $1.L } }

    /// The handle colours: each slot's hue at the handle lightness and the base chroma (screen 12 measures
    /// L 0.66 and C 0.11 on all three handles).
    var handleColours: [RGBA] {
        wheel.handleHues.map { h in
            let e = OKLCH(L: KMetrics.Harmony.handleLightness, C: baseChroma, h: h).mapped(to: .sRGB).encoded(in: .sRGB)
            return RGBA(r: UInt8((min(max(e.r.finiteOrZero, 0), 1) * 255).rounded()),
                        g: UInt8((min(max(e.g.finiteOrZero, 0), 1) * 255).rounded()),
                        b: UInt8((min(max(e.b.finiteOrZero, 0), 1) * 255).rounded()), a: 1)
        }
    }

    /// The base chroma bar: grey to the base hue at the bar chroma, both at the handle lightness (screen 12).
    var chromaBar: (from: OKLCH, to: OKLCH) {
        (OKLCH(L: KMetrics.Harmony.handleLightness, C: 0, h: baseHue),
         OKLCH(L: KMetrics.Harmony.handleLightness, C: KMetrics.Harmony.chromaBarEnd, h: baseHue))
    }
}

private extension Palette {
    var structure: HarmonyStructure? {
        if case .harmony(let s, _) = source { return HarmonyStructure(rawValue: s) }
        return nil
    }
}

import Foundation

/// What a description asks of a wallpaper (doc 10 5.6, doc 08 18). Both interpreters return one; neither returns
/// settings. Every field is optional: a missing field changes nothing. Numbers are 0...1 (angle 0...359).
public struct WallpaperIntent: Sendable, Hashable, Codable {
    /// A palette tone a description points at: the lightest, the darkest, or one tone by id.
    public enum ToneChoice: Sendable, Hashable, Codable {
        case lightest
        case darkest
        case tone(UUID)
    }

    /// Describe it: colour requests. A colour a description names ("purple", "warm orange"): the tone slots become
    /// custom tones of these hues, spread across the slots in the order named, each slot keeping its lightness.
    public struct NamedColour: Sendable, Hashable, Codable {
        /// As the line says it ("warm orange").
        public var name: String
        /// OKLCH hue in degrees.
        public var hue: Double
        /// The chroma asked for, before the slot's lightness fits it into Display P3.
        public var chroma: Double

        public init(name: String, hue: Double, chroma: Double) {
            self.name = name
            self.hue = hue
            self.chroma = chroma
        }
    }

    /// Describe it: colour requests. Relative changes to the tones, in steps (negative is the other way): a palette
    /// slot takes them as its hue, chroma and lightness shifts (it keeps following the palette), a custom slot in
    /// its own colour.
    public struct Adjust: Sendable, Hashable, Codable {
        /// Warmer (+) or cooler (-).
        public var warmth = 0.0
        /// More colourful (+) or muted (-).
        public var chroma = 0.0
        /// Lighter (+) or darker (-).
        public var lightness = 0.0
        /// More (+) or less (-) contrast: the tones' lightness spread.
        public var contrast = 0.0
        /// Softer: a narrower lightness spread and a little less chroma.
        public var soften = 0.0

        public init(warmth: Double = 0, chroma: Double = 0, lightness: Double = 0, contrast: Double = 0,
                    soften: Double = 0) {
            self.warmth = warmth
            self.chroma = chroma
            self.lightness = lightness
            self.contrast = contrast
            self.soften = soften
        }

        public var isZero: Bool { warmth == 0 && chroma == 0 && lightness == 0 && contrast == 0 && soften == 0 }

        public static func + (a: Adjust, b: Adjust) -> Adjust {
            Adjust(warmth: a.warmth + b.warmth, chroma: a.chroma + b.chroma, lightness: a.lightness + b.lightness,
                   contrast: a.contrast + b.contrast, soften: a.soften + b.soften)
        }

        /// Each step within -3...3, or 0 when not a finite number.
        func validated() -> Adjust {
            func c(_ v: Double) -> Double { v.isFinite ? min(max(v, -3), 3) : 0 }
            return Adjust(warmth: c(warmth), chroma: c(chroma), lightness: c(lightness), contrast: c(contrast),
                          soften: c(soften))
        }
    }

    public var form: WallpaperForm?
    public var softness: Double?
    public var contrast: Double?
    public var grain: Double?
    public var blur: Double?
    public var complexity: Double?
    public var scale: Double?
    public var grainSize: Finish.GrainSize?
    public var blend: Finish.Blend?
    /// Degrees, CSS convention (0 runs to the top, 90 to the right, 180 down).
    public var angle: Double?
    /// The tone that leads: it takes each form's leading place.
    public var leadTone: ToneChoice?
    /// The tone behind everything: Aurora's, Tiles' and Dots' ground, the outer ring.
    public var groundTone: ToneChoice?
    /// The words that mattered, in text order, each once.
    public var usedWords: [String]
    /// The colours named, in order (none: the tones keep their colours).
    public var colours: [NamedColour] = []
    /// Relative tone changes.
    public var adjust = Adjust()

    public init(form: WallpaperForm? = nil, softness: Double? = nil, contrast: Double? = nil, grain: Double? = nil,
                blur: Double? = nil, complexity: Double? = nil, scale: Double? = nil,
                grainSize: Finish.GrainSize? = nil, blend: Finish.Blend? = nil, angle: Double? = nil,
                leadTone: ToneChoice? = nil, groundTone: ToneChoice? = nil, usedWords: [String] = [],
                colours: [NamedColour] = [], adjust: Adjust = Adjust()) {
        self.form = form
        self.softness = softness
        self.contrast = contrast
        self.grain = grain
        self.blur = blur
        self.complexity = complexity
        self.scale = scale
        self.grainSize = grainSize
        self.blend = blend
        self.angle = angle
        self.leadTone = leadTone
        self.groundTone = groundTone
        self.usedWords = usedWords
        self.colours = colours
        self.adjust = adjust
    }

    /// No field set: applying it changes nothing.
    public var isEmpty: Bool {
        form == nil && softness == nil && contrast == nil && grain == nil && blur == nil && complexity == nil
            && scale == nil && grainSize == nil && blend == nil && angle == nil && leadTone == nil && groundTone == nil
            && colours.isEmpty && adjust.isZero
    }

    public static let unitRange = 0.0...1.0
    public static let angleRange = 0.0...359.0

    /// Every number in its range, or gone when it is not a finite number in range (a value is never guessed).
    public func validated() -> WallpaperIntent {
        func unit(_ v: Double?) -> Double? { v.flatMap { $0.isFinite && Self.unitRange.contains($0) ? $0 : nil } }
        var i = self
        i.softness = unit(softness)
        i.contrast = unit(contrast)
        i.grain = unit(grain)
        i.blur = unit(blur)
        i.complexity = unit(complexity)
        i.scale = unit(scale)
        i.angle = angle.flatMap { $0.isFinite && Self.angleRange.contains($0) ? $0 : nil }
        var seen = Set<String>()
        i.usedWords = usedWords.filter { !$0.isEmpty && seen.insert($0).inserted }
        i.colours = colours.filter { $0.hue.isFinite && $0.chroma.isFinite }.prefix(Self.maximumColours).map {
            NamedColour(name: $0.name, hue: WallpaperRange.angle($0.hue), chroma: min(max($0.chroma, 0), 0.3))
        }
        i.adjust = adjust.validated()
        return i
    }

    /// At most this many colours spread across the slots.
    public static let maximumColours = 6

    /// `other`'s fields where this intent has none (the keyword pass filling what the model left empty).
    public func filled(from other: WallpaperIntent) -> WallpaperIntent {
        var i = self
        i.form = form ?? other.form
        i.softness = softness ?? other.softness
        i.contrast = contrast ?? other.contrast
        i.grain = grain ?? other.grain
        i.blur = blur ?? other.blur
        i.complexity = complexity ?? other.complexity
        i.scale = scale ?? other.scale
        i.grainSize = grainSize ?? other.grainSize
        i.blend = blend ?? other.blend
        i.angle = angle ?? other.angle
        i.leadTone = leadTone ?? other.leadTone
        i.groundTone = groundTone ?? other.groundTone
        i.colours = colours.isEmpty ? other.colours : colours
        i.adjust = adjust.isZero ? other.adjust : adjust
        var seen = Set<String>()
        i.usedWords = (usedWords + other.usedWords).filter { seen.insert($0).inserted }
        return i
    }
}

/// A palette tone as an interpreter sees it: its id and the name the user knows it by.
public struct IntentTone: Sendable, Hashable {
    public let id: UUID
    public let name: String
    /// OKLab lightness, for the lightest and the darkest.
    public let lightness: Double

    public init(id: UUID, name: String, lightness: Double) {
        self.id = id
        self.name = name
        self.lightness = lightness
    }

    /// The usable tones of a table, named as the app names them ("Tone 3" when a tone has no name).
    public static func of(_ table: ToneTable) -> [IntentTone] {
        table.usable.enumerated().map { i, e in
            let name = (e.name ?? "").trimmingCharacters(in: .whitespaces)
            return IntentTone(id: e.id, name: name.isEmpty ? "Tone \(i + 1)" : name, lightness: e.lab.L)
        }
    }

    /// The tone a choice names among `tones`: the lightest or darkest (ties to the first), or the tone itself.
    public static func resolve(_ choice: WallpaperIntent.ToneChoice, in tones: [IntentTone]) -> IntentTone? {
        switch choice {
        case .lightest: tones.enumerated().max { a, b in a.element.lightness != b.element.lightness ? a.element.lightness < b.element.lightness : a.offset > b.offset }?.element
        case .darkest: tones.enumerated().min { a, b in a.element.lightness != b.element.lightness ? a.element.lightness < b.element.lightness : a.offset < b.offset }?.element
        case .tone(let id): tones.first { $0.id == id }
        }
    }
}

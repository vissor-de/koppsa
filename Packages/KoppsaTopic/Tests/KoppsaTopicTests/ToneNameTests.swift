import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaTopic

/// Tone names come from the colour: neutrals take neutral names, hues their own family's words, and no two tones
/// of one palette share a name.
@Suite struct ToneNameTests {
    static let naming = try! RepoFiles.topicData().naming

    /// Every word naming.json can give, with the family it belongs to.
    static let wordFamily: [String: ColourFamily] = {
        var map = [String: ColourFamily]()
        func put(_ f: ColourFamily, _ words: String...) { for w in words { map[w] = f } }
        put(.neutral, "charcoal", "stone", "fog", "paper")
        put(.red, "oxblood", "crimson", "rosewood", "blush")
        put(.orange, "rust", "vermilion", "terracotta", "peach")
        put(.yellow, "umber", "amber", "ochre", "sand", "lemon", "mustard", "cream")
        put(.olive, "olive")
        put(.green, "moss", "lime", "sage", "pistachio", "forest", "emerald", "eucalyptus", "mint")
        put(.teal, "petrol", "teal", "verdigris", "seafoam")
        put(.blue, "marine", "azure", "slate", "ice", "ink", "cobalt", "denim", "powder")
        put(.violet, "indigo", "violet", "heather", "lavender", "aubergine", "orchid", "mauve", "lilac")
        put(.pink, "plum", "fuchsia", "dusty rose", "petal")
        return map
    }()

    /// 25 reference colours and the family each must read as.
    static let references: [(hex: String, family: ColourFamily)] = [
        ("#77b4dc", .blue), ("#808080", .neutral), ("#808000", .olive), ("#6b6b3a", .olive), ("#556b2f", .green),
        ("#c85c2e", .orange), ("#87ceeb", .blue), ("#b0c4de", .blue), ("#708090", .neutral), ("#2f4f4f", .neutral),
        ("#0a0a0a", .neutral), ("#f8f8f4", .neutral), ("#1e3a5f", .blue), ("#4b0082", .violet), ("#ff69b4", .pink),
        ("#ffd700", .yellow), ("#8b4513", .orange), ("#228b22", .green), ("#008080", .teal), ("#dc143c", .red),
        ("#9370db", .violet), ("#f5deb3", .yellow), ("#3a5a40", .green), ("#ff8c00", .orange), ("#a9a9a9", .neutral),
    ]

    @Test func everyWordInNamingHasAFamily() {
        let words = Self.naming.hueSectors.flatMap { [$0.deep, $0.vivid, $0.muted, $0.pale] }
            + Self.naming.lightnessNames.map(\.name)
        for w in words { #expect(Self.wordFamily[w] != nil, "\(w)") }
    }

    @Test func referenceColoursGetTheirFamilysName() throws {
        for (hex, family) in Self.references {
            let c = try #require(OKLCH(hex: hex))
            let name = PaletteLabel.toneName(c, naming: Self.naming)
            #expect(PaletteLabel.family(c) == family, "\(hex): family \(PaletteLabel.family(c))")
            #expect(Self.wordFamily[name] == family, "\(hex) is \(family) but named \(name)")
        }
    }

    /// The three the brief reported: a light blue is not "slate", a grey is not "terracotta", an olive not "lemon".
    @Test func theReportedColoursAreNamedRight() throws {
        let blue = PaletteLabel.toneName(try #require(OKLCH(hex: "#77b4dc")), naming: Self.naming)
        #expect(blue != "slate" && Self.wordFamily[blue] == .blue)
        // A grey whose hue angle is noise (here a warm 40°) still takes a lightness name.
        let grey = PaletteLabel.toneName(OKLCH(L: 0.6, C: 0.01, h: 40), naming: Self.naming)
        #expect(Self.wordFamily[grey] == .neutral, "\(grey)")
        let olive = PaletteLabel.toneName(try #require(OKLCH(hex: "#808000")), naming: Self.naming)
        #expect(olive == "olive")
    }

    @Test func noTwoTonesOfAPaletteShareAName() throws {
        let palettes: [[String]] = [
            ["#77b4dc", "#6aa8d2", "#5e9cc6", "#82bee4", "#8fc8ea"],
            ["#808080", "#7a7a7a", "#858585", "#0a0a0a", "#f8f8f4"],
            ["#808000", "#7a7a10", "#6b6b3a", "#556b2f", "#3a5a40", "#ffd700", "#f5deb3"],
            Self.references.map(\.hex),
        ]
        for hexes in palettes {
            let colours = try hexes.map { try #require(OKLCH(hex: $0)) }
            let names = PaletteLabel.toneNames(colours, naming: Self.naming)
            #expect(Set(names).count == names.count, "\(names)")
            // The names keep the colour's own word: a qualifier or a number is all that is added.
            for (c, n) in zip(colours, names) {
                #expect(n.contains(PaletteLabel.toneName(c, naming: Self.naming)), "\(n)")
            }
        }
        // A name the user gave another tone is not given again.
        let c = try #require(OKLCH(hex: "#77b4dc"))
        let own = PaletteLabel.toneName(c, naming: Self.naming)
        let names = PaletteLabel.toneNames([c], naming: Self.naming, taken: [own])
        #expect(names[0] != own)
        // Lighter tones take "pale", darker ones "deep".
        let two = PaletteLabel.toneNames([OKLCH(L: 0.7, C: 0.12, h: 250), OKLCH(L: 0.5, C: 0.12, h: 250)],
                                         naming: Self.naming)
        #expect(two[0].hasPrefix("pale ") && two[1].hasPrefix("deep "), "\(two)")
    }
}

import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Doc 04, 6 and doc 08, 9: derived data, the library.bin codec and LibraryService.
@Suite struct LibraryBundleTests {
    static let data = ValidationTests.data

    static func fixtureFile() throws -> PaletteFile {
        try PaletteFile.migrate(ValidationTests.fixture("kp-0001"))
    }

    static func sampleBundle() throws -> LibraryBundle {
        var second = try fixtureFile()
        second.id = "kp-0002"
        second.name = "Ash field"
        second.tags.industry = ["coffee", "bakery"]
        second.lens = ["bakery": .standOut, "coffee": .fit]
        // A low-contrast palette whose default roles need synthesised tones, with an explicit accent: false.
        var third = try fixtureFile()
        third.id = "kp-0003"
        third.name = "Haze"
        third.tones = [FileTone(oklch: [0.70, 0.02, 80], weight: 0.4, accent: false),
                       FileTone(oklch: [0.62, 0.05, 60], weight: 0.3), FileTone(oklch: [0.55, 0.08, 40], weight: 0.3)]
        let entries = try [fixtureFile(), second, third].map { try LibraryEntry(file: $0, naming: data.naming) }
        let collection = KoppsaLibrary.Collection(id: "fields", title: "Fields", description: "Two fields.",
                                                  palettes: ["kp-0001", "kp-0002"], cover: "kp-0001")
        return LibraryBundle(version: "0.1", contentHash: String(repeating: "ab", count: 32), entries: entries,
                             collections: [collection])
    }

    // MARK: - a) Derived values

    @Test func derivedValuesForFixture() throws {
        let file = try Self.fixtureFile()
        let entry = try LibraryEntry(file: file, naming: Self.data.naming)
        let palette = try file.palette()
        let colors = file.tones.map { OKLCH(L: $0.oklch[0], C: $0.oklch[1], h: $0.oklch[2]) }

        #expect(entry.file == file)
        #expect(entry.oklab == colors.map { [$0.lab.L, $0.lab.a, $0.lab.b] })
        #expect(entry.srgbHex == colors.map { $0.mapped(to: .sRGB).encoded(in: .sRGB).hex })
        #expect(entry.p3Hex == colors.map { $0.mapped(to: .displayP3).encoded(in: .displayP3).hex })
        for hex in entry.srgbHex + entry.p3Hex {
            #expect(hex.range(of: "^#[0-9A-F]{6}$", options: .regularExpression) != nil, "\(hex)")
        }
        #expect(entry.signature == palette.signature)
        #expect(entry.neutralShare == 0.4)  // tones 1 (C 0.015) and 5 (C 0.03) of 5
        #expect(entry.roles == Roles.automatic(for: palette))
        #expect(entry.uiReady == (LibraryValidator.notUIReady(palette) == nil))
        #expect(entry.hueLabel == PaletteLabel.hueName(palette, naming: Self.data.naming))

        #expect(entry.flags.toneCount == 5)
        #expect(entry.flags.base == .light)            // background L 0.96
        #expect(entry.flags.intensity == .balanced)    // Cmean 0.0625
        #expect(entry.flags.temperature == .warm)
        #expect(entry.flags.contrast == .high)         // 0.96 - 0.24 = 0.72
        #expect(entry.flags.uiReady == entry.uiReady)
        print("kp-0001 derived: sRGB \(entry.srgbHex), P3 \(entry.p3Hex), hueLabel \(entry.hueLabel), uiReady \(entry.uiReady), "
              + "neutralShare \(entry.neutralShare), temperature \(entry.signature.temperature)")
    }

    /// uiReady is the w3 verdict, on a palette that is UI ready and one that is not.
    @Test func uiReadyMatchesW3() throws {
        var low = try Self.fixtureFile()
        low.id = "kp-0003"
        low.tones = [FileTone(oklch: [0.70, 0.02, 80], weight: 0.4), FileTone(oklch: [0.62, 0.05, 60], weight: 0.3),
                     FileTone(oklch: [0.55, 0.08, 40], weight: 0.3)]
        for file in [try Self.fixtureFile(), low] {
            let entry = try LibraryEntry(file: file, naming: Self.data.naming)
            let w3 = LibraryValidator.validate(file: file, fileName: file.id + ".json", data: Self.data)
                .contains { $0.rule == .w3NotUIReady }
            #expect(entry.uiReady == !w3, "\(file.id)")
        }
        #expect(try LibraryEntry(file: low, naming: Self.data.naming).uiReady == false)
    }

    /// One boundary per filter: the middle band includes both bounds, the outer bands are strict.
    @Test func filterBoundaries() {
        #expect(FilterFlags.base(backgroundL: 0.85) == .light)
        #expect(FilterFlags.base(backgroundL: 0.8499) == .mid)
        #expect(FilterFlags.base(backgroundL: 0.25) == .dark)
        #expect(FilterFlags.base(backgroundL: 0.2501) == .mid)

        #expect(FilterFlags.intensity(Cmean: 0.0599) == .muted)
        #expect(FilterFlags.intensity(Cmean: 0.06) == .balanced)
        #expect(FilterFlags.intensity(Cmean: 0.12) == .balanced)
        #expect(FilterFlags.intensity(Cmean: 0.1201) == .vivid)

        #expect(FilterFlags.temperature(-0.2501) == .cool)
        #expect(FilterFlags.temperature(-0.25) == .neutral)
        #expect(FilterFlags.temperature(0.25) == .neutral)
        #expect(FilterFlags.temperature(0.2501) == .warm)

        #expect(FilterFlags.contrast(0.3999) == .low)
        #expect(FilterFlags.contrast(0.40) == .medium)
        #expect(FilterFlags.contrast(0.65) == .medium)
        #expect(FilterFlags.contrast(0.6501) == .high)
    }

    // MARK: - b) Codec

    @Test func codecRoundTrip() throws {
        let bundle = try Self.sampleBundle()
        let data = try LibraryBundleCodec.encode(bundle)
        #expect(data.prefix(4) == Data("KPLB".utf8))
        #expect([UInt8](data[4..<6]) == [0, 1])
        let decoded = try LibraryBundleCodec.decode(data)
        #expect(decoded == bundle)
        #expect(decoded.entries[1].file.orderedLens.map(\.industry) == ["coffee", "bakery"])
        #expect(decoded.entries[2].file.tones[0].accent == false && decoded.entries[2].file.tones[1].accent == nil)
        let roles = decoded.entries[2].roles
        #expect([roles.background, roles.surface, roles.text, roles.accent, roles.highlight].contains {
            if case .synthesised = $0 { true } else { false }
        })
    }

    @Test func codecDeterministicBytes() throws {
        let a = try LibraryBundleCodec.encode(Self.sampleBundle())
        let b = try LibraryBundleCodec.encode(Self.sampleBundle())
        #expect(a == b)
    }

    @Test func codecErrors() throws {
        let good = try LibraryBundleCodec.encode(Self.sampleBundle())

        var wrongMagic = good
        wrongMagic.replaceSubrange(0..<4, with: Data("KPLX".utf8))
        #expect(throws: LibraryBundleError.wrongMagic) { try LibraryBundleCodec.decode(wrongMagic) }
        #expect(throws: LibraryBundleError.wrongMagic) { try LibraryBundleCodec.decode(Data("{\"schema\": 1}".utf8)) }

        let version2 = try LibraryBundleCodec.encode(Self.sampleBundle(), formatVersion: 2)
        #expect(throws: LibraryBundleError.unknownFormatVersion(2)) { try LibraryBundleCodec.decode(version2) }

        #expect(throws: LibraryBundleError.truncated) { try LibraryBundleCodec.decode(good.prefix(3)) }
        #expect(throws: LibraryBundleError.truncated) { try LibraryBundleCodec.decode(good.prefix(5)) }

        let cut = good.prefix(6 + (good.count - 6) / 2)
        let error = #expect(throws: LibraryBundleError.self) { try LibraryBundleCodec.decode(cut) }
        print("half payload: \(error.map { "\($0)" } ?? "no error")")
        #expect(throws: LibraryBundleError.decompressionFailed) { try LibraryBundleCodec.decode(good.prefix(6)) }
    }

    // MARK: - e) LibraryService

    @Test func serviceLoadsBundle() async throws {
        let bundle = try Self.sampleBundle()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-service-\(UUID().uuidString).bin")
        try LibraryBundleCodec.encode(bundle).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let service = LibraryService(url: url)
        #expect(try await service.bundle() == bundle)
        #expect(try await service.version == "0.1")
        #expect(try await service.contentHash == bundle.contentHash)

        // Cached: removing the file does not matter once loaded.
        try FileManager.default.removeItem(at: url)
        #expect(try await service.bundle() == bundle)
    }

    @Test func serviceMissingAndCorrupt() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-missing-\(UUID().uuidString).bin")
        await #expect(throws: LibraryService.LoadError.missing(missing.path)) { try await LibraryService(url: missing).bundle() }

        let corrupt = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-corrupt-\(UUID().uuidString).bin")
        try Data("not a library".utf8).write(to: corrupt)
        defer { try? FileManager.default.removeItem(at: corrupt) }
        await #expect(throws: LibraryService.LoadError.corrupt(path: corrupt.path, .wrongMagic)) {
            try await LibraryService(url: corrupt).version
        }
        print("missing: \(LibraryService.LoadError.missing(missing.path))")
    }
}

/// Seeded synthetic palette files that pass every hard rule, named "Test 0001" onward, with seeded valid tags in
/// every facet (in random order, so facet order is exercised) and one of five `added` dates.
enum SyntheticLibrary {
    static let groups: [VocabularyGroup: [String]] = Dictionary(grouping: ValidationTests.data.vocabulary, by: \.group)
        .mapValues { $0.map(\.id) }
    static let industries = ValidationTests.data.industries.map(\.id)
    static let dates = ["2026-10-01", "2026-10-15", "2026-11-01", "2026-11-20", "2026-12-07"]

    static func files(count: Int, seed: UInt64) -> [PaletteFile] {
        var rng = SplitMix64(seed: seed)
        func unit() -> Double { Double(rng.next() >> 11) / Double(1 << 53) }
        func round(_ x: Double, _ places: Double) -> Double { (x * places).rounded() / places }
        func pick(_ list: [String]) -> String { list[Int(rng.next() % UInt64(list.count))] }
        /// k distinct values from a list, in seeded order.
        func distinct(_ list: [String], _ k: Int) -> [String] {
            var out = [String]()
            while out.count < k { let v = pick(list); if !out.contains(v) { out.append(v) } }
            return out
        }
        return (1...count).map { n in
            let tones = 3 + Int(rng.next() % 6)
            let hue = unit() * 360
            // L spread evenly over a seeded range at least 0.08 per step wide, so tones are always distinct and
            // light, dark and mid bases, every contrast band and every intensity occur; chroma up to 90 % of the
            // P3 limit, with a seeded overall intensity.
            let span = min(0.89, 0.08 * Double(tones - 1) + unit() * 0.5)
            let low = 0.08 + unit() * (0.89 - span)
            let intensity = 0.15 + unit() * 0.75
            let colours = (0..<tones).map { i -> [Double] in
                let L = round(low + span * Double(i) / Double(tones - 1), 10_000)
                let h = round((hue + (unit() - 0.5) * 60 + 360).truncatingRemainder(dividingBy: 360), 100).truncatingRemainder(dividingBy: 360)
                let C = round(unit() * intensity * MaxChroma.exact(L: L, h: h, gamut: .displayP3), 10_000)
                return [L, C, h]
            }
            // Weights in hundredths summing to exactly 100.
            var hundredths = Array(repeating: 100 / tones, count: tones)
            hundredths[0] += 100 - hundredths.reduce(0, +)

            var tags = FileTags(mood: distinct(groups[.mood]!, 2 + Int(rng.next() % 2)))
            tags.season = distinct(groups[.season]!, Int(rng.next() % 3))
            tags.material = distinct(groups[.material]!, 1 + Int(rng.next() % 2))   // always one tag outside mood
            tags.place = distinct(groups[.place]!, Int(rng.next() % 2))
            tags.era = distinct(groups[.era]!, Int(rng.next() % 2))
            tags.light = distinct(groups[.light]!, Int(rng.next() % 2))
            tags.audience = distinct(groups[.audience]!, Int(rng.next() % 2))
            tags.industry = distinct(industries, Int(rng.next() % 3) == 0 ? 1 : 0)
            let lens = Dictionary(uniqueKeysWithValues: tags.industry.map { ($0, rng.next() % 2 == 0 ? LensValue.fit : .standOut) })

            let id = "kp-" + String(repeating: "0", count: 4 - String(n).count) + String(n)
            return PaletteFile(
                id: id, name: "Test " + id.dropFirst(3),
                tones: zip(colours, hundredths).enumerated().map { i, pair in
                    FileTone(oklch: pair.0, weight: Double(pair.1) / 100, accent: i == tones - 2 ? true : nil)
                },
                tags: tags, lens: lens, source: FileSource(kind: .original, note: ""), curator: "test",
                added: dates[Int(rng.next() % UInt64(dates.count))], revision: 1
            )
        }
    }

    /// A temporary repository library folder with the files written in the fixed layout.
    static func folder(count: Int, seed: UInt64) throws -> TempLibrary {
        let palettes = Dictionary(uniqueKeysWithValues: files(count: count, seed: seed).map {
            ($0.id + ".json", PaletteFileWriter.encode($0))
        })
        return try TempLibrary(palettes: palettes)
    }

    /// The bundle of the synthetic library, built without the file round trip.
    static func bundle(count: Int, seed: UInt64) throws -> LibraryBundle {
        let entries = try files(count: count, seed: seed).map { try LibraryEntry(file: $0, naming: ValidationTests.data.naming) }
        return LibraryBundle(version: "0.1", contentHash: "synthetic", entries: entries, collections: [])
    }
}

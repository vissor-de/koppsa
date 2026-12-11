import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct CodableTests {
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: encoder().encode(value))
    }

    @Test func fujiDawnRoundTrips() throws {
        let original = Fixtures.fujiDawn
        let json1 = try Self.encoder().encode(original)
        let decoded = try JSONDecoder().decode(Palette.self, from: json1)
        #expect(decoded == original)
        let json2 = try Self.encoder().encode(decoded)
        #expect(json1 == json2)
    }

    @Test(arguments: [0, 13])
    func decodingWrongToneCountThrows(_ n: Int) throws {
        // Build valid JSON for one tone, then repeat the tone n times.
        let json = try #require(String(data: Self.encoder().encode(Fixtures.fujiDawn), encoding: .utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let tones = try #require(object["tones"] as? [Any])
        var changed = object
        changed["tones"] = Array(repeating: tones[0], count: n)
        let data = try JSONSerialization.data(withJSONObject: changed, options: [.sortedKeys])
        #expect(throws: Palette.ModelError.toneCount(n)) {
            try JSONDecoder().decode(Palette.self, from: data)
        }
    }

    @Test func jsonHasNoSignature() throws {
        let json = try #require(String(data: Self.encoder().encode(Fixtures.fujiDawn), encoding: .utf8))
        #expect(!json.contains("signature"))
    }

    static let origins: [Origin] = [
        .image(imageID: Fixtures.fujiDawnImageID), .topic, .library(paletteID: "kp-0117"), .seed, .harmony, .manual,
    ]

    @Test(arguments: origins)
    func originRoundTrips(_ origin: Origin) throws {
        #expect(try Self.roundTrip(origin) == origin)
    }

    static let sources: [Source] = [
        .topic(text: "mount fuji at dawn"),
        .image(imageID: Fixtures.fujiDawnImageID, fileName: "fuji.jpg"),
        .library(paletteID: "kp-0117"),
        .seed(OKLCH(L: 0.45, C: 0.2, h: 264)),
        .harmony(structure: "triad", baseHue: 30),
        .manual,
    ]

    @Test(arguments: sources)
    func sourceRoundTrips(_ source: Source) throws {
        #expect(try Self.roundTrip(source) == source)
    }

    @Test(arguments: Role.allCases)
    func roleRoundTrips(_ role: Role) throws {
        #expect(try Self.roundTrip(role) == role)
    }
}

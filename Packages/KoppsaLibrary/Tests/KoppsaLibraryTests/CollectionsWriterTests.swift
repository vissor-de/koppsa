import Foundation
import Testing
@testable import KoppsaLibrary

/// H11b-2: collections.json written in a stable format (2-space indent, keys in doc 04 5.2 order, LF, trailing
/// newline), byte for byte the file the repo holds.
@Suite struct CollectionsWriterTests {
    static let repoFile = ValidationTests.repo.appendingPathComponent("library/collections.json")

    @Test func theRepoFileRoundTripsByteForByte() throws {
        let bytes = try Data(contentsOf: Self.repoFile)
        let decoded = try JSONDecoder().decode([KoppsaLibrary.Collection].self, from: bytes)
        #expect(CollectionsWriter.encode(decoded) == bytes)
    }

    @Test func formatIsStable() throws {
        let c = [
            KoppsaLibrary.Collection(id: "lake-hours", title: "Lake \"hours\"", description: "Quiet water.",
                                     palettes: ["kp-0002", "kp-0001"], cover: "kp-0001"),
            KoppsaLibrary.Collection(id: "empty", title: "Empty", description: "", palettes: [], cover: ""),
        ]
        let text = String(decoding: CollectionsWriter.encode(c), as: UTF8.self)
        #expect(text == """
        [
          {
            "id": "lake-hours",
            "title": "Lake \\"hours\\"",
            "description": "Quiet water.",
            "palettes": ["kp-0002", "kp-0001"],
            "cover": "kp-0001"
          },
          {
            "id": "empty",
            "title": "Empty",
            "description": "",
            "palettes": [],
            "cover": ""
          }
        ]

        """)
        #expect(try JSONDecoder().decode([KoppsaLibrary.Collection].self, from: CollectionsWriter.encode(c)) == c)
        #expect(String(decoding: CollectionsWriter.encode([]), as: UTF8.self) == "[]\n")
    }
}

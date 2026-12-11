import Foundation
import Testing
import KoppsaLibrary
@testable import LibraryBuildCore
@testable import LibraryValidateCore

/// The starting-points palettes in the repository (doc 04, 5.2).
@Suite struct StartingPointsTests {
    static let repo = LibraryValidateTests.repo
    static let ids = (1...11).map { String(format: "kp-%04d", $0) }
    static let names = ["Nordic morning", "Sage studio", "Coastal noon", "Velvet night", "Terracotta sun", "Glacier",
                        "Midnight teal", "Desert dusk", "Harbour fog", "Blush clay", "Olive grove"]

    /// b) library-validate: 0 errors; every file decodes and round-trips byte-identically; collections.json in order.
    @Test func filesAndCollection() throws {
        let result = ValidateCommand.run(root: Self.repo)
        print("library-validate, repository:\n" + result.lines.joined(separator: "\n"))
        #expect(result.exitCode == 0)
        #expect(result.lines.last?.hasPrefix("11 palettes, 0 errors") == true)

        let folder = Self.repo.appendingPathComponent("library/palettes")
        for (id, name) in zip(Self.ids, Self.names) {
            let data = try Data(contentsOf: folder.appendingPathComponent("\(id).json"))
            let file = try PaletteFile.migrate(data)
            #expect(file.id == id && file.name == name)
            #expect(PaletteFileWriter.encode(file) == data, "\(id) does not round-trip")
        }
        let collections = try JSONDecoder().decode([KoppsaLibrary.Collection].self,
                                                   from: Data(contentsOf: Self.repo.appendingPathComponent("library/collections.json")))
        #expect(collections.count == 1)
        #expect(collections.first?.id == "starting-points" && collections.first?.title == "Starting points")
        #expect(collections.first?.description == "Eleven palettes that show the range of the library.")
        #expect(collections.first?.palettes == Self.ids && collections.first?.cover == "kp-0001")
    }

    /// c) library-build: 11 entries and the starting-points collection; the catalog lists them in display order.
    @Test func bundle() throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-start-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: output) }
        let result = BuildCommand.run(root: Self.repo, output: output)
        print("library-build, repository: \(result.lines.last ?? "")")
        #expect(result.exitCode == 0)
        let bundle = try LibraryBundleCodec.decode(Data(contentsOf: output))
        #expect(bundle.entries.count == 11)
        #expect(bundle.collections.map(\.id) == ["starting-points"])
        let data = try LibraryFolder.load(root: Self.repo).data
        let catalog = try LibraryCatalog(bundle: bundle, data: data)
        #expect(catalog.ids(in: .editorial(id: "starting-points")) == Self.ids)
        #expect(catalog.editorialCollections().first?.palettes == Self.ids)
    }
}

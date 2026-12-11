import Foundation
import Testing
@testable import LibraryValidateCore

/// The library-validate tool (doc 04, 8; doc 08, 9).
@Suite struct LibraryValidateTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let validFixture = repo.appendingPathComponent("Packages/KoppsaLibrary/Tests/KoppsaLibraryTests/Fixtures/kp-0001.json")

    /// A temporary repository with the real topic data and the given palette files.
    static func temporaryRepo(_ palettes: [String: Data]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-validate-\(UUID().uuidString)")
        let lib = root.appendingPathComponent("library")
        try FileManager.default.createDirectory(at: lib.appendingPathComponent("palettes"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: lib.appendingPathComponent("retired"), withIntermediateDirectories: true)
        for name in ["vocabulary.json", "industries.json", "naming.json"] {
            try FileManager.default.copyItem(at: repo.appendingPathComponent("library/\(name)"), to: lib.appendingPathComponent(name))
        }
        for (name, data) in palettes { try data.write(to: lib.appendingPathComponent("palettes/\(name)")) }
        return root
    }

    /// The invalid file: kp-0002 with a misspelt material tag and weights summing to 0.98.
    static func invalidFile() throws -> Data {
        let text = try String(contentsOf: validFixture, encoding: .utf8)
            .replacingOccurrences(of: "\"kp-0001\"", with: "\"kp-0002\"")
            .replacingOccurrences(of: "Ember field", with: "Ash field")
            .replacingOccurrences(of: "[\"wood\"]", with: "[\"velvett\"]")
            .replacingOccurrences(of: "[0.2400, 0.0300, 55.00], \"weight\": 0.10", with: "[0.2400, 0.0300, 55.00], \"weight\": 0.08")
        return Data(text.utf8)
    }

    /// Runs the built executable, next to this test bundle.
    static func runBinary(_ root: URL) throws -> (output: String, status: Int32) {
        // swift test builds the executable into this package's build folder (debug or release).
        let build = repo.appendingPathComponent("Tools/.build")
        #if DEBUG
        let tool = build.appendingPathComponent("debug/library-validate")
        #else
        let tool = build.appendingPathComponent("release/library-validate")
        #endif
        try #require(FileManager.default.isExecutableFile(atPath: tool.path), "missing \(tool.path)")
        let process = Process()
        process.executableURL = tool
        process.arguments = [root.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(decoding: data, as: UTF8.self), process.terminationStatus)
    }

    /// j) One valid and one invalid file: exit 1 and one line per issue; only the valid file: exit 0.
    @Test func validAndInvalid() throws {
        let valid = try Data(contentsOf: Self.validFixture)
        let both = try Self.temporaryRepo(["kp-0001.json": valid, "kp-0002.json": try Self.invalidFile()])
        let result = ValidateCommand.run(root: both)
        print("library-validate, valid and invalid:\n" + result.lines.joined(separator: "\n") + "\nexit \(result.exitCode)")
        #expect(result.exitCode == 1)
        #expect(result.lines.contains("kp-0002.json: h2Tones: weights sum to 0.980, expected 1.00 ± 0.005"))
        #expect(result.lines.contains("kp-0002.json: h5Tags: tag 'velvett' not in vocabulary group material"))
        #expect(result.lines.last == "2 palettes, 2 errors, 1 warning")
        #expect(result.lines.dropLast().allSatisfy { $0.hasPrefix("kp-0002.json: ") || $0.hasPrefix("warning: kp-0002.json: ") })

        let binary = try Self.runBinary(both)
        #expect(binary.status == 1)
        #expect(binary.output == result.lines.joined(separator: "\n") + "\n")

        let one = try Self.temporaryRepo(["kp-0001.json": valid])
        let ok = ValidateCommand.run(root: one)
        print("library-validate, valid only:\n" + ok.lines.joined(separator: "\n") + "\nexit \(ok.exitCode)")
        #expect(ok.exitCode == 0)
        #expect(ok.lines == ["1 palette, 0 errors, 0 warnings"])
        #expect(try Self.runBinary(one).status == 0)
    }

    /// The number of palette files in the real repository.
    static func repoPaletteCount() throws -> Int {
        try FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent("library/palettes").path)
            .filter { $0.hasSuffix(".json") }.count
    }

    /// k) The real repository, in any curated state: exit 0, 0 errors, every palette file counted.
    @Test func realRepository() throws {
        let n = try Self.repoPaletteCount()
        let prefix = ValidateCommand.summary(palettes: n, errors: 0, warnings: 0).components(separatedBy: ", ")[0...1]
            .joined(separator: ", ")
        let result = ValidateCommand.run(root: Self.repo)
        #expect(result.exitCode == 0)
        #expect(result.lines.last?.hasPrefix(prefix + ", ") == true, "\(result.lines.last ?? "")")
        let binary = try Self.runBinary(Self.repo)
        #expect(binary.status == 0)
        #expect(binary.output.split(separator: "\n").last.map { $0.hasPrefix(prefix + ", ") } == true, "\(binary.output)")
    }
}

import Foundation
import Testing
import KoppsaLibrary
@testable import LibraryBuildCore

/// The library-build tool (doc 08, 9).
@Suite struct LibraryBuildTests {
    static let repo = LibraryValidateTests.repo

    /// A temporary repository with VERSION and the given palette files.
    static func temporaryRepo(_ palettes: [String: Data]) throws -> URL {
        let root = try LibraryValidateTests.temporaryRepo(palettes)
        try Data("0.1\n".utf8).write(to: root.appendingPathComponent("library/VERSION"))
        return root
    }

    static func runBinary(_ arguments: [String]) throws -> (output: String, status: Int32) {
        let build = repo.appendingPathComponent("Tools/.build")
        #if DEBUG
        let tool = build.appendingPathComponent("debug/library-build")
        #else
        let tool = build.appendingPathComponent("release/library-build")
        #endif
        try #require(FileManager.default.isExecutableFile(atPath: tool.path), "missing \(tool.path)")
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(decoding: data, as: UTF8.self), process.terminationStatus)
    }

    static func modified(_ url: URL) throws -> Date {
        try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date)
    }

    /// c) Writes and exits 0; a second run leaves the file untouched; a palette change rewrites it; a hard failure
    /// exits 1 and writes nothing. Two separate processes write identical bytes.
    @Test func buildInTemporaryFolder() throws {
        let valid = try Data(contentsOf: LibraryValidateTests.validFixture)
        let root = try Self.temporaryRepo(["kp-0001.json": valid])
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("out/library.bin")

        let first = BuildCommand.run(root: root, output: output)
        print("library-build, temporary folder:\n" + first.lines.joined(separator: "\n") + "\nexit \(first.exitCode)")
        #expect(first.exitCode == 0 && first.outcome == .written)
        let hash = try LibraryBuilder.contentHash(root: root)
        #expect(first.lines.last == "library 0.1: 1 palette, \(hash.prefix(12))")
        let bundle = try LibraryBundleCodec.decode(Data(contentsOf: output))
        #expect(bundle.entries.map(\.file.id) == ["kp-0001"] && bundle.contentHash == hash)

        // Second run: same content hash, file untouched.
        let before = try Self.modified(output)
        let bytes = try Data(contentsOf: output)
        Thread.sleep(forTimeInterval: 1.1)
        let second = BuildCommand.run(root: root, output: output)
        #expect(second.exitCode == 0 && second.outcome == .unchanged)
        #expect(try Self.modified(output) == before)
        #expect(try Data(contentsOf: output) == bytes)

        // A changed palette: new hash, file rewritten.
        let changed = try String(contentsOf: LibraryValidateTests.validFixture, encoding: .utf8)
            .replacingOccurrences(of: "\"revision\": 1", with: "\"revision\": 2")
        try Data(changed.utf8).write(to: root.appendingPathComponent("library/palettes/kp-0001.json"))
        let third = BuildCommand.run(root: root, output: output)
        #expect(third.exitCode == 0 && third.outcome == .written)
        #expect(try Self.modified(output) > before)
        let rebuilt = try LibraryBundleCodec.decode(Data(contentsOf: output))
        #expect(rebuilt.contentHash != hash && rebuilt.entries[0].file.revision == 2)

        // Hard failure: exit 1, nothing written.
        try LibraryValidateTests.invalidFile().write(to: root.appendingPathComponent("library/palettes/kp-0002.json"))
        let failedOutput = root.appendingPathComponent("out/failed.bin")
        let failed = BuildCommand.run(root: root, output: failedOutput)
        print("library-build, hard failure:\n" + failed.lines.joined(separator: "\n") + "\nexit \(failed.exitCode)")
        #expect(failed.exitCode == 1 && failed.outcome == .failed)
        #expect(failed.lines.last == "2 palettes, 2 errors, 1 warning")
        #expect(!FileManager.default.fileExists(atPath: failedOutput.path))

        // The executable: same result, and two processes give identical bytes.
        try FileManager.default.removeItem(at: root.appendingPathComponent("library/palettes/kp-0002.json"))
        let a = root.appendingPathComponent("out/a.bin"), b = root.appendingPathComponent("out/b.bin")
        let runA = try Self.runBinary([root.path, a.path]), runB = try Self.runBinary([root.path, b.path])
        #expect(runA.status == 0 && runB.status == 0)
        #expect(try Data(contentsOf: a) == Data(contentsOf: b))
        #expect(try Data(contentsOf: a) == Data(contentsOf: output))
        let failing = try Self.runBinary([root.path])
        #expect(failing.status == 2)
    }

    /// d) The real repository, in any curated state: exit 0, no errors, every palette file built.
    @Test func realRepository() throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-real-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: output) }
        let result = try Self.runBinary([Self.repo.path, output.path])
        print("library-build, real repository:\n" + result.output + "exit \(result.status)")
        #expect(result.status == 0)
        let hash = try LibraryBuilder.contentHash(root: Self.repo)
        let n = try LibraryValidateTests.repoPaletteCount()
        let version = try LibraryBuilder.version(root: Self.repo)
        #expect(result.output.split(separator: "\n").last == "library \(version): \(n) palette\(n == 1 ? "" : "s"), \(hash.prefix(12))")
        #expect(!result.output.contains(": h"))   // no hard-rule lines (0 errors)
        #expect(try LibraryBundleCodec.decode(Data(contentsOf: output)).entries.count == n)
    }
}

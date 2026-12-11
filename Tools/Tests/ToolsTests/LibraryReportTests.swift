import Foundation
import Testing
import KoppsaLibrary
@testable import LibraryReportCore

/// The library-report tool (doc 04, 9).
@Suite struct LibraryReportTests {
    static func runBinary(_ arguments: [String]) throws -> (output: String, status: Int32) {
        let build = LibraryValidateTests.repo.appendingPathComponent("Tools/.build")
        #if DEBUG
        let tool = build.appendingPathComponent("debug/library-report")
        #else
        let tool = build.appendingPathComponent("release/library-report")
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

    /// f) The real repository: plain words and --json, exit 0; the JSON decodes.
    @Test func realRepository() throws {
        let repo = LibraryValidateTests.repo.path
        let text = try Self.runBinary([repo])
        print("library-report, real repository:\n" + text.output + "exit \(text.status)")
        #expect(text.status == 0)
        #expect(text.output.hasPrefix("library report: "))
        let json = try Self.runBinary([repo, "--json"])
        #expect(json.status == 0)
        let report = try JSONDecoder().decode(LibraryReport.self, from: Data(json.output.utf8))
        #expect(report.lines == text.output.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init))
        #expect(ReportCommand.run(root: LibraryValidateTests.repo, json: false).lines == report.lines)

        // A folder that is not a library still exits 0.
        let missing = try Self.runBinary([FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-none").path])
        #expect(missing.status == 0)
    }
}

import Foundation
import Testing

/// scripts/audit-open-rows.py (Group 15): the interaction audit's open-row counter.
@Suite struct AuditCounterTests {
    static let repo = LibraryValidateTests.repo

    static func run(_ arguments: [String]) throws -> (status: Int32, out: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [repo.appendingPathComponent("scripts/audit-open-rows.py").path] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// A row whose text only mentions "works" stays open; its status cell or a closing note closes it.
    @Test func theCounterReadsTheStatusNotTheWord() throws {
        let rows = """
        | A1 | Open, text says ⌘D works | 59 | ⌘D works from the grid; ⇧⌘E does not | partial | minor |
        | A2 | Done | 59 | Fine | works | - |
        | A3 | Fixed later | 59 | Was broken **Fixed in commit "x": cause: a. Fix: b.** | partial | minor |
        | A4 | A pipe `a | b` inside | 59 | Still open | unverified | minor |
        | A5 | Verified | 59 | Checked **Works (verified in commit "x"): measured.** | unverified | minor |
        | A6 | Waiting | 59 | No value yet | waiting for design values | minor |
        | A7 | Not a row of the table |
        """
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("audit-\(UUID().uuidString).md")
        defer { try? FileManager.default.removeItem(at: file) }
        try rows.write(to: file, atomically: true, encoding: .utf8)
        let r = try Self.run([file.path, "--list"])
        #expect(r.status == 0)
        #expect(r.out.hasPrefix("open 3\n"), "\(r.out)")
        #expect(r.out.contains("\nA1 A4 A6\n"), "\(r.out)")
    }

    /// The audit itself: the rows the old word match skipped (A16, A85) are counted while open.
    @Test func theAuditCountsEveryOpenRow() throws {
        let r = try Self.run(["--list"])
        #expect(r.status == 0 && r.out.hasPrefix("open "))
        let audit = try String(contentsOf: Self.repo.appendingPathComponent("docs/notes/interaction-audit.md"), encoding: .utf8)
        for id in ["A16", "A85"] {
            let line = try #require(audit.split(separator: "\n").first { $0.hasPrefix("| \(id) |") })
            let closed = line.contains("**Fixed in commit") || line.contains("**Works (verified")
            #expect(r.out.split(separator: "\n").last?.split(separator: " ").contains(Substring(id)) == !closed)
        }
    }
}

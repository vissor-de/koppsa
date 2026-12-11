import Foundation
import KoppsaLibrary

/// The library-report tool (doc 04, 9): coverage and calibration over the library folder. Never blocks: exit 0.
public enum ReportCommand {
    /// Output lines for the repository at `root`, plain words or one JSON object.
    public static func run(root: URL, json: Bool) -> (lines: [String], exitCode: Int32) {
        do {
            let l = try LibraryFolder.load(root: root)
            let entries = l.palettes.values.compactMap { try? LibraryEntry(file: $0, naming: l.data.naming) }
            let report = try LibraryReport.make(entries: entries, data: l.data)
            if json { return ([String(decoding: try report.json(), as: UTF8.self)], 0) }
            return (report.lines, 0)
        } catch {
            return (["library-report: cannot read the library at \(root.path): \(error)"], 0)
        }
    }
}

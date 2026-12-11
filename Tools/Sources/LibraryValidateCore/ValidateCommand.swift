import Foundation
import KoppsaLibrary

/// The library-validate tool (doc 04, 8; doc 08, 9): every rule over the library folder of a repository.
public enum ValidateCommand {
    /// Output lines and exit code for the repository at `root`: 1 when any hard rule fails, otherwise 0.
    public static func run(root: URL) -> (lines: [String], exitCode: Int32) {
        let loaded = Result { try LibraryFolder.load(root: root) }
        guard case let .success(l) = loaded else {
            if case let .failure(error) = loaded { return (["error: cannot read the library at \(root.path): \(error)"], 1) }
            return ([], 1)
        }
        let unreadable = l.decodeErrors.filter { $0.file != "collections.json" }.count
        let issues = LibraryValidator.sorted(
            l.decodeErrors + LibraryValidator.validate(library: l.palettes, retiredIDs: l.retiredIDs,
                                                       collections: l.collections, data: l.data)
        )
        var lines = issues.map(line)
        let errors = issues.filter { !$0.isWarning }.count, warnings = issues.count - errors
        lines.append(summary(palettes: l.palettes.count + unreadable, errors: errors, warnings: warnings))
        return (lines, errors > 0 ? 1 : 0)
    }

    /// "N palettes, E errors, W warnings", singular for a count of 1.
    public static func summary(palettes: Int, errors: Int, warnings: Int) -> String {
        func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        return "\(count(palettes, "palette")), \(count(errors, "error")), \(count(warnings, "warning"))"
    }

    /// One line per issue, warnings prefixed.
    public static func line(_ issue: LibraryIssue) -> String {
        (issue.isWarning ? "warning: " : "") + "\(issue.file): \(issue.rule.rawValue): \(issue.message)"
    }
}

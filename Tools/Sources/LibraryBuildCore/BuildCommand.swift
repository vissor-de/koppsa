import Foundation
import KoppsaLibrary
import LibraryValidateCore

/// The library-build tool (doc 08, 9): validates the library and writes `library.bin`.
public enum BuildCommand {
    public enum Outcome: Sendable, Hashable { case written, unchanged, failed }

    /// Output lines, exit code and what happened to the output file. Hard issues print as library-validate prints
    /// them and write nothing; warnings are printed and the build goes on. An existing output with the same
    /// content hash and format version is left untouched; otherwise the file is written atomically.
    public static func run(root: URL, output: URL) -> (lines: [String], exitCode: Int32, outcome: Outcome) {
        let result: LibraryBuilder.Result
        do {
            result = try LibraryBuilder.build(root: root)
        } catch {
            return (["error: cannot build the library at \(root.path): \(error)"], 1, .failed)
        }
        var lines = result.issues.map(ValidateCommand.line)
        guard let bundle = result.bundle else {
            let errors = result.issues.filter { !$0.isWarning }.count
            lines.append(ValidateCommand.summary(palettes: result.paletteCount, errors: errors,
                                                 warnings: result.issues.count - errors))
            return (lines, 1, .failed)
        }

        var outcome = Outcome.written
        if let existing = try? Data(contentsOf: output),
           (try? LibraryBundleCodec.formatVersion(of: existing)) == LibraryBundleCodec.formatVersion,
           (try? LibraryBundleCodec.decode(existing))?.contentHash == bundle.contentHash {
            outcome = .unchanged
        } else {
            do {
                let data = try LibraryBundleCodec.encode(bundle)
                try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: output, options: .atomic)
            } catch {
                lines.append("error: cannot write \(output.path): \(error)")
                return (lines, 1, .failed)
            }
        }
        let n = bundle.entries.count
        lines.append("library \(bundle.version): \(n) palette\(n == 1 ? "" : "s"), \(bundle.contentHash.prefix(12))")
        return (lines, 0, outcome)
    }
}

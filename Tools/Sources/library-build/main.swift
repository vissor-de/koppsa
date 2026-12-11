import Foundation
import LibraryBuildCore

// Usage: library-build <repo root> <output file>
let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: library-build <repo root> <output file>\n".utf8))
    exit(2)
}
let result = BuildCommand.run(root: URL(fileURLWithPath: arguments[0], isDirectory: true),
                              output: URL(fileURLWithPath: arguments[1]))
for line in result.lines { print(line) }
exit(result.exitCode)

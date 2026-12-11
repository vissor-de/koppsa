import Foundation
import LibraryReportCore

// Usage: library-report [repo root] [--json]
let arguments = Array(CommandLine.arguments.dropFirst())
let json = arguments.contains("--json")
let path = arguments.first { $0 != "--json" } ?? FileManager.default.currentDirectoryPath
let result = ReportCommand.run(root: URL(fileURLWithPath: path, isDirectory: true), json: json)
for line in result.lines { print(line) }
exit(result.exitCode)

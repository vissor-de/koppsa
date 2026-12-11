import Foundation
import LibraryValidateCore

// Usage: library-validate [repo root, default current directory]
let arguments = CommandLine.arguments.dropFirst()
let root = URL(fileURLWithPath: arguments.first ?? FileManager.default.currentDirectoryPath, isDirectory: true)
let result = ValidateCommand.run(root: root)
for line in result.lines { print(line) }
exit(result.exitCode)

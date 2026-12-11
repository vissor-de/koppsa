import Foundation
import KoppsaTopic

/// Reads the library source folder of the repository (doc 04, 2). Used by the tools and curator mode only;
/// the app reads `library.bin`.
public enum LibraryFolder {
    /// Reads `library/palettes/*.json`, the ids in `library/retired/*.json`, `library/collections.json` if present,
    /// and the three topic data files. A palette file that fails to decode becomes an h1 issue and loading continues.
    public static func load(root: URL) throws -> (palettes: [String: PaletteFile], retiredIDs: Set<String>,
                                                  collections: [Collection], data: TopicData, decodeErrors: [LibraryIssue]) {
        let library = root.appendingPathComponent("library")
        let data = try TopicData(
            vocabulary: Data(contentsOf: library.appendingPathComponent("vocabulary.json")),
            industries: Data(contentsOf: library.appendingPathComponent("industries.json")),
            naming: Data(contentsOf: library.appendingPathComponent("naming.json"))
        )

        var palettes = [String: PaletteFile]()
        var errors = [LibraryIssue]()
        for url in try jsonFiles(in: library.appendingPathComponent("palettes")) {
            let name = url.lastPathComponent
            do {
                palettes[name] = try PaletteFile.migrate(Data(contentsOf: url))
            } catch {
                errors.append(LibraryIssue(file: name, rule: .h1Schema, message: "can’t read: \(describe(error))", isWarning: false))
            }
        }

        struct Retired: Decodable { let id: String }
        var retired = Set<String>()
        for url in try jsonFiles(in: library.appendingPathComponent("retired")) {
            let id = (try? JSONDecoder().decode(Retired.self, from: Data(contentsOf: url)))?.id
            retired.insert(id ?? url.deletingPathExtension().lastPathComponent)
        }

        var collections = [Collection]()
        let collectionsURL = library.appendingPathComponent("collections.json")
        if FileManager.default.fileExists(atPath: collectionsURL.path) {
            do {
                collections = try JSONDecoder().decode([Collection].self, from: Data(contentsOf: collectionsURL))
            } catch {
                errors.append(LibraryIssue(file: "collections.json", rule: .collection,
                                              message: "can’t read: \(describe(error))", isWarning: false))
            }
        }
        return (palettes, retired, collections, data, errors)
    }

    /// `*.json` files in a folder, sorted by name; a missing folder has none.
    static func jsonFiles(in folder: URL) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// A short, readable decoder message.
    static func describe(_ error: Error) -> String {
        switch error {
        case let DecodingError.keyNotFound(key, context):
            return "missing key “\(path(context.codingPath + [key]))”"
        case let DecodingError.typeMismatch(_, context), let DecodingError.valueNotFound(_, context):
            return "\(context.debugDescription) at “\(path(context.codingPath))”"
        case let DecodingError.dataCorrupted(context):
            return context.codingPath.isEmpty ? context.debugDescription : "\(context.debugDescription) at “\(path(context.codingPath))”"
        case let e as PaletteFileError:
            return e.description
        default:
            return error.localizedDescription
        }
    }

    static func path(_ keys: [any CodingKey]) -> String {
        keys.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
            .replacingOccurrences(of: ".[", with: "[")
    }
}

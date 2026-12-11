import CryptoKit
import Foundation

/// The built library the app ships as `library.bin` (doc 04, 6; doc 08, 9). Entries are sorted by id; nothing in it
/// is a dictionary, so the same sources always give the same bytes.
public struct LibraryBundle: Sendable, Hashable, Codable {
    /// `library/VERSION`, e.g. "0.1".
    public var version: String
    /// SHA-256, lowercase hex, over the source files (`LibraryBuilder.contentHash`).
    public var contentHash: String
    public var entries: [LibraryEntry]
    public var collections: [Collection]

    public init(version: String, contentHash: String, entries: [LibraryEntry], collections: [Collection]) {
        self.version = version
        self.contentHash = contentHash
        self.entries = entries
        self.collections = collections
    }
}

public enum LibraryBundleError: Error, Sendable, Hashable, CustomStringConvertible {
    case wrongMagic
    case unknownFormatVersion(Int)
    case truncated
    case decompressionFailed
    case undecodable(String)

    public var description: String {
        switch self {
        case .wrongMagic: "not a library file (the file does not start with KPLB)"
        case .unknownFormatVersion(let v): "library format version \(v) is not supported (only version \(LibraryBundleCodec.formatVersion))"
        case .truncated: "library file is truncated (shorter than its 6-byte header)"
        case .decompressionFailed: "library payload cannot be decompressed (LZFSE)"
        case .undecodable(let reason): "library payload cannot be decoded: \(reason)"
        }
    }
}

/// `library.bin`: "KPLB", a big-endian UInt16 format version, then the bundle as a binary property list
/// compressed with LZFSE.
public enum LibraryBundleCodec {
    public static let magic = Data("KPLB".utf8)
    public static let formatVersion = 1
    static let headerLength = 6

    public static func encode(_ bundle: LibraryBundle) throws -> Data {
        try encode(bundle, formatVersion: formatVersion)
    }

    /// Any format version, so tests can write a file the decoder must refuse.
    static func encode(_ bundle: LibraryBundle, formatVersion: Int) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let plist = try encoder.encode(bundle)
        let payload = try (plist as NSData).compressed(using: .lzfse) as Data
        var out = magic
        out.append(UInt8(truncatingIfNeeded: formatVersion >> 8))
        out.append(UInt8(truncatingIfNeeded: formatVersion))
        out.append(payload)
        return out
    }

    /// The format version in the header, without decoding the payload.
    public static func formatVersion(of data: Data) throws -> Int {
        let bytes = [UInt8](data.prefix(headerLength))
        guard bytes.count >= magic.count, Data(bytes.prefix(magic.count)) == magic else {
            throw bytes.count < magic.count && magic.starts(with: bytes) ? LibraryBundleError.truncated : LibraryBundleError.wrongMagic
        }
        guard bytes.count == headerLength else { throw LibraryBundleError.truncated }
        return Int(bytes[4]) << 8 | Int(bytes[5])
    }

    public static func decode(_ data: Data) throws -> LibraryBundle {
        let version = try formatVersion(of: data)
        guard version == formatVersion else { throw LibraryBundleError.unknownFormatVersion(version) }
        let payload = Data(data.dropFirst(headerLength))
        let plist: Data
        do {
            plist = try (payload as NSData).decompressed(using: .lzfse) as Data
        } catch {
            throw LibraryBundleError.decompressionFailed
        }
        guard !plist.isEmpty else { throw LibraryBundleError.decompressionFailed }
        do {
            return try PropertyListDecoder().decode(LibraryBundle.self, from: plist)
        } catch {
            throw LibraryBundleError.undecodable(LibraryFolder.describe(error))
        }
    }
}

/// Builds the bundle from the library folder of a repository (doc 08, 9).
public enum LibraryBuilder {
    public struct Result: Sendable {
        /// Decode errors and every validation issue, sorted as library-validate prints them.
        public var issues: [LibraryIssue]
        /// Palette files found, readable or not.
        public var paletteCount: Int
        /// Nil when any hard rule fails.
        public var bundle: LibraryBundle?
    }

    public static func build(root: URL) throws -> Result {
        let l = try LibraryFolder.load(root: root)
        let issues = LibraryValidator.sorted(
            l.decodeErrors + LibraryValidator.validate(library: l.palettes, retiredIDs: l.retiredIDs,
                                                       collections: l.collections, data: l.data)
        )
        let count = l.palettes.count + l.decodeErrors.filter { $0.file != "collections.json" }.count
        guard !issues.contains(where: { !$0.isWarning }) else { return Result(issues: issues, paletteCount: count, bundle: nil) }

        let entries = try l.palettes.values.sorted { $0.id < $1.id }.map { try LibraryEntry(file: $0, naming: l.data.naming) }
        let bundle = LibraryBundle(version: try version(root: root), contentHash: try contentHash(root: root),
                                   entries: entries, collections: l.collections)
        return Result(issues: issues, paletteCount: count, bundle: bundle)
    }

    /// `library/VERSION` without surrounding whitespace.
    public static func version(root: URL) throws -> String {
        let url = root.appendingPathComponent("library/VERSION")
        return try String(decoding: Data(contentsOf: url), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The source files that make the bundle, as paths relative to `library/`, in name order: every
    /// `palettes/*.json`, `collections.json` when present, `VERSION`, `vocabulary.json`, `industries.json` and
    /// `naming.json`.
    public static func sourceFiles(root: URL) throws -> [String] {
        let library = root.appendingPathComponent("library")
        var names = try LibraryFolder.jsonFiles(in: library.appendingPathComponent("palettes")).map { "palettes/" + $0.lastPathComponent }
        if FileManager.default.fileExists(atPath: library.appendingPathComponent("collections.json").path) {
            names.append("collections.json")
        }
        names += ["VERSION", "vocabulary.json", "industries.json", "naming.json"]
        return names.sorted()
    }

    /// SHA-256 over each source file in name order: its relative path in UTF-8, a zero byte, its length as a
    /// big-endian UInt64, then its bytes. Lowercase hex.
    public static func contentHash(root: URL) throws -> String {
        let library = root.appendingPathComponent("library")
        var hasher = SHA256()
        for name in try sourceFiles(root: root) {
            let bytes = try Data(contentsOf: library.appendingPathComponent(name))
            hasher.update(data: Data(name.utf8))
            hasher.update(data: Data([0]))
            let n = UInt64(bytes.count)
            hasher.update(data: Data((0..<8).map { UInt8(truncatingIfNeeded: n >> (8 * (7 - UInt64($0)))) }))
            hasher.update(data: bytes)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

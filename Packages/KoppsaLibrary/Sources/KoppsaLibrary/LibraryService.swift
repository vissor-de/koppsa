import Foundation
import KoppsaTopic

/// Reads `library.bin` once and keeps the bundle (doc 04, 7). A missing or corrupt file throws a clear error.
public actor LibraryService {
    public enum LoadError: Error, Sendable, Hashable, CustomStringConvertible {
        case missing(String)
        case unreadable(path: String, reason: String)
        case corrupt(path: String, LibraryBundleError)
        case noTopicData

        public var description: String {
            switch self {
            case .missing(let path): "library file not found at \(path)"
            case let .unreadable(path, reason): "library file at \(path) cannot be read: \(reason)"
            case let .corrupt(path, error): "library file at \(path) is corrupt: \(error.description)"
            case .noTopicData: "the library catalog needs topic data; create the service with init(url:data:)"
            }
        }
    }

    public let url: URL
    private var cached: LibraryBundle?
    private var cachedCatalog: LibraryCatalog?
    /// The vocabulary, industries and naming the catalog's searches and candidates use.
    public let data: TopicData?

    public init(url: URL, data: TopicData? = nil) {
        self.url = url
        self.data = data
    }

    /// `library.bin` in the main bundle's resources.
    public static func bundled(data: TopicData? = nil) -> LibraryService {
        let url = Bundle.main.url(forResource: "library", withExtension: "bin")
            ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/library.bin")
        return LibraryService(url: url, data: data)
    }

    /// The bundle, read and decoded on first use.
    public func bundle() throws -> LibraryBundle {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path) else { throw LoadError.missing(url.path) }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LoadError.unreadable(path: url.path, reason: error.localizedDescription)
        }
        do {
            let bundle = try LibraryBundleCodec.decode(data)
            cached = bundle
            return bundle
        } catch let error as LibraryBundleError {
            throw LoadError.corrupt(path: url.path, error)
        }
    }

    /// The query layer over the bundle, built on first call and kept.
    public func catalog() throws -> LibraryCatalog {
        if let cachedCatalog { return cachedCatalog }
        guard let data else { throw LoadError.noTopicData }
        let catalog = try LibraryCatalog(bundle: bundle(), data: data)
        cachedCatalog = catalog
        return catalog
    }

    public var version: String {
        get throws { try bundle().version }
    }

    public var contentHash: String {
        get throws { try bundle().contentHash }
    }
}

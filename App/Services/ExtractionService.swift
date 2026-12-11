import CoreGraphics
import Foundation
import ImageIO
import KoppsaEngine
import UniformTypeIdentifiers

/// Starts and stops security-scoped access to a file the user chose or dropped. Injectable so tests can count.
protocol SecurityScope: Sendable {
    /// Returns whether access was started; only then is `stop` called.
    func start(_ url: URL) -> Bool
    func stop(_ url: URL)
}

struct SystemSecurityScope: SecurityScope {
    func start(_ url: URL) -> Bool { url.startAccessingSecurityScopedResource() }
    func stop(_ url: URL) { url.stopAccessingSecurityScopedResource() }
}

/// What the Image door shows about a file: its name, size on disk, kind, pixel size and colour space, all read
/// from the file system and the image header.
struct ImageFileInfo: Sendable, Hashable {
    let name: String
    let byteCount: Int64?
    let kind: String?
    let pixelSize: CGSize?
    let colourSpace: String?

    /// "48.2 MB", "15 bytes": the system's file size format, in the app's language (audit 4, A41).
    var sizeText: String? {
        byteCount.map { $0.formatted(.byteCount(style: .file).locale(AppLocale.text)) }
    }

    static func read(_ url: URL) -> ImageFileInfo {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .localizedTypeDescriptionKey])
        var pixelSize: CGSize?
        var space: String?
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            if let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
                pixelSize = CGSize(width: w, height: h)
            }
            space = (props[kCGImagePropertyProfileName] as? String).map(shortSpaceName)
                ?? (props[kCGImagePropertyColorModel] as? String)
        }
        // A PDF has no pixel size: its first page as the door renders it (C26).
        if pixelSize == nil, UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true,
           let document = CGPDFDocument(url as CFURL), let page = document.page(at: 1) {
            let box = page.getBoxRect(.mediaBox)
            if box.width > 0, box.height > 0 {
                let k = Double(ImageSampler.pdfLongSide) / Double(max(box.width, box.height))
                pixelSize = CGSize(width: (box.width * k).rounded(), height: (box.height * k).rounded())
            }
        }
        return ImageFileInfo(name: url.lastPathComponent, byteCount: values?.fileSize.map(Int64.init),
                             kind: values?.localizedTypeDescription, pixelSize: pixelSize, colourSpace: space)
    }

    /// The common profile names the way the design writes them ("sRGB IEC61966-2.1" is "sRGB").
    static func shortSpaceName(_ profile: String) -> String {
        if profile.hasPrefix("sRGB") { return "sRGB" }
        if profile.hasPrefix("Display P3") { return "Display P3" }
        if profile.hasPrefix("Adobe RGB") { return "Adobe RGB" }
        return profile
    }
}

/// A file the Image door cannot read (screen 34).
struct UnreadableImage: Error, Sendable, Hashable {
    enum Reason: Sendable, Hashable {
        /// A type ImageIO is not asked to read (doc 08 section 6.2).
        case unsupported
        /// A layered Photoshop file (the case screen 34 draws).
        case layered
        /// A supported type that does not decode, or a file that cannot be opened.
        case corrupt
        /// Below 32 px on the short side (doc 06 section 4.4).
        case tooSmall
        /// A recent image whose file is gone (C11).
        case missing

        var explanation: String {
            switch self {
            case .layered:
                "Layered Photoshop files aren’t supported yet. Save a flattened PNG or JPEG, or take a screenshot "
                    + "of the artwork and paste it here."
            case .unsupported, .corrupt:
                "This file isn’t an image Koppsa can read. Try PNG, JPEG, HEIC, TIFF, WebP or PDF (first page)."
            case .tooSmall:
                "This image is too small to read colours from reliably."
            case .missing:
                "The file couldn’t be opened because there is no such file. It was moved or deleted, so it has left "
                    + "Recent images."
            }
        }
    }

    let file: ImageFileInfo
    let reason: Reason
}

/// One extraction: the file, the stage-1 thumbnail (shown and written as the origin), the clusters and the
/// tones selected from them.
struct ExtractionResult: @unchecked Sendable {
    let url: URL
    let imageID: UUID
    let file: ImageFileInfo
    let thumbnail: CGImage
    let clusters: ClusterSet
    let toneCount: Int
    let locked: Set<Int>
    let options: ExtractionOptions
    let tones: [Tone]

    /// The cluster a tone was selected from.
    func clusterIndex(of tone: Tone) -> Int? {
        clusters.clusters.indices.first { Extraction.toneID(seed: clusters.seed, clusterIndex: $0) == tone.id }
    }
}

/// Reads images for the Image door (doc 08 section 6.2): ImageIO decode, the two-stage downsample and the
/// engine's clustering and selection. Clusters are cached by URL, modification date and seed, so a tone count
/// or option change reruns the selection only. A new request cancels the one before it. Security-scoped access is
/// stopped on every path.
actor ExtractionService {
    static let defaultSeed: UInt64 = 42
    /// The short side below which a file is too small (doc 06 section 4.4).
    static let minimumShortSide = 32
    /// Cached cluster sets kept.
    static let cacheSize = 4

    private struct Key: Hashable {
        let url: URL
        let modified: Date?
        let seed: UInt64
    }

    private struct Entry: @unchecked Sendable {
        let imageID: UUID
        let file: ImageFileInfo
        let thumbnail: CGImage
        let clusters: ClusterSet
    }

    private let scope: any SecurityScope
    private let beforeClustering: @Sendable () async -> Void
    private var cache: [(key: Key, entry: Entry)] = []
    /// Audit 1, S15: each caller's running request; a new request cancels only its own caller's earlier one, so
    /// one window's Image door never cancels another's, or the curator's import.
    private var current: [String: Task<Entry, Error>] = [:]
    private var generation: [String: Int] = [:]

    /// Files decoded and cluster sets computed, for tests.
    private(set) var decodes = 0
    private(set) var clusterings = 0

    init(scope: any SecurityScope = SystemSecurityScope(), beforeClustering: @escaping @Sendable () async -> Void = {}) {
        self.scope = scope
        self.beforeClustering = beforeClustering
    }

    func extract(url: URL, toneCount: Int, seed: UInt64 = defaultSeed, locked: Set<Int> = [],
                 options: ExtractionOptions = .init(), caller: String = "shared") async throws
        -> ExtractionResult {
        let started = scope.start(url)
        defer { if started { scope.stop(url) } }
        current[caller]?.cancel()
        generation[caller, default: 0] += 1
        let mine = generation[caller]
        try Task.checkCancellation()

        let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let key = Key(url: url, modified: modified, seed: seed)
        let entry: Entry
        if let hit = cache.first(where: { $0.key == key })?.entry {
            entry = hit
        } else {
            let hook = beforeClustering
            let task = Task.detached(priority: .userInitiated) { () throws -> Entry in
                let decoded = try Self.decode(url)
                try Task.checkCancellation()
                await hook()
                try Task.checkCancellation()
                let clusters = Extraction.clusters(decoded.image, seed: seed)
                try Task.checkCancellation()
                return Entry(imageID: UUID(), file: decoded.file, thumbnail: decoded.thumbnail, clusters: clusters)
            }
            current[caller] = task
            let outcome = await withTaskCancellationHandler {
                await task.result
            } onCancel: {
                task.cancel()
            }
            if current[caller] == task { current[caller] = nil }
            if case .failure(let error) = outcome, !(error is CancellationError) { decodes += 1; throw error }
            if case .success = outcome { decodes += 1; clusterings += 1 }
            guard mine == generation[caller], case .success(let made) = outcome else { throw CancellationError() }
            entry = made
            cache.removeAll { $0.key == key }
            cache.insert((key, made), at: 0)
            if cache.count > Self.cacheSize { cache.removeLast() }
        }
        try Task.checkCancellation()
        guard mine == generation[caller] else { throw CancellationError() }
        let tones = Extraction.select(entry.clusters, count: toneCount, locked: locked, options: options,
                                      imageID: entry.imageID)
        return ExtractionResult(url: url, imageID: entry.imageID, file: entry.file, thumbnail: entry.thumbnail,
                                clusters: entry.clusters, toneCount: toneCount, locked: locked, options: options,
                                tones: tones)
    }

    private struct Decoded: @unchecked Sendable {
        let file: ImageFileInfo
        let thumbnail: CGImage
        let image: LabImage
    }

    /// Checks the type, reads the file and decodes it. Throws `UnreadableImage` for anything it cannot read.
    private static func decode(_ url: URL) throws -> Decoded {
        let file = ImageFileInfo.read(url)
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: UTType("com.adobe.photoshop-image") ?? .data) == true {
            throw UnreadableImage(file: file, reason: .layered)
        }
        guard ImageDrop.accepts(url) else { throw UnreadableImage(file: file, reason: .unsupported) }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw UnreadableImage(file: file, reason: .corrupt)
        }
        let decoded: ImageDecoder.Decoded
        do {
            decoded = try ImageDecoder.decode(data)
        } catch {
            throw UnreadableImage(file: file, reason: .corrupt)
        }
        let short = file.pixelSize.map { Int(min($0.width, $0.height)) }
            ?? min(decoded.thumbnail.width, decoded.thumbnail.height)
        guard short >= minimumShortSide else { throw UnreadableImage(file: file, reason: .tooSmall) }
        return Decoded(file: file, thumbnail: decoded.thumbnail, image: decoded.image)
    }
}

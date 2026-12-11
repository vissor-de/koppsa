import Foundation
import os
import KoppsaEngine
import KoppsaTokens

/// The designer's palettes on disk (doc 08, 5): Palettes/<id>/, Trash/<id>/ and Collections.json under one root.
/// Every write is atomic; files it cannot read are reported and never deleted or overwritten.
public actor PaletteStore {
    public static let trashDays = 30
    static let day: TimeInterval = 86_400

    public nonisolated let root: URL
    let clock: any StoreClock
    let ids: any IDSource
    /// The time zone of export dates (yyyy-MM-dd).
    public nonisolated let timeZone: TimeZone
    /// Test hook: replaces the final rename of an atomic write.
    var replaceHook: (@Sendable (URL, URL) throws -> Void)?
    /// The last loaded or written history per palette, valid while the file size matches.
    var histories: [UUID: CachedHistory] = [:]
    /// For tests: the names of the newest files written (atomic writes and history appends), oldest first.
    private(set) var writeLog = [String]()
    /// Audit 6, S4: the Palettes and Trash folders in memory (FolderIndex.swift).
    var folders = FolderIndex()
    var fullScan: Task<Void, Never>?
    var rescanAgain = false
    var watcher: StoreWatcher?
    var realRoot: String?
    var externalChange: (@Sendable () -> Void)?
    var drain: Task<Void, Never>?
    var pendingFull = false
    var pendingPalettes = Set<String>()
    var pendingTrash = Set<String>()
    /// Audit 6, S24: each palette.json's stamp when this store last read it whole or wrote it, so a save skips
    /// reading back a file it knows.
    var knownReadable: [UUID: FileStamp] = [:]
    /// Collections.json as last read, with its stamp: a listing reads it again only when it changed.
    var collectionsCache: (stamp: FileStamp, file: CollectionsFile)?

    public init(root: URL, clock: some StoreClock = SystemClock(), ids: some IDSource = RandomIDs(),
                timeZone: TimeZone = .current) {
        self.root = root
        self.clock = clock
        self.ids = ids
        self.timeZone = timeZone
    }

    /// Application Support/Koppsa (inside the sandbox container when sandboxed), created if missing.
    public static func defaultRoot() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        let root = support.appendingPathComponent("Koppsa", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    // MARK: - Coding

    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(isoFormat.format(wholeSeconds(date)))
        }
        return e
    }

    // Audit 6, S4: one decoder, not one per file. JSONDecoder is safe to use from several threads.
    nonisolated(unsafe) static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            guard let date = try? isoFormat.parse(s) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not an ISO 8601 date: \(s)")
            }
            return date
        }
        return d
    }()

    // Safe: UTC is always a known time zone.
    static let isoFormat = Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: "UTC")!)

    static func wholeSeconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    func now() -> Date { Self.wholeSeconds(clock.now()) }

    // MARK: - Paths

    var palettesFolder: URL { root.appendingPathComponent("Palettes", isDirectory: true) }
    var trashFolder: URL { root.appendingPathComponent("Trash", isDirectory: true) }
    var collectionsURL: URL { root.appendingPathComponent("Collections.json") }
    func folder(_ id: UUID) -> URL { palettesFolder.appendingPathComponent(id.uuidString, isDirectory: true) }
    func trashed(_ id: UUID) -> URL { trashFolder.appendingPathComponent(id.uuidString, isDirectory: true) }
    static let documentName = "palette.json", historyName = "history.jsonl", originName = "origin.jpg"
    static let deletedName = "deleted.json"

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// A palette ID from a folder name, only when the name is exactly the ID's canonical form.
    static func paletteID(_ name: String) -> UUID? {
        guard let id = UUID(uuidString: name), id.uuidString == name else { return nil }
        return id
    }

    /// Subfolders, hidden entries and plain files left out.
    static func subfolders(_ url: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    // MARK: - Atomic writes

    func setReplaceHook(_ hook: (@Sendable (URL, URL) throws -> Void)?) { replaceHook = hook }

    func noteWrite(_ name: String) {
        writeLog.append(name)
        if writeLog.count > 200 { writeLog.removeFirst(100) }
    }

    /// Whether the palette's folder exists (not deleted, not in the trash).
    public func contains(_ id: UUID) -> Bool { Self.exists(folder(id)) }

    /// Writes to a temporary file in the same folder, then renames it over the destination.
    func writeAtomically(_ data: Data, to url: URL) throws {
        let temporary = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw StoreError.writing(error)
        }
        do {
            if let replaceHook { try replaceHook(temporary, url) } else { try Self.rename(temporary, url) }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        noteWrite(url.lastPathComponent)
    }

    static func rename(_ from: URL, _ to: URL) throws {
        guard Foundation.rename(from.path, to.path) == 0 else {
            let code = errno
            let reason = String(cString: strerror(code))
            throw [EACCES, EPERM, EROFS].contains(code) ? StoreError.writeDenied(reason) : StoreError.writeFailed(reason)
        }
    }

    // MARK: - Reading

    /// Audit 4, A40: what a person reads stays plain ("palette.json is damaged."); the decoder's own text goes to
    /// the log, not the toast.
    static func reason(_ error: any Error, file: String) -> String {
        if let e = error as? StoreError { return e.message }
        if let e = error as? DecodingError {
            switch e {
            case .dataCorrupted(let c):
                historyLog.error("\(file, privacy: .public) is damaged: \(c.debugDescription, privacy: .public)")
                return "\(file) is damaged."
            case .keyNotFound(let key, _): return "\(file) is missing \u{201C}\(key.stringValue)\u{201D}."
            case .typeMismatch(_, let c), .valueNotFound(_, let c):
                let path = c.codingPath.map(\.stringValue).joined(separator: ".")
                historyLog.error("\(file, privacy: .public) has an invalid value at \(path, privacy: .public): \(c.debugDescription, privacy: .public)")
                return "\(file) is damaged."
            @unknown default: return "\(file) can’t be read."
            }
        }
        historyLog.error("\(file, privacy: .public) can’t be read: \(error.localizedDescription, privacy: .public)")
        return "\(file) can’t be read."
    }

    /// Reads palette.json in a folder; errors are StoreErrors with a reason.
    func readDocument(in folder: URL) throws -> PaletteDocument {
        let url = folder.appendingPathComponent(Self.documentName)
        let stamp = FileStamp.of(url)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw StoreError.unreadable("\(Self.documentName) is missing.")
        }
        do {
            let doc = try PaletteDocument.decode(from: data)
            if folder == self.folder(doc.id) { knownReadable[doc.id] = stamp }
            return doc
        } catch let e as StoreError {
            throw e
        } catch {
            throw StoreError.unreadable(Self.reason(error, file: Self.documentName))
        }
    }

    /// The fields a listing needs, read in one pass: the whole file is parsed as JSON (so damaged JSON is caught), but
    /// only these fields are decoded into types. load() checks the rest of the document.
    struct SummaryProbe: Decodable {
        let id: UUID
        let name: String
        let modified: Date
        let palette: Palette
        let tags: [String]
        let libraryOrigin: String?
        let lastExport: Date?

        /// Only a preset's last export date.
        struct PresetProbe: Decodable { let lastExport: Date? }

        enum CodingKeys: String, CodingKey { case schema, id, name, modified, palette, tags, libraryOrigin, presets }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            try PaletteDocument.check(schema: c.decode(Int.self, forKey: .schema))
            id = try c.decode(UUID.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            modified = try c.decode(Date.self, forKey: .modified)
            palette = try c.decode(Palette.self, forKey: .palette)
            tags = try c.decode([String].self, forKey: .tags)
            libraryOrigin = try c.decodeIfPresent(String.self, forKey: .libraryOrigin)
            lastExport = try c.decodeIfPresent([PresetProbe].self, forKey: .presets)?.compactMap(\.lastExport).max()
        }
    }

    static func readSummary(in folder: URL) throws -> PaletteSummary {
        let url = folder.appendingPathComponent(documentName)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw StoreError.unreadable("\(documentName) is missing.")
        }
        return try summary(from: data)
    }

    /// A summary from palette.json's bytes.
    static func summary(from data: Data) throws -> PaletteSummary {
        do {
            let p = try decoder.decode(SummaryProbe.self, from: data)
            return PaletteSummary(id: p.id, name: p.name, modified: p.modified, hex: p.palette.displayed.tones.map(\.hex),
                                  tags: p.tags, libraryOrigin: p.libraryOrigin, lastExport: p.lastExport)
        } catch let e as StoreError {
            throw e
        } catch {
            throw StoreError.unreadable(reason(error, file: documentName))
        }
    }

    /// Reads summaries of many folders at once, spread over the cores. Results keep the input order.
    static func readSummaries(_ folders: [URL]) -> [Result<PaletteSummary, StoreError>] {
        let results = ResultBox(count: folders.count)
        DispatchQueue.concurrentPerform(iterations: folders.count) { i in
            let r: Result<PaletteSummary, StoreError>
            do { r = .success(try readSummary(in: folders[i])) } catch let e as StoreError { r = .failure(e) } catch {
                r = .failure(.unreadable(reason(error, file: documentName)))
            }
            results.set(i, r)
        }
        return results.values
    }

    final class ResultBox: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [Result<PaletteSummary, StoreError>?]
        init(count: Int) { storage = Array(repeating: nil, count: count) }
        func set(_ i: Int, _ r: Result<PaletteSummary, StoreError>) { lock.withLock { storage[i] = r } }
        // Safe: every index is set before values is read.
        var values: [Result<PaletteSummary, StoreError>] { lock.withLock { storage.map { $0! } } }
    }

    struct SchemaProbe: Decodable { let schema: Int }

    // MARK: - Palettes

    public func create(name: String, palette: Palette, roles: RoleMap, tokens: TokenSystem,
                       topic: TopicProvenance?, libraryOrigin: String?) throws -> PaletteDocument {
        let id = ids.newID()
        let date = now()
        // Audit 1, S28: a name the app makes (a door, an image file, the library) fits the 40-character rule.
        let name = NameClip.clip(name, limit: Self.paletteNameLength.upperBound)
        var palette = palette
        palette.name = NameClip.clip(palette.name, limit: Self.paletteNameLength.upperBound)
        let doc = PaletteDocument(id: id, name: name, created: date, modified: date, palette: palette, roles: roles,
                                  tokens: tokens, topic: topic, libraryOrigin: libraryOrigin)
        try add(doc)
        return doc
    }

    /// Writes a new palette folder; the ID must be unused.
    func add(_ doc: PaletteDocument) throws {
        let folder = folder(doc.id)
        guard !Self.exists(folder), !Self.exists(trashed(doc.id)) else { throw StoreError.alreadyExists(doc.id) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        try writeDocument(doc)
    }

    /// Writes palette.json and keeps the index and the readable stamp current.
    func writeDocument(_ doc: PaletteDocument) throws {
        let url = folder(doc.id).appendingPathComponent(Self.documentName)
        let data = try doc.encoded()
        try writeAtomically(data, to: url)
        knownReadable[doc.id] = FileStamp.of(url)
        indexWrote(data, in: doc.id)
    }

    /// Sets modified from the clock and writes atomically. Refuses to overwrite a file it cannot read.
    public func save(_ doc: PaletteDocument) throws {
        let folder = folder(doc.id)
        guard Self.exists(folder) else { throw StoreError.notFound(doc.id) }
        // Audit 6, S24: read back only when the file isn't the one this store last read or wrote.
        let url = folder.appendingPathComponent(Self.documentName)
        if let stamp = FileStamp.of(url), knownReadable[doc.id] != stamp {
            _ = try readDocument(in: folder)
        }
        var doc = doc
        doc.schema = PaletteDocument.currentSchema
        doc.modified = now()
        try writeDocument(doc)
    }

    public func load(_ id: UUID) throws -> PaletteDocument {
        let folder = folder(id)
        guard Self.exists(folder.appendingPathComponent(Self.documentName)) else { throw StoreError.notFound(id) }
        return try readDocument(in: folder)
    }

    /// Summaries newest modified first (then by name and ID), plus the folders that cannot be read. Audit 6, S4:
    /// from the index, read from disk once.
    public func list() async -> StoreListing {
        await ensureIndex()
        return indexedListing()
    }

    /// A copy with a new ID, named by `CopyName` ("<name> copy", "<name> copy 2" …, within 40 characters); history
    /// and origin thumbnail are copied too.
    public func duplicate(_ id: UUID) async throws -> PaletteDocument {
        let source = try load(id)
        let names = Set(await list().summaries.map(\.name))
        let name = CopyName.make(source.name, taken: names, limit: Self.paletteNameLength.upperBound)
        let date = now()
        let copy = PaletteDocument(id: ids.newID(), name: name, created: date, modified: date, palette: source.palette,
                                   roles: source.roles, tokens: source.tokens, topic: source.topic,
                                   tags: source.tags, libraryOrigin: source.libraryOrigin,
                                   historyCursor: source.historyCursor)
        try add(copy)
        try copyHistory(from: id, to: copy.id)
        for file in [Self.originName] {
            let from = folder(id).appendingPathComponent(file)
            guard Self.exists(from) else { continue }
            do {
                try FileManager.default.copyItem(at: from, to: folder(copy.id).appendingPathComponent(file))
            } catch {
                throw StoreError.writeFailed(error.localizedDescription)
            }
        }
        return copy
    }

    public static let paletteNameLength = 1...40

    /// Renames a palette (Your library, screen 61): 1 to 40 characters after trimming, like collections and presets.
    /// Returns the name as stored.
    @discardableResult
    public func rename(_ id: UUID, to raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.paletteNameLength.contains(name.count) else { throw StoreError.invalidPaletteName(raw) }
        var doc = try load(id)
        doc.name = name
        try save(doc)
        return name
    }

    public func setTags(_ tags: [String], for id: UUID) throws {
        let normalised = try PaletteDocument.normalisedTags(tags)
        var doc = try load(id)
        doc.tags = normalised
        try save(doc)
    }

    // MARK: - Recently deleted

    /// Moves Palettes/<id> to Trash/<id> with deleted.json beside palette.json.
    public func delete(_ id: UUID) throws {
        let from = folder(id)
        guard Self.exists(from) else { throw StoreError.notFound(id) }
        let to = trashed(id)
        guard !Self.exists(to) else { throw StoreError.alreadyExists(id) }
        histories[id] = nil
        let marker = from.appendingPathComponent(Self.deletedName)
        try writeAtomically(Self.encoder.encode(DeletedMarker(schema: 1, deletedAt: now())), to: marker)
        do {
            try FileManager.default.createDirectory(at: trashFolder, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: from, to: to)
        } catch {
            try? FileManager.default.removeItem(at: marker)
            indexMoved(id)
            throw StoreError.writeFailed(error.localizedDescription)
        }
        indexMoved(id)
    }

    func deletedAt(_ folder: URL) -> Date? { Self.readDeletedAt(folder) }

    func daysLeft(_ deletedAt: Date) -> Int {
        let days = Int((now().timeIntervalSince(deletedAt) / Self.day).rounded(.down))
        return min(Self.trashDays, max(0, Self.trashDays - days))
    }

    /// Newest deleted first. Folders without a readable deleted.json are left out (emptyTrash still removes them).
    /// Audit 6, S4: from the index.
    public func trash() async -> [TrashEntry] {
        await ensureIndex()
        return indexedTrash().map {
            TrashEntry(id: $0.id, deletedAt: $0.deletedAt, daysLeft: daysLeft($0.deletedAt), summary: $0.summary)
        }
    }

    /// Moves it back and removes deleted.json; collection membership was never touched.
    /// Puts it back. Returns the id it has back in Your library.
    ///
    /// Audit 1, S5: it always comes back while it is in Recently deleted. If a palette folder with its id is already
    /// there, both are kept: the trashed one comes back as a copy with a new id, its history and origin with it.
    @discardableResult public func restore(_ id: UUID) async throws -> UUID {
        let from = trashed(id)
        guard Self.exists(from) else { throw StoreError.notInTrash(id) }
        let to = folder(id)
        if Self.exists(to) { return try await restoreAsCopy(id) }
        defer { indexMoved(id) }
        do {
            try FileManager.default.createDirectory(at: palettesFolder, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: from, to: to)
            let marker = to.appendingPathComponent(Self.deletedName)
            if Self.exists(marker) { try FileManager.default.removeItem(at: marker) }
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        return id
    }

    private func restoreAsCopy(_ id: UUID) async throws -> UUID {
        let from = trashed(id)
        let source = try readDocument(in: from)
        let names = Set(await list().summaries.map(\.name))
        let name = names.contains(source.name)
            ? CopyName.make(source.name, taken: names, limit: Self.paletteNameLength.upperBound) : source.name
        let copy = PaletteDocument(id: ids.newID(), name: name, created: source.created, modified: source.modified,
                                   palette: source.palette, roles: source.roles, tokens: source.tokens,
                                   topic: source.topic, tags: source.tags, libraryOrigin: source.libraryOrigin,
                                   historyCursor: source.historyCursor)
        try add(copy)
        let fm = FileManager.default
        do {
            let history = from.appendingPathComponent(historyURL(id).lastPathComponent)
            if let data = fm.contents(atPath: history.path), let end = data.firstIndex(of: 0x0A) {
                try writeAtomically(Self.headerLine(copy.id) + data[(end + 1)...], to: historyURL(copy.id))
            }
            let origin = from.appendingPathComponent(Self.originName)
            if Self.exists(origin) { try fm.copyItem(at: origin, to: folder(copy.id).appendingPathComponent(Self.originName)) }
            try fm.removeItem(at: from)
        } catch {
            indexMoved(id)
            throw StoreError.writeFailed(error.localizedDescription)
        }
        indexMoved(id)
        return copy.id
    }

    public func deletePermanently(_ id: UUID) throws {
        guard Self.exists(trashed(id)) else { throw StoreError.notInTrash(id) }
        try removeFromTrash([trashed(id)])
    }

    /// Removes everything in Trash.
    public func emptyTrash() throws {
        let items = (try? FileManager.default.contentsOfDirectory(at: trashFolder, includingPropertiesForKeys: nil)) ?? []
        try removeFromTrash(items)
    }

    /// Removes trash entries deleted 30 or more days ago; returns their IDs, oldest deletion first. Audit 1, S35:
    /// every folder in Recently deleted counts, also one whose deleted.json cannot be read (its folder's date then
    /// stands for when it was deleted), so a damaged entry does not stay for ever.
    public func purgeExpired() throws -> [UUID] {
        let limit = Double(Self.trashDays) * Self.day
        let expired = Self.subfolders(trashFolder).compactMap { url -> (id: UUID, date: Date)? in
            guard let id = Self.paletteID(url.lastPathComponent), let date = deletedAt(url) ?? Self.modified(url),
                  now().timeIntervalSince(date) >= limit else { return nil }
            return (id, date)
        }.sorted { $0.date != $1.date ? $0.date < $1.date : $0.id.uuidString > $1.id.uuidString }
        try removeFromTrash(expired.map { trashed($0.id) })
        return expired.map(\.id)
    }

    /// A file's or folder's modification date.
    static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// Reads Collections.json first, so an unreadable file stops the removal before anything is gone.
    func removeFromTrash(_ items: [URL]) throws {
        guard !items.isEmpty else { return }
        var file = try readCollections()
        for url in items {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                throw StoreError.writeFailed(error.localizedDescription)
            }
            indexRemovedFromTrash([url.lastPathComponent])
        }
        let gone = Set(items.compactMap { Self.paletteID($0.lastPathComponent) })
        guard var f = file, f.collections.contains(where: { !gone.isDisjoint(with: $0.paletteIDs) }) else { return }
        for i in f.collections.indices { f.collections[i].paletteIDs.removeAll { gone.contains($0) } }
        file = f
        try writeCollections(f)
    }
}

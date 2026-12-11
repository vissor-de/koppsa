import Foundation
import KoppsaWallpaper

/// One step of a wallpaper's history (K5): the whole recipe after a finished gesture. `parent` is the step it was
/// made from (undo goes there); nil for the first step, or once folding dropped the parent.
public struct WallpaperHistoryRecord: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var parent: UUID?
    /// One more per record across the file.
    public var seq: Int
    public var date: Date
    public var recipe: WallpaperRecipe

    public init(id: UUID, parent: UUID?, seq: Int, date: Date, recipe: WallpaperRecipe) {
        self.id = id
        self.parent = parent
        self.seq = seq
        self.date = date
        self.recipe = recipe
    }
}

/// A wallpaper's history in memory (doc 08 5.2 for palettes, doc 10 5.3; K5): records in file order, each holding
/// a full recipe, so any step is shown without replaying. Undo goes to the parent, redo to the newest child.
public struct WallpaperHistory: Sendable, Hashable {
    /// Keeps the newest 500 records ...
    public static let limit = 500
    /// ... and folds back to 500 once it passes 550.
    public static let foldThreshold = 550

    public private(set) var records: [WallpaperHistoryRecord] = []
    private var position: [UUID: Int] = [:]
    /// The file's last line was cut off (a crash mid-append) and was ignored.
    public var ignoredLastLine = false

    public init(records: [WallpaperHistoryRecord] = []) {
        self.records = records
        reindex()
    }

    private mutating func reindex() {
        position = Dictionary(records.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    public var isEmpty: Bool { records.isEmpty }
    public var count: Int { records.count }

    public func record(_ id: UUID?) -> WallpaperHistoryRecord? { id.flatMap { position[$0] }.map { records[$0] } }

    public func contains(_ id: UUID) -> Bool { position[id] != nil }

    /// Where undo goes from `id`.
    public func parent(of id: UUID?) -> WallpaperHistoryRecord? { record(record(id)?.parent) }

    /// Where redo goes from `id`: its newest child.
    public func newestChild(of id: UUID?) -> WallpaperHistoryRecord? {
        guard let id else { return nil }
        return records.last { $0.parent == id }
    }

    /// Adds a step after `parent`; its seq is one more than the last record's.
    @discardableResult
    public mutating func append(_ recipe: WallpaperRecipe, parent: UUID?, id: UUID = UUID(), date: Date) -> WallpaperHistoryRecord {
        let record = WallpaperHistoryRecord(id: id, parent: parent.flatMap { position[$0] == nil ? nil : $0 },
                                            seq: (records.last?.seq ?? 0) + 1, date: date, recipe: recipe)
        insert(record)
        return record
    }

    /// Adds a record as it is (read from the file, or written by the store).
    mutating func insert(_ record: WallpaperHistoryRecord) {
        position[record.id] = records.count
        records.append(record)
    }

    /// Past the fold threshold: the newest `limit` records by seq, and the cursor's record; a kept record whose
    /// parent was dropped starts the history (parent nil). Nil when no fold is due.
    public func folded(keeping cursor: UUID?) -> WallpaperHistory? {
        guard records.count > Self.foldThreshold else { return nil }
        let newest = Set(records.sorted { $0.seq > $1.seq }.prefix(Self.limit).map(\.id))
        let kept = records.filter { newest.contains($0.id) || $0.id == cursor }
        let ids = Set(kept.map(\.id))
        return WallpaperHistory(records: kept.map { r in
            var r = r
            if let p = r.parent, !ids.contains(p) { r.parent = nil }
            return r
        })
    }
}

/// The history file's first line.
struct WallpaperHistoryHeader: Sendable, Hashable, Codable {
    static let currentSchema = 1
    var kind: String
    var schema: Int
    var wallpaperID: UUID
}

/// What the store knows of a history file it read or wrote, while the file keeps that size.
struct WallpaperHistoryTail: Sendable {
    var ids: Set<UUID>
    var count: Int
    /// Bytes up to the end of the last good line.
    var validLength: Int
    var fileSize: Int
    var needsNewline: Bool
}

extension WallpaperStore {
    /// `Wallpapers/<id>.history.jsonl`.
    public nonisolated func historyURL(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).history.jsonl") }

    static var lineEncoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func headerLine(_ id: UUID) throws -> Data {
        try lineEncoder.encode(WallpaperHistoryHeader(kind: "header", schema: WallpaperHistoryHeader.currentSchema,
                                                      wallpaperID: id)) + [0x0A]
    }

    static func fileSize(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int
    }

    /// Reads a history file: a missing or empty file is an empty history. A cut-off last line is ignored and marked;
    /// a damaged header or a damaged line before the last throws `unreadable`.
    static func parseHistory(_ data: Data, id: UUID) throws -> (WallpaperHistory, WallpaperHistoryTail) {
        var history = WallpaperHistory()
        guard !data.isEmpty else {
            return (history, WallpaperHistoryTail(ids: [], count: 0, validLength: 0, fileSize: 0, needsNewline: false))
        }
        var lines: [Range<Int>] = []
        var start = 0
        for (i, byte) in data.enumerated() where byte == 0x0A {
            lines.append(start..<i)
            start = i + 1
        }
        let unterminated = start < data.count
        if unterminated { lines.append(start..<data.count) }
        let decoder = JSONDecoder()
        let name = "\(id.uuidString).history.jsonl"
        guard let first = lines.first,
              let header = try? decoder.decode(WallpaperHistoryHeader.self, from: data.subdata(in: first)),
              header.kind == "header" else {
            if lines.count == 1 && unterminated {
                // The header itself was cut off: nothing was recorded yet.
                history.ignoredLastLine = true
                return (history, WallpaperHistoryTail(ids: [], count: 0, validLength: 0, fileSize: data.count,
                                                      needsNewline: false))
            }
            throw StoreError.unreadable("\(name) has no readable header.")
        }
        guard header.schema <= WallpaperHistoryHeader.currentSchema else {
            throw StoreError.newerSchema(found: header.schema)
        }
        var validLength = first.upperBound + (lines.count == 1 && unterminated ? 0 : 1)
        var needsNewline = lines.count == 1 && unterminated
        for (k, range) in lines.enumerated().dropFirst() {
            let last = k == lines.count - 1
            guard let record = try? decoder.decode(WallpaperHistoryRecord.self, from: data.subdata(in: range)),
                  !history.contains(record.id) else {
                if last {
                    history.ignoredLastLine = true
                    break
                }
                throw StoreError.unreadable("\(name) has a damaged line (\(k + 1)).")
            }
            history.insert(record)
            if last && unterminated {
                validLength = range.upperBound
                needsNewline = true
            } else {
                validLength = range.upperBound + 1
            }
        }
        let tail = WallpaperHistoryTail(ids: Set(history.records.map(\.id)), count: history.count,
                                        validLength: validLength, fileSize: data.count, needsNewline: needsNewline)
        return (history, tail)
    }

    /// The wallpaper's history: empty when it has none yet.
    public func loadHistory(_ id: UUID) throws -> WallpaperHistory {
        let url = historyURL(id)
        guard let data = FileManager.default.contents(atPath: url.path) else { return WallpaperHistory() }
        let (history, tail) = try Self.parseHistory(data, id: id)
        historyTails[id] = tail
        return history
    }

    /// Appends records (already in the editor's history) in one write and a sync; records the file holds already are
    /// skipped, so a retried save writes nothing twice. A cut-off last line is dropped first. Past 550 records the
    /// file is folded back to 500 (keeping `cursor`) and replaced atomically.
    public func appendHistory(_ incoming: [WallpaperHistoryRecord], for id: UUID, cursor: UUID?) throws {
        let url = historyURL(id)
        var tail: WallpaperHistoryTail
        if let cached = historyTails[id], cached.fileSize == Self.fileSize(url) ?? 0 {
            tail = cached
        } else {
            let data = FileManager.default.contents(atPath: url.path) ?? Data()
            tail = try Self.parseHistory(data, id: id).1
        }
        let fresh = incoming.filter { !tail.ids.contains($0.id) }
        guard !fresh.isEmpty else { return }
        historyTails[id] = nil
        let e = Self.lineEncoder
        var chunk = Data()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if tail.validLength == 0 { chunk += try Self.headerLine(id) }
            if tail.needsNewline { chunk.append(0x0A) }
            for r in fresh { chunk += try e.encode(r) + [0x0A] }
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }

        if tail.count + fresh.count > WallpaperHistory.foldThreshold {
            var history = try loadHistory(id)
            for r in fresh where !history.contains(r.id) { history.insert(r) }
            try writeHistory(history.folded(keeping: cursor) ?? history, for: id)
            return
        }
        do {
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            if tail.fileSize > tail.validLength { try handle.truncate(atOffset: UInt64(tail.validLength)) }
            try handle.seek(toOffset: UInt64(tail.validLength))
            try handle.write(contentsOf: chunk)
            try handle.synchronize()
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        let size = tail.validLength + chunk.count
        historyTails[id] = WallpaperHistoryTail(ids: tail.ids.union(fresh.map(\.id)), count: tail.count + fresh.count,
                                                validLength: size, fileSize: size, needsNewline: false)
    }

    /// Replaces the whole history file atomically (folding, a fresh start).
    func writeHistory(_ history: WallpaperHistory, for id: UUID) throws {
        let url = historyURL(id)
        var data = try Self.headerLine(id)
        do {
            for r in history.records { data += try Self.lineEncoder.encode(r) + [0x0A] }
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        try Self.writeAtomically(data, to: url, in: folder)
        historyTails[id] = WallpaperHistoryTail(ids: Set(history.records.map(\.id)), count: history.count,
                                                validLength: data.count, fileSize: data.count, needsNewline: false)
    }

    static func writeAtomically(_ data: Data, to url: URL, in folder: URL) throws {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary)
            try PaletteStore.rename(temporary, url)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw (error as? StoreError) ?? StoreError.writeFailed(error.localizedDescription)
        }
    }

    /// Opens a wallpaper with its history (K5). A wallpaper without history (saved before K5), with a cursor the
    /// history does not hold, or whose recipe differs from its cursor's step (a gesture cut off by a crash) gets a
    /// step holding its current recipe, and its file the new cursor, keeping when it was last edited. A damaged
    /// history file is kept beside it as `<id>.history.damaged.jsonl` and a new one starts.
    public func open(_ id: UUID) throws -> (entry: WallpaperEntry, history: WallpaperHistory) {
        var entry = try load(id)
        var history: WallpaperHistory
        do {
            history = try loadHistory(id)
        } catch {
            Self.log.error("Wallpaper history unreadable, starting a new one: \(String(describing: error), privacy: .public)")
            let damaged = folder.appendingPathComponent("\(id.uuidString).history.damaged.jsonl")
            try? FileManager.default.removeItem(at: damaged)
            try? FileManager.default.moveItem(at: historyURL(id), to: damaged)
            historyTails[id] = nil
            history = WallpaperHistory()
        }
        let cursor = entry.document.historyCursor
        if let r = history.record(cursor), r.recipe == entry.recipe { return (entry, history) }
        let record = history.append(entry.recipe, parent: history.contains(cursor ?? UUID()) ? cursor : nil,
                                    id: ids.newID(), date: now())
        try appendHistory([record], for: id, cursor: record.id)
        entry.document.historyCursor = record.id
        entry = try save(entry.document, appending: [], touch: false)
        return (entry, history)
    }
}

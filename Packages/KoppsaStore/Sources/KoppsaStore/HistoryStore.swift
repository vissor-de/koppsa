import Foundation
import OSLog
import KoppsaTopic

/// history.jsonl (doc 08, 5.2): a header line, then one record per line, appended, never rewritten except by folding.
struct HistoryHeader: Sendable, Hashable, Codable {
    static let currentSchema = 1
    var schema: Int
    var kind: String
    var paletteID: UUID
}

/// What the store knows about a history file it read or wrote.
struct CachedHistory: Sendable {
    var log: HistoryLog
    /// The file's size when it was read or written; the cache is used only while the size is unchanged.
    var fileSize: Int
    /// Bytes up to the end of the last good line (a cut-off last line starts here).
    var validLength: Int
    /// The last good line has no line break (written right before a crash).
    var needsNewline: Bool
    /// Where each record's line starts in the file, in `log.records` order.
    var lineOffsets: [Int]
}

extension PaletteStore {
    public static let snapshotInterval = 50
    /// History keeps at least the newest `historyLimit` operations.
    public static let historyLimit = 5_000
    /// Folding starts once the history passes this many operations, so the file is rewritten once per 500 operations.
    public static let foldThreshold = 5_500

    static var lineEncoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = encoder.dateEncodingStrategy
        return e
    }

    static func headerLine(_ paletteID: UUID) throws -> Data {
        try lineEncoder.encode(HistoryHeader(schema: HistoryHeader.currentSchema, kind: "header", paletteID: paletteID)) + [0x0A]
    }

    func historyURL(_ id: UUID) -> URL { folder(id).appendingPathComponent(Self.historyName) }

    static func fileSize(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int
    }

    // MARK: - Reading

    /// The palette's history. A missing file is an empty history. A cut-off or damaged last line is ignored and named
    /// in `ignoredLastLine`. A damaged line before it (audit 1, S19): the file is kept beside it as
    /// `history.damaged.jsonl`, named in `damagedSetAside`, and a new history starts, as wallpapers do.
    public func loadHistory(for id: UUID) throws -> HistoryLog {
        guard Self.exists(folder(id)) else { throw StoreError.notFound(id) }
        return try readHistory(id).log
    }

    func readHistory(_ id: UUID) throws -> CachedHistory {
        let url = historyURL(id)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            let empty = CachedHistory(log: HistoryLog(records: []), fileSize: 0, validLength: 0, needsNewline: false,
                                      lineOffsets: [])
            histories[id] = empty
            return empty
        }
        let parsed: CachedHistory
        do {
            parsed = try Self.parseHistory(data, paletteID: id)
        } catch StoreError.unreadable(let why) {
            // Audit 1, S19: palette.json is intact; the history is set aside so the palette opens and saves.
            Self.historyLog.error("Palette history unreadable, starting a new one: \(why, privacy: .public)")
            let damaged = folder(id).appendingPathComponent(Self.damagedHistoryName)
            try? FileManager.default.removeItem(at: damaged)
            try? FileManager.default.moveItem(at: url, to: damaged)
            var log = HistoryLog(records: [])
            log.damagedSetAside = "\(Self.historyName) was damaged. It was kept as \(Self.damagedHistoryName) and a new history starts here."
            let fresh = CachedHistory(log: log, fileSize: 0, validLength: 0, needsNewline: false, lineOffsets: [])
            histories[id] = fresh
            return fresh
        }
        histories[id] = parsed
        return parsed
    }

    static let damagedHistoryName = "history.damaged.jsonl"
    static let historyLog = Logger(subsystem: "de.vissor.koppsa", category: "palettes")

    /// The cached history while the file is unchanged, else read again.
    func currentHistory(_ id: UUID) throws -> CachedHistory {
        if let c = histories[id], c.fileSize == (Self.fileSize(historyURL(id)) ?? 0) { return c }
        return try readHistory(id)
    }

    static func parseHistory(_ data: Data, paletteID: UUID) throws -> CachedHistory {
        // Lines as byte ranges; the last one may lack its line break.
        var lines = [(range: Range<Int>, terminated: Bool)]()
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            var start = 0
            for k in 0..<bytes.count where bytes[k] == 0x0A {
                lines.append((start..<k, true))
                start = k + 1
            }
            if start < bytes.count { lines.append((start..<bytes.count, false)) }
        }
        let file = historyName
        func line(_ k: Int) -> Data { data.subdata(in: lines[k].range) }
        guard !lines.isEmpty else {
            return CachedHistory(log: HistoryLog(records: []), fileSize: data.count, validLength: 0, needsNewline: false,
                                 lineOffsets: [])
        }

        // Header.
        guard let header = try? decoder.decode(HistoryHeader.self, from: line(0)), header.kind == "header" else {
            guard lines.count == 1 else { throw StoreError.unreadable("\(file) line 1 is not a history header.") }
            var log = HistoryLog(records: [])
            log.ignoredLastLine = "\(file) line 1 is incomplete or damaged and was ignored."
            return CachedHistory(log: log, fileSize: data.count, validLength: 0, needsNewline: false, lineOffsets: [])
        }
        if header.schema > HistoryHeader.currentSchema { throw StoreError.newerSchema(found: header.schema) }
        if header.schema < 1 { throw StoreError.unsupportedSchema(found: header.schema) }
        guard header.paletteID == paletteID else {
            throw StoreError.unreadable("\(file) belongs to another palette (\(header.paletteID.uuidString)).")
        }

        // Records, decoded in parallel chunks.
        let count = lines.count - 1
        let chunk = 64
        let results = LineResults(count: count)
        DispatchQueue.concurrentPerform(iterations: (count + chunk - 1) / chunk) { c in
            let d = decoder
            for k in (c * chunk)..<min(count, (c + 1) * chunk) {
                do {
                    results.set(k, .success(try d.decode(HistoryRecord.self, from: line(k + 1))))
                } catch {
                    results.set(k, .failure(LineError(description: reason(error, file: file))))
                }
            }
        }
        var records = [HistoryRecord](), offsets = [Int]()
        records.reserveCapacity(count)
        offsets.reserveCapacity(count)
        var ignored: String?
        var validLength = data.count, needsNewline = !lines[lines.count - 1].terminated
        for (k, result) in results.values.enumerated() {
            switch result {
            case .success(let r):
                records.append(r)
                offsets.append(lines[k + 1].range.lowerBound)
            case .failure(let why):
                guard k == count - 1 else { throw StoreError.unreadable("\(file) line \(k + 2) is damaged: \(why)") }
                ignored = "\(file) line \(k + 2) is incomplete or damaged and was ignored."
                validLength = lines[k + 1].range.lowerBound
                needsNewline = false
            }
        }
        var seen = Set<UUID>()
        for r in records where !seen.insert(r.id).inserted {
            throw StoreError.unreadable("\(file) has the record \(r.id.uuidString) twice.")
        }
        // The file is written in seq order; anything else is read correctly but not used for offsets.
        let ordered = zip(records, records.dropFirst()).allSatisfy { $0.seq < $1.seq }
        var log = HistoryLog(records: records)
        log.ignoredLastLine = ignored
        return CachedHistory(log: log, fileSize: data.count, validLength: validLength, needsNewline: needsNewline,
                             lineOffsets: ordered ? offsets : [])
    }

    final class LineResults: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [Result<HistoryRecord, LineError>?]
        init(count: Int) { storage = Array(repeating: nil, count: count) }
        func set(_ k: Int, _ r: Result<HistoryRecord, LineError>) { lock.withLock { storage[k] = r } }
        // Safe: every index is set before values is read.
        var values: [Result<HistoryRecord, LineError>] { lock.withLock { storage.map { $0! } } }
    }

    struct LineError: Error, CustomStringConvertible {
        let description: String
    }

    // MARK: - Writing

    /// Appends records with one write and a sync. The store sets each record's seq (one more than the last in the
    /// file) and truncates dates to whole seconds; a new history starts with a snapshot of `start`, and a record with
    /// no parent hangs from it. A snapshot is added after every 50th non-snapshot record. Past 5,500 non-snapshot
    /// records the file is folded back to the newest 5,000 and replaced atomically. Returns the records as written, snapshots included.
    @discardableResult
    public func appendHistory(_ incoming: [HistoryRecord], for id: UUID, start: HistoryState? = nil,
                              naming: Naming) throws -> [HistoryRecord] {
        guard Self.exists(folder(id)) else { throw StoreError.notFound(id) }
        guard !incoming.isEmpty else { return [] }
        var cached = try currentHistory(id)
        // Take the log out of the cache so appending does not copy it.
        histories[id] = nil
        var log = cached.log
        let oldCount = log.records.count
        cached.log = HistoryLog(records: [])
        log.ignoredLastLine = nil
        var written = [HistoryRecord]()
        var since = Self.recordsSinceSnapshot(log)

        for r in incoming {
            guard log.position[r.id] == nil else { throw StoreError.duplicateHistoryRecord(r.id) }
            let date = Self.wholeSeconds(r.date)
            var parent = r.parent
            if log.records.isEmpty && !r.change.isSnapshot {
                guard let start else { throw StoreError.historyStartMissing }
                written.append(log.append(.snapshot(start), parent: nil, id: ids.newID(), date: date))
                since = 0
                if parent == nil { parent = log.records[0].id }
            }
            if let p = parent {
                guard log.position[p] != nil else { throw StoreError.unknownHistoryRecord(p) }
            } else if !r.change.isSnapshot {
                throw StoreError.historyStartMissing
            }
            let record = log.append(r.change, parent: parent, id: r.id, date: date)
            written.append(record)
            if record.change.isSnapshot {
                since = 0
                continue
            }
            since += 1
            if since == Self.snapshotInterval {
                let state = try log.state(at: record.id, naming: naming)
                written.append(log.append(.snapshot(state), parent: record.id, id: ids.newID(), date: date))
                since = 0
            }
        }

        let url = historyURL(id)
        let e = Self.lineEncoder
        let newLines = try written.map { try e.encode($0) + [0x0A] }

        if log.plainCount > Self.foldThreshold {
            let (folded, inserted, firstKept) = try Self.fold(log, naming: naming)
            var data = try Self.headerLine(id)
            var offsets = [Int]()
            // The kept records are the tail of the file: copy their bytes, write only the inserted snapshots.
            if let k = firstKept, k < oldCount, cached.lineOffsets.count == oldCount, cached.validLength > 0,
               folded.records.count == inserted.count + log.records.count - k,
               let file = FileManager.default.contents(atPath: url.path), file.count >= cached.validLength {
                for r in inserted {
                    offsets.append(data.count)
                    data += try e.encode(r) + [0x0A]
                }
                let shift = data.count - cached.lineOffsets[k]
                offsets += cached.lineOffsets[k...].map { $0 + shift }
                data += file[cached.lineOffsets[k]..<cached.validLength]
                if cached.needsNewline { data.append(0x0A) }
                offsets += Self.offsets(from: data.count, newLines)
                for line in newLines { data += line }
            } else {
                data = try Self.fileData(folded, paletteID: id)
                offsets = Self.lineStarts(data)
            }
            try writeAtomically(data, to: url)
            histories[id] = CachedHistory(log: folded, fileSize: data.count, validLength: data.count, needsNewline: false,
                                          lineOffsets: offsets)
            return written
        }

        if cached.validLength == 0 {
            var data = try Self.headerLine(id)
            let start = data.count
            for line in newLines { data += line }
            try writeAtomically(data, to: url)
            histories[id] = CachedHistory(log: log, fileSize: data.count, validLength: data.count, needsNewline: false,
                                          lineOffsets: Self.offsets(from: start, newLines))
            return written
        }
        var chunk = Data()
        if cached.needsNewline { chunk.append(0x0A) }
        let first = cached.validLength + chunk.count
        for line in newLines { chunk += line }
        do {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            if cached.fileSize > cached.validLength { try handle.truncate(atOffset: UInt64(cached.validLength)) }
            try handle.seek(toOffset: UInt64(cached.validLength))
            try handle.write(contentsOf: chunk)
            try handle.synchronize()
        } catch {
            histories[id] = nil
            throw StoreError.writeFailed(error.localizedDescription)
        }
        noteWrite(Self.historyName)
        let size = cached.validLength + chunk.count
        let offsets = cached.lineOffsets.count == oldCount
            ? cached.lineOffsets + Self.offsets(from: first, newLines) : []
        histories[id] = CachedHistory(log: log, fileSize: size, validLength: size, needsNewline: false, lineOffsets: offsets)
        return written
    }

    /// The start of every complete line after the header.
    static func lineStarts(_ data: Data) -> [Int] {
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            var starts = [Int](), start: Int?
            for k in 0..<bytes.count where bytes[k] == 0x0A {
                if let s = start { starts.append(s) }
                start = k + 1
            }
            return starts
        }
    }

    static func offsets(from start: Int, _ lines: [Data]) -> [Int] {
        var out = [Int](), at = start
        for line in lines {
            out.append(at)
            at += line.count
        }
        return out
    }

    /// Non-snapshot records after the last snapshot, by seq.
    static func recordsSinceSnapshot(_ log: HistoryLog) -> Int {
        var n = 0
        for r in log.records.reversed() {
            if r.change.isSnapshot { break }
            n += 1
        }
        return n
    }

    static func fileData(_ log: HistoryLog, paletteID: UUID) throws -> Data {
        var data = try headerLine(paletteID)
        let e = lineEncoder
        for r in log.records {
            data += try e.encode(r)
            data.append(0x0A)
        }
        return data
    }

    /// Keeps the newest 5,000 non-snapshot records by seq (and the snapshots written after them). A kept record whose
    /// parent is dropped gets a snapshot of that parent's state in its place, under the same ID and seq. Also returns
    /// the inserted snapshots and the index (in `log.records`) of the first kept record.
    static func fold(_ log: HistoryLog, naming: Naming) throws -> (log: HistoryLog, inserted: [HistoryRecord], firstKept: Int?) {
        var drop = log.plainCount - historyLimit
        guard drop > 0 else { return (log, [], 0) }
        // The first kept record: the one after the `drop` oldest non-snapshot records. Everything kept has a seq at
        // least as high, so a record is kept when it (or, for an attached snapshot, its parent) is at or after it.
        var k = 0
        while k < log.records.count {
            if !log.records[k].change.isSnapshot {
                if drop == 0 { break }
                drop -= 1
            }
            k += 1
        }
        let firstSeq = log.records[k].seq
        func kept(_ id: UUID) -> Bool {
            guard let i = log.position[id] else { return false }
            let r = log.records[i]
            return !r.change.isSnapshot && r.seq >= firstSeq
        }
        var keptRecords = [HistoryRecord](), added = [HistoryRecord](), inserted = Set<UUID>()
        keptRecords.reserveCapacity(log.records.count - k)
        for r in log.records[k...] {
            if r.change.isSnapshot {
                if let p = r.parent, kept(p) { keptRecords.append(r) }
                continue
            }
            if let p = r.parent, !kept(p), !inserted.contains(p), let dropped = log.record(p) {
                let state = try log.state(at: p, naming: naming)
                added.append(HistoryRecord(id: p, parent: nil, seq: dropped.seq, date: dropped.date, change: .snapshot(state)))
                inserted.insert(p)
            }
            keptRecords.append(r)
        }
        added.sort { $0.seq < $1.seq }
        return (HistoryLog(sorted: added + keptRecords), added, k)
    }

    /// Copies history.jsonl to another palette, with that palette's ID in the header.
    func copyHistory(from source: UUID, to target: UUID) throws {
        guard let data = FileManager.default.contents(atPath: historyURL(source).path) else { return }
        guard let end = data.firstIndex(of: 0x0A) else { return }
        try writeAtomically(Self.headerLine(target) + data[(end + 1)...], to: historyURL(target))
    }
}

/// A change to record, as the app knows it: the store assigns its ID, seq and date.
public struct HistoryChangeInput: Sendable, Hashable, Codable {
    public var change: HistoryChange
    /// The record it follows. nil: the previous change of the same batch; for the first change, the palette's
    /// saved `historyCursor` (else the newest record, else the start of a new history).
    public var parent: UUID?

    public init(change: HistoryChange, parent: UUID? = nil) {
        self.change = change
        self.parent = parent
    }
}

extension PaletteStore {
    /// Appends changes in order with one write (see `appendHistory(_:for:start:naming:)`). A new history starts from
    /// the saved palette.json. Returns the records written for the changes, in order, without inserted snapshots.
    @discardableResult
    public func appendHistory(changes: [HistoryChangeInput], for id: UUID, naming: Naming) throws -> [HistoryRecord] {
        guard Self.exists(folder(id)) else { throw StoreError.notFound(id) }
        guard !changes.isEmpty else { return [] }
        let doc = try load(id)
        // Resolved in its own scope so no copy of the cached log is alive while appending.
        let (after, known): (UUID?, Set<UUID>) = try {
            let log = try currentHistory(id).log
            let wanted = Set(changes.compactMap(\.parent)).filter { log.position[$0] != nil }
            if let c = doc.historyCursor, log.position[c] != nil { return (c, wanted) }
            return (log.records.last { !$0.isAttachedSnapshot }?.id, wanted)
        }()
        let date = clock.now()
        var parent = after
        var records = [HistoryRecord]()
        for input in changes {
            // Audit 1, S19: a parent from a history that was set aside (damaged) is not in the new one: the change
            // follows the newest record instead, so saving goes on.
            let given = input.parent.flatMap { p in known.contains(p) || records.contains { $0.id == p } ? p : nil }
            let r = HistoryRecord(id: ids.newID(), parent: given ?? parent, seq: 0, date: date, change: input.change)
            records.append(r)
            parent = r.id
        }
        let start = HistoryState(palette: doc.palette, roles: doc.roles, tokens: doc.tokens)
        let written = try appendHistory(records, for: id, start: start, naming: naming)
        let mine = Set(records.map(\.id))
        return written.filter { mine.contains($0.id) }
    }
}

import Foundation

/// Audit 6, S30: what the delete dialog says goes with a palette, without decoding its history's states.
public struct HistoryCounts: Sendable, Hashable {
    /// Records that are not snapshots.
    public let changes: Int
    /// Branches besides the main one.
    public let branches: Int

    public init(changes: Int, branches: Int) {
        self.changes = changes
        self.branches = branches
    }

    static let none = HistoryCounts(changes: 0, branches: 0)

    init(_ log: HistoryLog) {
        self.init(changes: log.plainCount, branches: max(0, log.branches.count - 1))
    }
}

extension PaletteStore {
    /// Changes and branches of a palette's history, as `loadHistory` would count them. A history already read is
    /// counted as it is; otherwise each line's ID, parent and kind of change are read and nothing else: from the
    /// line's bytes where it has the layout the store writes, else by decoding those three fields. A history that
    /// cannot be read counts nothing (and, unlike opening the palette, is not set aside).
    public func historyCounts(for id: UUID) throws -> HistoryCounts {
        guard Self.exists(folder(id)) else { throw StoreError.notFound(id) }
        if let c = histories[id], c.fileSize == (Self.fileSize(historyURL(id)) ?? 0) { return HistoryCounts(c.log) }
        guard let data = FileManager.default.contents(atPath: historyURL(id).path) else { return .none }
        return Self.countHistory(data, paletteID: id)
    }

    /// One record's ID, parent and whether it is a snapshot.
    struct RecordOutline: Decodable {
        let id: UUID
        let parent: UUID?
        let change: Kind

        init(id: UUID, parent: UUID?, snapshot: Bool) {
            self.id = id
            self.parent = parent
            change = Kind(isSnapshot: snapshot)
        }

        struct Kind: Decodable {
            let isSnapshot: Bool

            init(isSnapshot: Bool) { self.isSnapshot = isSnapshot }

            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: AnyKey.self)
                guard let key = c.allKeys.first else {
                    throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "No change"))
                }
                isSnapshot = key.stringValue == "snapshot"
            }
        }

        struct AnyKey: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
    }

    /// A line as the store writes it (sorted keys, no spaces): `{"change":{"<kind>":…},"date":"…","id":"<uuid>",`
    /// then `"parent":"<uuid>",` unless it is the first record, then `"seq":<n>}`. Nil for any other layout.
    static func scan(_ data: Data, _ range: Range<Int>) -> RecordOutline? {
        data.withUnsafeBytes { raw -> RecordOutline? in
            let b = raw.bindMemory(to: UInt8.self)
            func has(_ text: StaticString, at i: Int) -> Bool {
                let n = text.utf8CodeUnitCount
                guard i >= range.lowerBound, i + n <= range.upperBound else { return false }
                let t = text.utf8Start
                for k in 0..<n where b[i + k] != t[k] { return false }
                return true
            }
            func uuid(at i: Int) -> UUID? {
                guard i + 37 <= range.upperBound, b[i + 36] == 0x22 else { return nil }
                return UUID(uuidString: String(decoding: UnsafeBufferPointer(rebasing: b[i..<(i + 36)]), as: UTF8.self))
            }
            guard has("{\"change\":{\"", at: range.lowerBound), range.count > 2, b[range.upperBound - 1] == 0x7D
            else { return nil }
            // `,"seq":<digits>}` at the end.
            var k = range.upperBound - 2
            while k > range.lowerBound, (0x30...0x39).contains(b[k]) { k -= 1 }
            guard k < range.upperBound - 2, has(",\"seq\":", at: k - 6) else { return nil }
            let seqAt = k - 6
            // `,"parent":"<uuid>"` right before it, or nothing.
            var end = seqAt
            var parent: UUID?
            if has(",\"parent\":\"", at: seqAt - 48) {
                guard let p = uuid(at: seqAt - 37) else { return nil }
                parent = p
                end = seqAt - 48
            }
            // `,"id":"<uuid>"` right before that.
            guard has(",\"id\":\"", at: end - 44), let id = uuid(at: end - 37) else { return nil }
            return RecordOutline(id: id, parent: parent, snapshot: has("{\"change\":{\"snapshot\":", at: range.lowerBound))
        }
    }

    static func countHistory(_ data: Data, paletteID: UUID) -> HistoryCounts {
        var lines = [Range<Int>]()
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            var start = 0
            for k in 0..<bytes.count where bytes[k] == 0x0A {
                lines.append(start..<k)
                start = k + 1
            }
            if start < bytes.count { lines.append(start..<bytes.count) }
        }
        let d = decoder
        guard let first = lines.first,
              let header = try? d.decode(HistoryHeader.self, from: data.subdata(in: first)), header.kind == "header",
              (1...HistoryHeader.currentSchema).contains(header.schema), header.paletteID == paletteID else {
            return .none
        }
        var outlines = [RecordOutline]()
        outlines.reserveCapacity(lines.count - 1)
        for (k, range) in lines.enumerated().dropFirst() {
            if let o = scan(data, range) {
                outlines.append(o)
                continue
            }
            guard let o = try? d.decode(RecordOutline.self, from: data.subdata(in: range)) else {
                // A cut-off last line is ignored; a damaged line before it makes the history unreadable.
                if k == lines.count - 1 { break }
                return .none
            }
            outlines.append(o)
        }
        var ids = Set<UUID>(), parents = Set<UUID>()
        var nodes = [UUID]()
        var changes = 0
        for o in outlines {
            guard ids.insert(o.id).inserted else { return .none }
            if !o.change.isSnapshot { changes += 1 }
            // Snapshots written after a record are not part of the tree.
            if o.change.isSnapshot && o.parent != nil { continue }
            nodes.append(o.id)
            if let p = o.parent { parents.insert(p) }
        }
        let heads = nodes.filter { !parents.contains($0) }.count
        return HistoryCounts(changes: changes, branches: max(0, heads - 1))
    }
}

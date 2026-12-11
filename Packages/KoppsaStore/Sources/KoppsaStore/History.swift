import Foundation
import KoppsaEngine
import KoppsaTopic
import KoppsaTokens

/// The full state a history record stands for.
public struct HistoryState: Sendable, Hashable, Codable {
    public let palette: Palette
    public let roles: RoleMap
    public let tokens: TokenSystem

    public init(palette: Palette, roles: RoleMap, tokens: TokenSystem) {
        self.palette = palette
        self.roles = roles
        self.tokens = tokens
    }
}

/// One change in history.jsonl.
public enum HistoryChange: Sendable, Hashable, Codable {
    /// A replayable engine operation, with its seed and parameters.
    case palette(OperationKind)
    /// An operation the engine records by result (extract, restore): the palette it produced.
    case result(Palette)
    case roles(RoleMap)
    case tokens(TokenEdit)
    /// The whole state: at the start, after every 50th record, and in place of a folded-away parent.
    case snapshot(HistoryState)

    public var isSnapshot: Bool {
        if case .snapshot = self { return true }
        return false
    }
}

public struct HistoryRecord: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let parent: UUID?
    /// Increases by 1 per record across the whole file.
    public let seq: Int
    public let date: Date
    public let change: HistoryChange

    public init(id: UUID, parent: UUID?, seq: Int, date: Date, change: HistoryChange) {
        self.id = id
        self.parent = parent
        self.seq = seq
        self.date = date
        self.change = change
    }

    /// A snapshot written after a record (its parent), not a node of the tree itself.
    var isAttachedSnapshot: Bool { change.isSnapshot && parent != nil }
}

/// One line of history per head, as the engine's branches: the timeline from the root to the head.
public struct HistoryBranch: Sendable, Hashable, Codable {
    public let head: UUID
    /// Record IDs from the root to the head.
    public let timeline: [UUID]
    /// Records on the timeline that are not snapshots.
    public let changes: Int
}

/// The records of one palette's history (doc 02, 14; doc 08, 5.2), in seq order. Snapshots written after a record
/// (parent set) are storage only: they are never children or heads, but replay starts from them.
public struct HistoryLog: Sendable, Hashable, Codable {
    public private(set) var records: [HistoryRecord]
    /// Set by loadHistory when the last line was cut off or damaged (a crash mid-append) and was ignored.
    public internal(set) var ignoredLastLine: String?
    /// Audit 1, S19: set by loadHistory when a damaged line before the last made the file unreadable: it was kept
    /// as `history.damaged.jsonl` and a new history starts from palette.json. Said once, when the palette opens.
    public internal(set) var damagedSetAside: String?

    /// Records that are not snapshots.
    public private(set) var plainCount = 0
    var position: [UUID: Int] = [:]
    var kids: [UUID: [Int]] = [:]
    /// Parent record ID to the index of the snapshot written after it.
    var attached: [UUID: Int] = [:]

    enum CodingKeys: String, CodingKey { case records, ignoredLastLine }

    public init(records: [HistoryRecord]) {
        self.init(sorted: records.sorted { $0.seq < $1.seq })
    }

    /// Records already in seq order.
    init(sorted records: [HistoryRecord]) {
        self.records = records
        plainCount = records.lazy.filter { !$0.change.isSnapshot }.count
        reindex()
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(records: try c.decode([HistoryRecord].self, forKey: .records))
        ignoredLastLine = try c.decodeIfPresent(String.self, forKey: .ignoredLastLine)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(records, forKey: .records)
        try c.encodeIfPresent(ignoredLastLine, forKey: .ignoredLastLine)
    }

    mutating func reindex() {
        position = Dictionary(minimumCapacity: records.count)
        kids = Dictionary(minimumCapacity: records.count)
        attached = [:]
        for i in records.indices { index(i) }
    }

    mutating func index(_ i: Int) {
        let r = records[i]
        position[r.id] = i
        guard let p = r.parent else { return }
        if r.isAttachedSnapshot { attached[p] = i } else { kids[p, default: []].append(i) }
    }

    public var lastSeq: Int { records.last?.seq ?? 0 }

    /// Adds a record with the next seq.
    @discardableResult
    public mutating func append(_ change: HistoryChange, parent: UUID?, id: UUID, date: Date) -> HistoryRecord {
        let r = HistoryRecord(id: id, parent: parent, seq: lastSeq + 1, date: date, change: change)
        insert(r)
        return r
    }

    /// Adds a record as it is (its seq must be the highest).
    mutating func insert(_ r: HistoryRecord) {
        records.append(r)
        if !r.change.isSnapshot { plainCount += 1 }
        index(records.count - 1)
    }

    public func record(_ id: UUID) -> HistoryRecord? { position[id].map { records[$0] } }

    /// Child records in seq order, without attached snapshots.
    public func children(of id: UUID) -> [HistoryRecord] { (kids[id] ?? []).map { records[$0] } }

    /// Record IDs from the root to `id`.
    public func path(to id: UUID) -> [UUID] {
        var out = [UUID](), cur: UUID? = id
        while let c = cur, let i = position[c] {
            out.append(c)
            cur = records[i].parent
        }
        return out.reversed()
    }

    /// Records without children, in seq order (attached snapshots are never heads).
    public var heads: [HistoryRecord] {
        records.filter { !$0.isAttachedSnapshot && (kids[$0.id] ?? []).isEmpty }
    }

    /// One branch per head. At every fork the older child comes first, so the main line (the original continuation)
    /// is first, as in the engine's history.
    public var branches: [HistoryBranch] {
        let paths = heads.map { (head: $0.id, path: path(to: $0.id)) }
        // Safe: paths only hold ids from records.
        let seqs = paths.map { $0.path.map { records[position[$0]!].seq } }
        let order = paths.indices.sorted { seqs[$0].lexicographicallyPrecedes(seqs[$1]) }
        return order.map { i in
            HistoryBranch(head: paths[i].head, timeline: paths[i].path,
                          changes: paths[i].path.filter { !records[position[$0]!].change.isSnapshot }.count)
        }
    }

    // MARK: - States

    /// One change applied to a state. Palette, result and roles changes rebuild the tokens (doc 05, 4.2).
    public static func applying(_ change: HistoryChange, to state: HistoryState, naming: Naming) throws -> HistoryState {
        var palette = state.palette, roles = state.roles
        switch change {
        case .snapshot(let s):
            return s
        case .tokens(let edit):
            return HistoryState(palette: palette, roles: roles, tokens: try state.tokens.applying(edit))
        case .palette(let kind):
            palette = try Operations.apply(kind, to: palette)
        case .result(let p):
            palette = p
        case .roles(let r):
            roles = r
        }
        let tokens = TokenSystem.rebuild(from: state.tokens, palette: palette, roles: roles, naming: naming)
        return HistoryState(palette: palette, roles: roles, tokens: tokens)
    }

    /// The state at a record: walk up to the nearest snapshot (a snapshot record, or one written after an
    /// ancestor), then replay forward.
    public func state(at id: UUID, naming: Naming) throws -> HistoryState {
        var memo = [UUID: HistoryState]()
        return try state(at: id, naming: naming, memo: &memo)
    }

    func state(at id: UUID, naming: Naming, memo: inout [UUID: HistoryState]) throws -> HistoryState {
        var chain = [Int](), cur: UUID? = id
        var base: HistoryState?
        while let c = cur {
            if let known = memo[c] { base = known; break }
            guard let i = position[c] else { throw StoreError.unknownHistoryRecord(c) }
            let r = records[i]
            if case .snapshot(let s) = r.change { base = s; break }
            if let a = attached[c], case .snapshot(let s) = records[a].change { base = s; break }
            chain.append(i)
            cur = r.parent
        }
        guard var state = base else { throw StoreError.unreadable("The history has no snapshot before this record.") }
        for i in chain.reversed() {
            state = try Self.applying(records[i].change, to: state, naming: naming)
            memo[records[i].id] = state
        }
        memo[id] = state
        return state
    }

    // Audit 6, S1: every state at once is no longer computed; HistoryStates keeps checkpoints and recent states.
}

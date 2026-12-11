import Foundation
import KoppsaEngine
import KoppsaTokens
import KoppsaTopic

/// Audit 6, S1: the states of one palette's history without replaying all of it.
///
/// A record's state is its snapshot (the first record, or a snapshot written after it), else its parent's state with
/// its change applied. Every record whose distance from its nearest snapshot is a multiple of `checkpointEvery` keeps
/// its state as a checkpoint, so any state is at most `checkpointEvery - 1` changes from one. The `recentLimit` states
/// used last are kept as well; anything else is replayed when asked for and not kept. Checkpoints are built when the
/// history loads and are never written to the file.
///
/// A value type: the app updates a copy off the main actor and hands the finished copy back.
public struct HistoryStates: Sendable {
    public static let checkpointEvery = 64
    public static let recentLimit = 32

    /// The history these states are for.
    public private(set) var log: HistoryLog
    let naming: Naming
    /// Changes since the record's nearest snapshot, by record ID (attached snapshots have none).
    var depth: [UUID: Int] = [:]
    /// States of the records at a depth that is a non-zero multiple of `checkpointEvery`.
    public private(set) var checkpoints: [UUID: HistoryState] = [:]
    /// States used last, oldest first in `recentOrder`.
    public private(set) var recent: [UUID: HistoryState] = [:]
    var recentOrder: [UUID] = []

    /// Indexes the history and builds its checkpoints.
    public init(log: HistoryLog, naming: Naming) throws {
        self.log = log
        self.naming = naming
        depth.reserveCapacity(log.records.count)
        for i in log.records.indices { try index(i) }
    }

    /// The history moved on to `newer`. When it only appended records (a save), the new records are indexed and
    /// their states derived from their parents'; otherwise (a fold, another palette) the states start again, keeping
    /// the recent states of records that are still there.
    public mutating func update(to newer: HistoryLog) throws {
        if Self.extends(newer, log) {
            let start = log.records.count
            log = newer
            for i in start..<newer.records.count {
                try index(i)
                let r = newer.records[i]
                if r.isAttachedSnapshot, let p = r.parent {
                    // The parent's state is now its snapshot.
                    forget(p)
                } else if !r.change.isSnapshot {
                    remember(r.id, try state(at: r.id))
                }
            }
            return
        }
        // Safe: every ID in recentOrder has a recent state.
        let kept = recentOrder.compactMap { id in newer.record(id).map { _ in (id, recent[id]!) } }
        self = try HistoryStates(log: newer, naming: naming)
        for (id, s) in kept { remember(id, s) }
    }

    /// `newer` is `older` with records appended.
    public static func extends(_ newer: HistoryLog, _ older: HistoryLog) -> Bool {
        let n = older.records.count
        guard newer.records.count >= n else { return false }
        guard n > 0 else { return true }
        return newer.records[0].id == older.records[0].id && newer.records[n - 1].id == older.records[n - 1].id
            && newer.records[n - 1].seq == older.records[n - 1].seq
    }

    // MARK: Reading

    /// The state at a record when it needs no replay: a snapshot, a checkpoint or a recent state.
    public func cached(_ id: UUID) -> HistoryState? {
        if let s = recent[id] ?? checkpoints[id] { return s }
        return base(id)
    }

    /// The state at a record, replayed from the nearest checkpoint, snapshot or recent state, and kept as recent.
    public mutating func state(at id: UUID) throws -> HistoryState {
        if let s = recent[id] {
            touch(id)
            return s
        }
        let s = try replay(to: id)
        if log.record(id).map({ !$0.isAttachedSnapshot }) == true { remember(id, s) }
        return s
    }

    /// How many changes `replay(to:)` applies for a record.
    func replayLength(to id: UUID) throws -> Int {
        var n = 0, cur: UUID? = id
        while let c = cur {
            if cached(c) != nil { return n }
            guard let r = log.record(c) else { throw StoreError.unknownHistoryRecord(c) }
            n += 1
            cur = r.parent
        }
        throw StoreError.unreadable("The history has no snapshot before this record.")
    }

    /// The state at a record without keeping it.
    public func replay(to id: UUID) throws -> HistoryState {
        var chain = [HistoryRecord](), cur: UUID? = id
        var start: HistoryState?
        while let c = cur {
            if let s = cached(c) { start = s; break }
            guard let r = log.record(c) else { throw StoreError.unknownHistoryRecord(c) }
            chain.append(r)
            cur = r.parent
        }
        guard var state = start else { throw StoreError.unreadable("The history has no snapshot before this record.") }
        for r in chain.reversed() { state = try HistoryLog.applying(r.change, to: state, naming: naming) }
        return state
    }

    /// Calls `body` with the state of each record in `ids` (in the order given) and its parent's state, replaying a
    /// line once rather than once per record. Keeps nothing.
    public func visit(_ ids: [UUID], _ body: (HistoryRecord, HistoryState, HistoryState?) throws -> Void) throws {
        var near = [UUID: HistoryState]()
        for id in ids {
            guard let r = log.record(id) else { throw StoreError.unknownHistoryRecord(id) }
            let before = try r.parent.map { p in try near[p] ?? replay(to: p) }
            let after: HistoryState
            if let s = cached(id) {
                after = s
            } else if let b = before {
                after = try HistoryLog.applying(r.change, to: b, naming: naming)
            } else {
                after = try replay(to: id)
            }
            if near.count >= 128 { near.removeAll(keepingCapacity: true) }
            if let p = r.parent, let b = before { near[p] = b }
            near[id] = after
            try body(r, after, before)
        }
    }

    /// Calls `body` with the palette and roles of each record in `ids` (in the order given) and its parent's,
    /// replaying palettes and roles only: they never depend on the tokens, so they are the states' own, without the
    /// token rebuild each change costs. Keeps nothing.
    public func visitLooks(_ ids: [UUID], _ body: (HistoryRecord, HistoryLook, HistoryLook?) throws -> Void) throws {
        var near = [UUID: HistoryLook]()
        func look(_ id: UUID) throws -> HistoryLook {
            var chain = [HistoryRecord](), cur: UUID? = id
            var start: HistoryLook?
            while let c = cur {
                if let l = near[c] ?? cached(c).map(HistoryLook.init) { start = l; break }
                guard let r = log.record(c) else { throw StoreError.unknownHistoryRecord(c) }
                chain.append(r)
                cur = r.parent
            }
            guard var l = start else { throw StoreError.unreadable("The history has no snapshot before this record.") }
            for r in chain.reversed() { l = try l.applying(r.change) }
            return l
        }
        for id in ids {
            guard let r = log.record(id) else { throw StoreError.unknownHistoryRecord(id) }
            let before = try r.parent.map(look)
            let after: HistoryLook
            if let s = cached(id) {
                after = HistoryLook(s)
            } else if let b = before {
                after = try b.applying(r.change)
            } else {
                after = try look(id)
            }
            if near.count >= 4096 { near.removeAll(keepingCapacity: true) }
            if let p = r.parent, let b = before { near[p] = b }
            near[id] = after
            try body(r, after, before)
        }
    }

    // MARK: Building

    /// The record's own snapshot: the first record's, or one written after it.
    func base(_ id: UUID) -> HistoryState? {
        guard let i = log.position[id] else { return nil }
        if case .snapshot(let s) = log.records[i].change { return s }
        if let a = log.attached[id], case .snapshot(let s) = log.records[a].change { return s }
        return nil
    }

    private mutating func index(_ i: Int) throws {
        let r = log.records[i]
        if r.isAttachedSnapshot {
            if let p = r.parent { depth[p] = 0 }
            return
        }
        if r.change.isSnapshot || log.attached[r.id] != nil {
            depth[r.id] = 0
            return
        }
        guard let p = r.parent, let d = depth[p] else { throw StoreError.unknownHistoryRecord(r.parent ?? r.id) }
        depth[r.id] = d + 1
        if (d + 1) % Self.checkpointEvery == 0 { checkpoints[r.id] = try replay(to: r.id) }
    }

    /// Keeps a state worked out elsewhere (a visit) as the newest recent state.
    public mutating func keep(_ id: UUID, _ s: HistoryState) {
        guard log.record(id).map({ !$0.isAttachedSnapshot }) == true else { return }
        remember(id, s)
    }

    private mutating func remember(_ id: UUID, _ s: HistoryState) {
        if recent[id] == nil, recent.count >= Self.recentLimit, let oldest = recentOrder.first {
            recentOrder.removeFirst()
            recent[oldest] = nil
        }
        recent[id] = s
        touch(id)
    }

    private mutating func touch(_ id: UUID) {
        if let i = recentOrder.lastIndex(of: id) { recentOrder.remove(at: i) }
        recentOrder.append(id)
    }

    private mutating func forget(_ id: UUID) {
        recent[id] = nil
        if let i = recentOrder.lastIndex(of: id) { recentOrder.remove(at: i) }
    }

    /// Changes from the record's nearest snapshot (for tests and measurements).
    public func distance(_ id: UUID) -> Int? { depth[id] }
}

/// A state's palette and roles, without its tokens.
public struct HistoryLook: Sendable, Hashable {
    public let palette: Palette
    public let roles: RoleMap

    public init(palette: Palette, roles: RoleMap) {
        self.palette = palette
        self.roles = roles
    }

    public init(_ s: HistoryState) { self.init(palette: s.palette, roles: s.roles) }

    /// One change applied, as `HistoryLog.applying` applies it to a state's palette and roles.
    public func applying(_ change: HistoryChange) throws -> HistoryLook {
        switch change {
        case .snapshot(let s): HistoryLook(s)
        case .tokens: self
        case .palette(let kind): HistoryLook(palette: try Operations.apply(kind, to: palette), roles: roles)
        case .result(let p): HistoryLook(palette: p, roles: roles)
        case .roles(let r): HistoryLook(palette: palette, roles: r)
        }
    }
}

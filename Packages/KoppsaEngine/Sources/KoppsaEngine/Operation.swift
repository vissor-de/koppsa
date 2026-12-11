import Foundation
import KoppsaColor

/// One recorded change to a palette (doc 02, 14).
public enum OperationKind: Sendable, Hashable, Codable {
    /// Recorded, never replayed (it needs the image); replay returns the stored `after`.
    case extract(imageID: UUID, count: Int, seed: UInt64)
    case shuffleTone(toneID: UUID, strength: Double, seed: UInt64)
    case shufflePalette(mode: ShuffleMode, strength: Double, seed: UInt64)
    case setDials(DialState)
    /// `distance` nil is the default (`Palette.splitDistance`), and is not written, so older lines read unchanged.
    case split(toneID: UUID, mode: SplitMode, distance: Double? = nil)
    case merge(UUID, UUID)
    case remove(toneID: UUID)
    case addSuggestion(Suggestion)
    /// Picking an alternative, a fine edit, or a colour picked from the screen.
    case setColor(toneID: UUID, color: OKLCH)
    case setLock(toneID: UUID, locked: Bool)
    case reorder([UUID])
    case rename(String)
    /// A jump back to a past state; replay returns the stored `after`.
    case restore(nodeID: UUID)

    /// False for extract and restore, whose result cannot be rebuilt from `before`.
    public var isReplayable: Bool {
        switch self {
        case .extract, .restore: false
        default: true
        }
    }
}

public enum OperationError: Error, Equatable, Sendable, Hashable, Codable {
    /// extract and restore cannot be applied from a palette alone.
    case notReplayable
    /// A shuffle found no candidate; such an operation is never recorded.
    case noChange
    /// No history node with that ID.
    case unknownNode
    /// A replayable operation must go through `History.record`, which computes its result.
    case useRecord
}

public struct Operation: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let kind: OperationKind
    public let date: Date
    public let before: Palette
    public let after: Palette

    public init(id: UUID = UUID(), kind: OperationKind, date: Date, before: Palette, after: Palette) {
        self.id = id
        self.kind = kind
        self.date = date
        self.before = before
        self.after = after
    }
}

public enum Operations {
    /// Applies the operation with the existing engine functions. Throws `OperationError.notReplayable` for
    /// extract and restore, `OperationError.noChange` when a shuffle finds no candidate, and `EditError` /
    /// `ModelError` from the edits.
    public static func apply(_ kind: OperationKind, to palette: Palette) throws -> Palette {
        switch kind {
        case .extract, .restore:
            throw OperationError.notReplayable

        case let .shuffleTone(toneID, strength, seed):
            guard palette.tones.contains(where: { $0.id == toneID }) else { throw EditError.unknownTone }
            return try changed(Shuffle.tone(toneID, in: palette, strength: strength, seed: seed))

        case let .shufflePalette(mode, strength, seed):
            return try changed(Shuffle.palette(palette, mode: mode, strength: strength, seed: seed))

        case .setDials(let dials):
            var copy = palette
            copy.dials = dials
            return copy

        case let .split(toneID, mode, distance):
            return try palette.splitting(toneID, mode: mode, distance: distance ?? Palette.splitDistance)

        case let .merge(a, b):
            return try palette.merging(a, b)

        case .remove(let toneID):
            return try palette.removing(toneID)

        case .addSuggestion(let suggestion):
            return try palette.adding(suggestion)

        case let .setColor(toneID, color):
            let i = try index(of: toneID, in: palette)
            guard !palette.tones[i].locked else { throw EditError.locked }
            var copy = palette
            copy.tones[i].color = color
            return copy

        case let .setLock(toneID, locked):
            let i = try index(of: toneID, in: palette)
            var copy = palette
            copy.tones[i].locked = locked
            return copy

        case .reorder(let ids):
            // Must name every tone exactly once.
            guard ids.count == palette.tones.count, Set(ids) == Set(palette.tones.map(\.id)) else {
                throw EditError.unknownTone
            }
            var copy = palette
            // Safe: the guard above checks ids are exactly the palette's tone IDs.
            copy.tones = ids.map { id in palette.tones.first { $0.id == id }! }
            return copy

        case .rename(let name):
            var copy = palette
            copy.name = name
            return copy
        }
    }

    /// Rebuilds `after` from `before`. extract and restore return the stored `after`.
    public static func replay(_ op: Operation) throws -> Palette {
        op.kind.isReplayable ? try apply(op.kind, to: op.before) : op.after
    }

    static func changed(_ result: ShuffleResult) throws -> Palette {
        switch result {
        case .changed(let p): return p
        case .noCandidate: throw OperationError.noChange
        }
    }

    static func index(of toneID: UUID, in palette: Palette) throws -> Int {
        guard let i = palette.tones.firstIndex(where: { $0.id == toneID }) else { throw EditError.unknownTone }
        return i
    }
}

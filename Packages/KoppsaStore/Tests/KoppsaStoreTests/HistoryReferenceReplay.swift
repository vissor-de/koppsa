import Foundation
import KoppsaTopic
@testable import KoppsaStore

/// Audit 6, S1: the full replay the app ran before HistoryStates, kept as the reference the cache is checked against.
/// It walks every record in seq order and replays each from its parent's state (or its snapshot).
extension HistoryLog {
    /// The state of every record, computed in one forward pass.
    func states(naming: Naming) throws -> [UUID: HistoryState] {
        var memo = [UUID: HistoryState]()
        for r in records {
            if case .snapshot(let s) = r.change, r.parent == nil { memo[r.id] = s; continue }
            if r.isAttachedSnapshot { continue }
            memo[r.id] = try state(at: r.id, naming: naming, memo: &memo)
        }
        return memo
    }
}

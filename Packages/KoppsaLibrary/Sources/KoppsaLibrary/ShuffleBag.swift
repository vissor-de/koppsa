import Foundation
import KoppsaEngine

/// Shuffle from the library (doc 04, 7.3): every id once per round, Fisher-Yates with SplitMix64. A new round
/// reshuffles from the same stream and never starts with the previous round's last id (when there are at least 2).
/// Changing the collection or filters means creating a new bag.
public struct ShuffleBag: Sendable, Hashable, Codable {
    public let ids: [String]
    private var rng: SplitMix64
    private var round: [String] = []
    private var position = 0
    private var last: String?

    public init(ids: [String], seed: UInt64) {
        self.ids = ids
        rng = SplitMix64(seed: seed)
    }

    public mutating func next() -> String? {
        guard !ids.isEmpty else { return nil }
        if position >= round.count {
            var order = ids
            for i in stride(from: order.count - 1, to: 0, by: -1) {
                order.swapAt(i, Int(rng.next() % UInt64(i + 1)))
            }
            if order.count >= 2, order[0] == last { order.swapAt(0, 1 + Int(rng.next() % UInt64(order.count - 1))) }
            round = order
            position = 0
        }
        let id = round[position]
        position += 1
        last = id
        return id
    }
}

#if !DEBUG
import Foundation
import Testing
import KoppsaTokens
@testable import KoppsaStore

/// Audit 6 (docs/audit/06-speed.md, S-history): the full replay the app runs on the main actor after each save
/// (PaletteSession.states(of:) → HistoryLog.states(naming:)). Prints only; runs when KOPPSA_SPEED is set.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter SpeedAudit
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct SpeedAuditHistoryTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    @Test(arguments: [500, 2000, 5000])
    func everyStateReplay(count: Int) async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store, content: F.eightTones())
        let start = H.start(F.eightTones())
        _ = try await H.chain(store, doc.id, count: count, start: start, batch: 1000, change: { i, s in
            let tone = s.palette.tones[i % s.palette.tones.count]
            var c = tone.color
            c.L = min(0.95, max(0.1, c.L + (i % 2 == 0 ? 0.004 : -0.004)))
            return .palette(.setColor(toneID: tone.id, color: c))
        })
        let log = try await store.loadHistory(for: doc.id)
        var times = [Double]()
        var states = 0
        for _ in 0..<3 {
            let t0 = DispatchTime.now().uptimeNanoseconds
            states = try log.states(naming: H.naming).count
            times.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        }
        let one = try JSONEncoder().encode(start).count
        print(String(format: "SPEED history states(naming:), %d records (%d states, 8 tones): slowest of 3 %.1f ms; "
                     + "one HistoryState encodes to %d bytes, so the cache holds about %.1f MB encoded",
                     count, states, times.max()!, one, Double(one * states) / 1_048_576))
        try? FileManager.default.removeItem(at: root)
    }
}
#endif

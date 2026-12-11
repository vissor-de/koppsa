import Foundation
import Testing
@testable import KoppsaTopic

/// Audit 1, S36: the model's timeout ends the wait even when the request is slow to stop.
struct AuditRisks1Tests {
    /// Answers after `seconds` whatever happens: it does not stop when cancelled.
    struct Stubborn: UnknownWordResolver {
        let seconds: Double
        func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)] {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { c.resume() }
            }
            return []
        }
    }

    @Test func s36TheTimeoutReturnsWhenTheRequestDoesNotStop() async throws {
        let interpreter = HybridInterpreter(resolver: Stubborn(seconds: 10), timeout: 0.1)
        let started = ContinuousClock.now
        do {
            _ = try await interpreter.withTimeout(0.1) { try await Stubborn(seconds: 10).resolve(text: "", unknownWords: [], ids: []) }
            Issue.record("no timeout")
        } catch is HybridInterpreter.Timeout {}
        let waited = ContinuousClock.now - started
        // Before the fix the task group waited the full 10 s for the request. The margin allows for a busy machine
        // (the packages' tests run in parallel).
        #expect(waited < .seconds(5), "waited \(waited)")
    }
}

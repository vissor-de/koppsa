import Foundation

/// Audit 1, S36: runs an operation against a deadline and returns as soon as either ends. The operation runs in a
/// task of its own and is cancelled when it loses, but it is never waited for: one slow to honour cancellation
/// cannot stretch the wait past the deadline (a task group would wait for it).
public enum Deadline {
    /// The operation's result, or `timeout` thrown after `seconds`. Cancelling the caller ends the wait at once with
    /// `CancellationError`.
    public static func race<T: Sendable>(_ seconds: Double, timeout: @escaping @Sendable () -> any Error,
                                         _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let race = Race<T>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, any Error>) in
                race.start(c)
                race.add(Task {
                    do { race.finish(.success(try await operation())) } catch { race.finish(.failure(error)) }
                })
                race.add(Task {
                    try? await Task.sleep(for: .seconds(seconds))
                    race.finish(.failure(timeout()))
                })
            }
        } onCancel: {
            race.finish(.failure(CancellationError()))
        }
    }

    /// The first result wins; the continuation resumes once, and every task still running is cancelled.
    private final class Race<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, any Error>?
        private var early: Result<T, any Error>?
        private var done = false
        private var tasks: [Task<Void, Never>] = []

        func start(_ c: CheckedContinuation<T, any Error>) {
            let pending: Result<T, any Error>? = lock.withLock {
                if let early { return early }
                continuation = c
                return nil
            }
            if let pending { c.resume(with: pending) }
        }

        func add(_ task: Task<Void, Never>) {
            let finished = lock.withLock {
                if !done { tasks.append(task) }
                return done
            }
            if finished { task.cancel() }
        }

        func finish(_ result: Result<T, any Error>) {
            let (c, running): (CheckedContinuation<T, any Error>?, [Task<Void, Never>]) = lock.withLock {
                guard !done else { return (nil, []) }
                done = true
                let c = continuation
                continuation = nil
                // Cancelled before the continuation was in place: kept for `start`.
                if c == nil { early = result }
                defer { tasks = [] }
                return (c, tasks)
            }
            c?.resume(with: result)
            running.forEach { $0.cancel() }
        }
    }
}

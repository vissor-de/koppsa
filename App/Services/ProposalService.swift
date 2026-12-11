import Foundation
import KoppsaLibrary
import KoppsaTopic

/// One finished Topic request: the proposal set (with its seed), what the interpreter read, and which interpreter.
struct TopicResult: Sendable, Equatable {
    let set: ProposalSet
    let parse: ParseResult
    let usedKeywordInterpreter: Bool

    /// The interpreter matched no word or industry.
    var nothingUnderstood: Bool { parse.matched.isEmpty }

    /// The words that resolved to nothing, in text order (stop words and modifiers are not listed).
    var unresolvedWords: [String] { parse.ignored.map { TopicResult.text(of: $0, in: parse.text) } }

    /// The text of a span, counted in Characters.
    static func text(of span: TextSpan, in text: String) -> String {
        let chars = Array(text)
        let start = min(max(0, span.start), chars.count)
        let end = min(chars.count, start + max(0, span.length))
        return String(chars[start..<end])
    }
}

/// Records what the wrapped interpreter read, so the screen can show matched and ignored words.
private struct RecordingInterpreter: TopicInterpreter {
    final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var value: ParseResult?
        func set(_ v: ParseResult) { lock.lock(); value = v; lock.unlock() }
        var parse: ParseResult? { lock.lock(); defer { lock.unlock() }; return value }
    }

    let inner: any TopicInterpreter
    let box = Box()

    func interpret(_ text: String, data: TopicData) async -> ParseResult {
        let result = await inner.interpret(text, data: data)
        box.set(result)
        return result
    }
}

/// Topic proposals for the app (doc 08 section 4). The interpreter is chosen on every request from the
/// forceKeyword setting, so Apple Intelligence is used as soon as it becomes available. Every request gets a fresh
/// seed; a new request cancels the one before, and a cancelled request never delivers a result.
actor ProposalService {
    typealias InterpreterChoice = @Sendable (_ forceKeyword: Bool) -> any TopicInterpreter

    let data: TopicData
    let library: (any LibraryCandidateSource)?
    private let defaults: UserDefaults
    private let choose: InterpreterChoice

    private var generation = 0
    private var cancelCurrent: (@Sendable () -> Void)?

    init(data: TopicData, library: (any LibraryCandidateSource)?, defaults: UserDefaults,
         choose: @escaping InterpreterChoice = { TopicInterpreters.preferred(forceKeyword: $0) }) {
        self.data = data
        self.library = library
        self.defaults = defaults
        self.choose = choose
    }

    static func freshSeed() -> UInt64 {
        var generator = SystemRandomNumberGenerator()
        return generator.next()
    }

    /// The vocabulary and industry IDs a set's targets were built from, in text order, the industry last.
    static func matchedIDs(_ targets: TopicTargets) -> [String] {
        var ids = targets.plain.matchedIDs
        for id in [targets.industry].compactMap({ $0 }) + targets.otherIndustries where !ids.contains(id) {
            ids.append(id)
        }
        return ids
    }

    func make(text: String, lens: LensMode, seed: UInt64? = nil) async throws -> TopicResult {
        let seed = seed ?? Self.freshSeed()
        let forceKeyword = defaults.bool(forKey: TopicInterpreters.forceKeywordDefaultsKey)
        let interpreter = choose(forceKeyword)
        let keyword = interpreter is KeywordInterpreter
        let data = data, library = library
        return try await run {
            let recorder = RecordingInterpreter(inner: interpreter)
            let set: ProposalSet
            if let library {
                set = await Proposals.make(text: text, data: data, lens: lens, seed: seed, interpreter: recorder,
                                           library: library)
            } else {
                set = await Proposals.make(text: text, data: data, lens: lens, seed: seed, interpreter: recorder)
            }
            let parse = recorder.box.parse ?? ParseResult(text: text, matched: [], ignored: [])
            return TopicResult(set: set, parse: parse, usedKeywordInterpreter: keyword)
        }
    }

    /// Same target, new seed.
    func newSet(_ result: TopicResult) async throws -> TopicResult {
        let seed = Self.freshSeed()
        let data = data, library = library
        return try await run {
            let set: ProposalSet
            if let library {
                set = Proposals.newSet(result.set, data: data, seed: seed, library: library)
            } else {
                set = Proposals.newSet(result.set, data: data, seed: seed)
            }
            return TopicResult(set: set, parse: result.parse, usedKeywordInterpreter: result.usedKeywordInterpreter)
        }
    }

    /// Eight proposals close to one of the set's.
    func moreLike(_ proposal: Proposal, in result: TopicResult) async throws -> TopicResult {
        let seed = Self.freshSeed()
        let data = data
        return try await run {
            TopicResult(set: Proposals.moreLike(proposal, in: result.set, data: data, seed: seed), parse: result.parse,
                        usedKeywordInterpreter: result.usedKeywordInterpreter)
        }
    }

    /// Stops the running request; it delivers nothing.
    func cancel() {
        generation += 1
        cancelCurrent?()
        cancelCurrent = nil
    }

    private func run(_ work: @escaping @Sendable () async -> TopicResult) async throws -> TopicResult {
        cancelCurrent?()
        generation += 1
        let mine = generation
        let task = Task.detached(priority: .userInitiated) { await work() }
        cancelCurrent = { task.cancel() }
        let value = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        guard mine == generation, !task.isCancelled else { throw CancellationError() }
        cancelCurrent = nil
        return value
    }
}

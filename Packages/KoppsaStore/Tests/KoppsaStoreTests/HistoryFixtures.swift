import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
import KoppsaTokens
@testable import KoppsaStore

/// Builds deterministic change sequences and the states they lead to, applied one by one (the reference).
enum HistoryFixtures {
    typealias F = StoreFixtures
    static var naming: Naming { F.topicData.naming }

    static func start(_ content: F.Content = F.fuji()) -> HistoryState {
        HistoryState(palette: content.palette, roles: content.roles, tokens: content.tokens)
    }

    /// The reference: one change applied to a state, written independently of HistoryLog.
    static func apply(_ change: HistoryChange, to s: HistoryState) throws -> HistoryState {
        var palette = s.palette, roles = s.roles, tokens = s.tokens
        switch change {
        case .palette(let kind): palette = try Operations.apply(kind, to: palette)
        case .result(let p): palette = p
        case .roles(let r): roles = r
        case .tokens(let edit): return HistoryState(palette: palette, roles: roles, tokens: try tokens.applying(edit))
        case .snapshot(let state): return state
        }
        tokens = TokenSystem.rebuild(from: tokens, palette: palette, roles: roles, naming: naming)
        return HistoryState(palette: palette, roles: roles, tokens: tokens)
    }

    /// The i-th change of a mixed sequence (palette edits, roles, token edits), valid for the given state.
    static func change(_ i: Int, for s: HistoryState) -> HistoryChange {
        let tones = s.palette.tones
        let tone = tones[i % tones.count]
        switch i % 6 {
        case 0:
            var c = tone.color
            c.L = min(0.95, max(0.1, c.L + (i % 12 == 0 ? 0.01 : -0.01)))
            return .palette(.setColor(toneID: tone.id, color: c))
        case 1: return .palette(.setDials(DialState(temperature: Double(i % 5) / 10, chroma: 0, contrast: 0, fade: 0)))
        case 2: return .tokens(.setPinned(tokenID: "text.muted", i % 4 == 2))
        case 3: return .roles(Roles.automatic(for: s.palette))
        case 4: return .tokens(.repoint(tokenID: "text.secondary", mode: .dark,
                                        to: StepRef(rampID: "neutral", step: 2 + i % 3)))
        default: return .palette(.rename("Fuji \(i)"))
        }
    }

    /// Cheap changes (token pins only), for long histories.
    static func cheap(_ i: Int) -> HistoryChange { .tokens(.setPinned(tokenID: "text.muted", i % 2 == 0)) }

    /// Appends `count` changes in a chain after `parent` (nil: a new history from `start`), in batches, and returns
    /// the written records plus the reference state of every non-snapshot record.
    static func chain(_ store: PaletteStore, _ paletteID: UUID, count: Int, start: HistoryState, parent: UUID? = nil,
                      from state: HistoryState? = nil, batch: Int = 25, offset: Int = 0,
                      change: (Int, HistoryState) -> HistoryChange = { HistoryFixtures.change($0, for: $1) },
                      clock: TestClock = TestClock()) async throws -> (records: [HistoryRecord], states: [UUID: HistoryState]) {
        var state = state ?? start
        var parent = parent
        var written = [HistoryRecord](), states = [UUID: HistoryState]()
        var pending = [HistoryRecord]()
        var n = 0
        func flush() async throws {
            guard !pending.isEmpty else { return }
            written += try await store.appendHistory(pending, for: paletteID, start: start, naming: naming)
            pending = []
        }
        for i in 0..<count {
            let c = change(i + offset, state)
            state = try apply(c, to: state)
            n += 1
            let id = UUID(uuidString: String(format: "AAAAAAAA-0000-0000-0000-%012d", offset + i + 1))!
            pending.append(HistoryRecord(id: id, parent: parent, seq: 0, date: clock.now() + Double(i), change: c))
            states[id] = state
            parent = id
            if pending.count == batch { try await flush() }
        }
        try await flush()
        return (written, states)
    }

    static func isSnapshot(_ r: HistoryRecord) -> Bool {
        if case .snapshot = r.change { return true }
        return false
    }

    static func historyURL(_ root: URL, _ id: UUID) -> URL {
        root.appendingPathComponent("Palettes/\(id.uuidString)/history.jsonl")
    }
}

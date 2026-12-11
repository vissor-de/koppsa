import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic

// MARK: - Audit 6, S1 and S7: history worked out off the main actor

/// A record's line in plain words, keeping the tones it names: their names are read when the line is shown, from the
/// palette shown then, as before.
struct StepWords: Hashable, Sendable {
    enum Part: Hashable, Sendable {
        case text(String)
        /// A tone's name; nil reads "a tone".
        case tone(Tone?)
        /// The name of the branch a record starts.
        case branch(UUID)
    }

    let parts: [Part]
    let icon: TablerIcon
    let shuffle: Bool

    init(_ parts: [Part], _ icon: TablerIcon, shuffle: Bool = false) {
        self.parts = parts
        self.icon = icon
        self.shuffle = shuffle
    }

    init(_ title: String, _ icon: TablerIcon, shuffle: Bool = false) {
        self.init([.text(title)], icon, shuffle: shuffle)
    }
}

/// What the history panel, the undo names, the branches and Compare show of one record, from its state and its
/// parent's.
struct HistoryStepFacts: Hashable, Sendable {
    let words: StepWords
    /// The displayed palette after the change.
    let strip: [OKLCH]
    /// Compare's figures: temperature, lightness, chroma, text on ground, accent on ground.
    let figures: [Double]
    /// "20:58".
    let time: String
}

/// How tone and branch names read when a record is put in words: values only, so it works off the main actor.
struct StepNaming: Sendable {
    /// The names the shown palette's colours give its unnamed tones.
    var names: [UUID: String]
    var naming: Naming?
    var log: HistoryLog
    var doc: PaletteDocument
    var visitedChild: [UUID: UUID]
}

/// One row of the history panel's line, before the filter and the now and previewed marks.
struct HistoryRow: Hashable, Sendable {
    let id: UUID
    let title: String
    let icon: TablerIcon
    let shuffle: Bool
    let isSnapshot: Bool
    let time: String
    let strip: [OKLCH]
}

/// The history panel's line, put in words off the main actor; shown until the next one is ready.
struct HistoryRows: Sendable {
    struct Key: Hashable, Sendable {
        let lastSeq: Int
        let count: Int
        let first: UUID?
        /// The head of the line shown.
        let head: UUID
        let names: [UUID: String]
        let branchNames: [UUID: String]
        let docName: String
        let visited: Int
        let day: Date
    }

    let key: Key
    /// Newest first.
    let rows: [HistoryRow]
    /// Changes made today.
    let today: Int
}

/// What the history panel's entries were built from.
struct HistoryPanelMemo: Hashable {
    let rows: HistoryRows.Key
    let filter: HistoryFilter
    let cursor: UUID
    let previewed: UUID?
}

/// One piece of history work: the history just read and what the session needs of it.
struct HistoryWork: Sendable {
    var log: HistoryLog
    var naming: Naming
    var states: HistoryStates?
    var known: [UUID: HistoryStepFacts]
    var cursor: UUID?
    var extra: [UUID] = []
    var stateFor: UUID?
    var rows: (key: HistoryRows.Key, naming: StepNaming)?
}

/// The history's heads and branches, worked out once per history.
struct HistoryShape: Sendable {
    struct Key: Hashable, Sendable {
        let lastSeq: Int
        let count: Int
        let first: UUID?

        init(_ log: HistoryLog) {
            lastSeq = log.lastSeq
            count = log.records.count
            first = log.records.first?.id
        }
    }

    let key: Key
    let heads: [UUID]
    let branches: [HistoryBranch]

    init(_ log: HistoryLog) {
        key = Key(log)
        heads = log.heads.map(\.id)
        branches = log.branches
    }
}

struct HistoryWorkResult: Sendable {
    var log: HistoryLog
    var shape: HistoryShape?
    var states: HistoryStates?
    /// New facts; every fact when `replaced` (after a fold).
    var facts: [UUID: HistoryStepFacts]
    var replaced: Bool
    var state: HistoryState?
    var rows: HistoryRows?
}

extension PaletteSession {
    // MARK: Running the work

    /// The record the palette shows in a history: the saved cursor, else the newest record.
    nonisolated static func cursor(in log: HistoryLog, saved: UUID?) -> UUID? {
        if let c = saved, log.record(c) != nil { return c }
        return log.records.last { !isAttached($0) }?.id
    }

    /// Works out, off the main actor, the states and facts a history needs: the cursor, its parent and children,
    /// every head, `extra`, and the panel's line when `rows`. `fresh` starts from nothing (another palette).
    func deriveHistory(_ log: HistoryLog, cursor: UUID?, extra: [UUID] = [], stateFor: UUID? = nil,
                       rows: Bool = false, fresh: Bool = false) async -> HistoryWorkResult? {
        guard let env = environment else { return nil }
        var work = HistoryWork(log: log, naming: env.naming, states: fresh ? nil : historyStates,
                               known: fresh ? [:] : historyFacts, cursor: cursor, extra: extra, stateFor: stateFor)
        if rows, let doc = document, let c = cursor, log.record(c) != nil {
            work.rows = (rowsKey(log, cursor: c, doc: doc), stepNaming(log, doc: doc))
        }
        let task = Task.detached(priority: .userInitiated) { Self.run(work) }
        historyWork.append(task)
        let result = await task.value
        historyWork.removeAll { $0 == task }
        return result
    }

    /// Keeps what a piece of work found.
    func applyHistory(_ result: HistoryWorkResult?) {
        guard let result else { return }
        if let s = result.states { historyStates = s }
        if result.replaced {
            historyFacts = result.facts
        } else if !result.facts.isEmpty {
            historyFacts.merge(result.facts) { old, _ in old }
        }
        if let rows = result.rows { historyRows = rows }
        if let shape = result.shape { historyShape = shape }
    }

    /// The loaded history's heads and branches: worked out off the main actor with each new history.
    func shape(of log: HistoryLog) -> HistoryShape {
        if let shape = historyShape, shape.key == HistoryShape.Key(log) { return shape }
        let shape = HistoryShape(log)
        historyShape = shape
        return shape
    }

    /// Waits for the history work under way (tests, and callers that need its result).
    func historySettled() async {
        while let task = historyWork.first {
            _ = await task.value
            historyWork.removeAll { $0 == task }
        }
        while let task = historyRefresh {
            await task.value
            if historyRefresh == task { historyRefresh = nil }
        }
    }

    /// Facts a reader found missing: worked out off the main actor; the reader shows what it had until then.
    func requestHistoryFacts(_ ids: [UUID]) {
        let missing = ids.filter { historyFacts[$0] == nil && !historyFactsPending.contains($0) }
        guard !missing.isEmpty, let log = history else { return }
        historyFactsPending.formUnion(missing)
        let opened = openID
        let previous = historyRefresh
        historyRefresh = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            let result = await self.deriveHistory(log, cursor: self.cursorID, extra: missing)
            self.historyFactsPending.subtract(missing)
            guard self.openID == opened else { return }
            self.applyHistory(result)
        }
    }

    /// The panel's line for a key it does not have yet.
    func requestHistoryRows(_ key: HistoryRows.Key) {
        guard historyRowsPending != key, let log = history else { return }
        historyRowsPending = key
        let opened = openID
        let previous = historyRefresh
        historyRefresh = Task { [weak self] in
            await previous?.value
            guard let self, self.openID == opened, self.historyOpen else { return }
            let result = await self.deriveHistory(log, cursor: self.cursorID, rows: true)
            guard self.openID == opened else { return }
            self.applyHistory(result)
        }
    }

    // MARK: Off the main actor

    nonisolated static func run(_ work: HistoryWork) -> HistoryWorkResult {
        let log = work.log
        var known = work.known
        var replaced = false
        if let old = work.states, !HistoryStates.extends(log, old.log) {
            known = known.filter { log.record($0.key) != nil }
            replaced = true
        }
        var states: HistoryStates?
        if var s = work.states, (try? s.update(to: log)) != nil {
            states = s
        } else {
            states = try? HistoryStates(log: log, naming: work.naming)
        }
        var result = HistoryWorkResult(log: log, states: nil, facts: replaced ? known : [:], replaced: replaced)
        guard var s = states else {
            result.rows = work.rows.map { rows(for: $0.key, naming: $0.naming, facts: known, log: log, branches: nil) }
            return result
        }

        // The records wanted, in seq order, so a line is replayed once.
        var wanted = [UUID]()
        var near = [UUID]()
        if let c = work.cursor, let r = log.record(c) {
            near = [c] + (r.parent.map { [$0] } ?? []) + log.children(of: c).map(\.id)
            wanted += near
        }
        let shape = HistoryShape(log)
        result.shape = shape
        wanted += shape.heads
        wanted += work.extra
        var line = [UUID]()
        if let rq = work.rows {
            line = log.path(to: rq.key.head)
            wanted += line
        }
        var seen = Set<UUID>()
        let missing = wanted.filter { id in
            guard seen.insert(id).inserted, let r = log.record(id), !isAttached(r) else { return false }
            return known[id] == nil
        }.sorted { (log.record($0)?.seq ?? 0) < (log.record($1)?.seq ?? 0) }

        // Facts need palettes and roles only: replayed without the token rebuilds.
        var found = [UUID: HistoryStepFacts]()
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "HH:mm"
        try? s.visitLooks(missing) { r, after, before in
            found[r.id] = facts(r, after: after, before: before, time: time)
        }
        // The states a preview or a move is likely to want next are kept: the newest of the line shown, then the
        // cursor's neighbours, the cursor last. Along a line each is one change from the one before.
        for id in line.suffix(HistoryStates.recentLimit) + near.reversed() { _ = try? s.state(at: id) }
        if let id = work.stateFor { result.state = try? s.state(at: id) }

        for (id, f) in found { known[id] = f }
        result.facts = replaced ? known : found
        result.states = s
        result.rows = work.rows.map { rows(for: $0.key, naming: $0.naming, facts: known, log: log,
                                               branches: shape.branches) }
        return result
    }

    nonisolated static func facts(_ r: HistoryRecord, after: HistoryLook, before: HistoryLook?,
                                  time: DateFormatter) -> HistoryStepFacts {
        let p = after.palette, shown = p.displayed
        let sig = shown.signature
        let ground = Roles.color(after.roles.background, in: p)
        let figures = [sig.temperature, sig.Lmean, sig.Cmean,
                       WCAG.ratio(Roles.color(after.roles.text, in: p), ground),
                       WCAG.ratio(Roles.color(after.roles.accent, in: p), ground)]
        return HistoryStepFacts(words: words(r, before: before?.palette, after: p),
                                strip: shown.tones.map(\.color), figures: figures, time: time.string(from: r.date))
    }

    nonisolated static func rows(for key: HistoryRows.Key, naming: StepNaming, facts: [UUID: HistoryStepFacts],
                                 log: HistoryLog, branches: [HistoryBranch]?) -> HistoryRows {
        let today = log.records.filter { !$0.change.isSnapshot && Calendar.current.isDateInToday($0.date) }.count
        var branches = branches
        var rows = [HistoryRow]()
        for id in log.path(to: key.head).reversed() {
            guard let r = log.record(id), let f = facts[id] else { continue }
            rows.append(HistoryRow(id: id, title: render(f.words, naming, branches: &branches), icon: f.words.icon,
                                   shuffle: f.words.shuffle, isSnapshot: r.change.isSnapshot, time: f.time,
                                   strip: f.strip))
        }
        return HistoryRows(key: key, rows: rows, today: today)
    }

    // MARK: Words

    /// A tone's name as `toneName` gives it, from the names the shown palette gives.
    nonisolated static func toneName(_ t: Tone, _ naming: StepNaming) -> String {
        if let name = t.name { return name }
        guard let n = naming.naming else { return t.hex.lowercased() }
        return naming.names[t.id] ?? PaletteLabel.toneName(t.color, naming: n)
    }

    nonisolated static func render(_ words: StepWords, _ naming: StepNaming, branches: inout [HistoryBranch]?)
        -> String {
        var out = ""
        for part in words.parts {
            switch part {
            case .text(let s): out += s
            case .tone(let t): out += t.map { toneName($0, naming) } ?? "a tone"
            case .branch(let id):
                if branches == nil { branches = naming.log.branches }
                // Safe: set on the line above.
                out += branchName(containing: id, naming: naming, branches: branches!)
            }
        }
        return out
    }

    nonisolated static func headFollowing(_ id: UUID, in log: HistoryLog, visited: [UUID: UUID]) -> UUID {
        var head = id
        while true {
            let kids = log.children(of: head)
            guard let last = kids.last else { return head }
            head = visited[head].flatMap { v in kids.first { $0.id == v }?.id } ?? last.id
        }
    }

    nonisolated static func branchName(_ head: UUID, index: Int, doc: PaletteDocument) -> String {
        doc.branchNames[head] ?? (index == 0 ? doc.name : "Branch \(index + 1)")
    }

    nonisolated static func branchName(containing id: UUID, naming: StepNaming, branches: [HistoryBranch]) -> String {
        let head = headFollowing(id, in: naming.log, visited: naming.visitedChild)
        let index = branches.firstIndex { $0.head == head } ?? 0
        return branchName(head, index: index, doc: naming.doc)
    }

    /// A change in plain words (screen 26), from the palettes before and after it.
    nonisolated static func words(_ change: HistoryChange, before: Palette?, after: Palette) -> StepWords {
        switch change {
        case .snapshot:
            let o = opened(after.source)
            return StepWords(o.title, o.icon, shuffle: o.shuffle)
        case .result:
            return StepWords("Restored an earlier state", .history)
        case .roles:
            return StepWords("Changed roles", .palette)
        case .tokens:
            return StepWords("Edited tokens", .stack2)
        case .palette(let k):
            let old = before ?? after
            func tone(_ id: UUID, in p: Palette) -> StepWords.Part { .tone(p.tones.first { $0.id == id }) }
            switch k {
            case .shuffleTone(let id, _, _):
                return StepWords([.text("Shuffled "), tone(id, in: old)], .arrowsShuffle, shuffle: true)
            case .shufflePalette:
                let n = old.tones.filter { !$0.locked }.count
                return StepWords("Shuffled \(n) unlocked \(n == 1 ? "tone" : "tones")", .arrowsShuffle, shuffle: true)
            case .setDials(let dials):
                let changed = DialState.Dial.allCases.filter { old.dials[$0] != dials[$0] }
                if changed.count == 1, let dial = changed.first {
                    let format = KDialSpec.mood(dial).format
                    let a = format.string(DialInverse.measured(dial, of: old))
                    let b = format.string(DialInverse.measured(dial, of: after))
                    return StepWords("Mood \(KDialSpec.mood(dial).name.lowercased()) \(a) to \(b)", .sparkles)
                }
                return StepWords(dials == .neutral ? "Mood reset" : "Mood changed", .sparkles)
            case let .split(id, mode, _):
                return StepWords([.text("Split "), tone(id, in: old), .text(" along \(mode.title.lowercased())")],
                                 .arrowsSplit2)
            case let .merge(a, b):
                return StepWords([.text("Merged "), tone(a, in: old), .text(" and "), tone(b, in: old)], .circles)
            case .remove(let id):
                return StepWords([.text("Removed "), tone(id, in: old)], .trash)
            case .addSuggestion:
                let added = after.tones.first { t in !old.tones.contains { $0.id == t.id } }
                return StepWords([.text("Added "), .tone(added)], .plus)
            case let .setColor(id, _):
                return colourChange(tone(id, in: after), before: old, after: after, id: id)
            case let .setLock(id, locked):
                return StepWords([.text(locked ? "Locked " : "Unlocked "), tone(id, in: old)],
                                 locked ? .lock : .lockOpen)
            case .reorder:
                return StepWords("Reordered tones", .stack2)
            case .rename(let n):
                return StepWords("Renamed to \(n)", .pencil)
            case .extract, .restore:
                return StepWords("Restored an earlier state", .history)
            }
        }
    }

    /// Like `words`, with a rename to the palette's own name read as the start of a branch (it names the record).
    nonisolated static func words(_ r: HistoryRecord, before: Palette?, after: Palette) -> StepWords {
        if case .palette(.rename(let n)) = r.change, n == (before ?? after).name {
            return StepWords([.text("Started branch "), .branch(r.id)], .gitBranch)
        }
        return words(r.change, before: before, after: after)
    }

    /// One value changed: "Fuji lightness 0.41 to 0.43" (screen 26), in displayed values; more than one: the
    /// design's "Swapped Reed for an alternative".
    nonisolated static func colourChange(_ name: StepWords.Part, before: Palette, after: Palette, id: UUID)
        -> StepWords {
        let swapped = StepWords([.text("Swapped "), name, .text(" for an alternative")], .refresh)
        guard let a = before.tones.first(where: { $0.id == id })?.color,
              let b = after.tones.first(where: { $0.id == id })?.color,
              let da = before.displayed.tones.first(where: { $0.id == id })?.color,
              let db = after.displayed.tones.first(where: { $0.id == id })?.color else {
            return swapped
        }
        let dL = a.L != b.L, dC = a.C != b.C, dh = a.h != b.h
        switch (dL, dC, dh) {
        case (true, false, false):
            return StepWords([name, .text(" lightness \(String(format: "%.2f", da.L)) to \(String(format: "%.2f", db.L))")],
                             .pencil)
        case (false, true, false):
            return StepWords([name, .text(" chroma \(String(format: "%.3f", da.C)) to \(String(format: "%.3f", db.C))")],
                             .pencil)
        case (false, false, true):
            return StepWords([name, .text(" hue \(String(format: "%.0f", da.h))° to \(String(format: "%.0f", db.h))°")],
                             .pencil)
        default:
            return swapped
        }
    }
}

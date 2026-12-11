import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
import Observation

/// The built-in engine notice (screen 55): shown on the Topic door while Apple Intelligence is not available on
/// this Mac (the preferred interpreter is the keyword one) and the keyword path is not forced, until dismissed.
enum BuiltInEngineNotice {
    static let dismissedKey = "topicBuiltInEngineNoticeDismissed"
    /// Apple Intelligence and Siri in System Settings.
    // Safe: a constant, well-formed URL literal.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!

    static func shows(preferredIsKeyword: Bool, defaults: UserDefaults) -> Bool {
        preferredIsKeyword && !defaults.bool(forKey: TopicInterpreters.forceKeywordDefaultsKey)
            && !defaults.bool(forKey: dismissedKey)
    }

    static func dismiss(defaults: UserDefaults) {
        defaults.set(true, forKey: dismissedKey)
        // Settings: tips reset feedback. Show all tips again turns on in an open Settings window.
        NotificationCenter.default.post(name: AppSettings.tipDismissed, object: defaults)
    }

    /// Asked on each look, so turning Apple Intelligence on while the app runs hides the notice.
    static var preferredIsKeyword: Bool { TopicInterpreters.preferred(forceKeyword: false) is KeywordInterpreter }
}

/// The Topic door for one window: the text, the lens, the result, the selection, explain, and the running request.
@Observable @MainActor final class TopicModel {
    enum State: Equatable { case empty, results, nothingUnderstood }

    let service: ProposalService
    let defaults: UserDefaults

    var text = ""
    /// Audit 1, S31: the field's text as typed and whether it is being edited, kept with the window so visiting
    /// another door and coming back finds them as they were.
    var draft = ""
    var editing = false
    private(set) var lens: LensMode = .mixed
    private(set) var result: TopicResult? { didSet { syncHasSelectedProposal() } }
    var selected = 0 { didSet { syncHasSelectedProposal() } }
    /// Whether a proposal is selected, for the menu bar (More like this, Explain): it changes only when a selection
    /// comes or goes, so a click from proposal to proposal does not rebuild the menus.
    private(set) var hasSelectedProposal = false
    var explaining = false

    private(set) var isRunning = false
    /// The request has run longer than the thinking delay (screen 54).
    private(set) var isThinking = false
    /// Whether the last request showed the thinking state at all.
    private(set) var thinkingWasShown = false
    private(set) var startedAt: Date?
    /// The words the running request reads, for "Reading 3 words, finding 8 directions".
    private(set) var readingWordCount = 0
    private(set) var noticeDismissed = false

    private var request = 0

    @ObservationIgnored private var tipsObserver: NSObjectProtocol?

    init(service: ProposalService, defaults: UserDefaults) {
        self.service = service
        self.defaults = defaults
        // Audit 2, I13: Settings' Show all tips brings the notice back in this window too.
        tipsObserver = NotificationCenter.default.addObserver(
            forName: AppSettings.tipsShownAgain, object: defaults, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.noticeDismissed = false }
        }
    }

    var state: State {
        guard let result else { return .empty }
        return result.nothingUnderstood ? .nothingUnderstood : .results
    }

    private func syncHasSelectedProposal() {
        let has = selectedProposal != nil
        if hasSelectedProposal != has { hasSelectedProposal = has }
    }

    var selectedProposal: Proposal? {
        guard state == .results, let result, result.set.proposals.indices.contains(selected) else { return nil }
        return result.set.proposals[selected]
    }

    // MARK: Make a wallpaper (doc 10 2)

    /// The selected proposal's palette, saved in Your library as Open in Iterate saves it (its label, its topic
    /// provenance).
    func createPalette(factory: PaletteFactory) async throws -> UUID {
        guard let result, let proposal = selectedProposal else { throw CancellationError() }
        return try await factory.fromTopic(proposal: proposal, set: result.set)
    }

    /// The palette "Make a wallpaper" saved, per proposal.
    @ObservationIgnored let wallpaperMemo = ProposalPaletteMemo()

    /// "Make a wallpaper": the selected proposal saved once, then a wallpaper from it; the results stay as they
    /// are. Returns the palette's id.
    @discardableResult
    func makeWallpaper(factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        guard let result, let proposal = selectedProposal else { throw CancellationError() }
        return try await session.makeWallpaper(proposal: AnyHashable([AnyHashable(proposal), AnyHashable(result.set)]),
                                               memo: wallpaperMemo) {
            try await createPalette(factory: factory)
        }
    }

    var showsNotice: Bool {
        !noticeDismissed && BuiltInEngineNotice.shows(preferredIsKeyword: BuiltInEngineNotice.preferredIsKeyword,
                                                      defaults: defaults)
    }

    func dismissNotice() {
        BuiltInEngineNotice.dismiss(defaults: defaults)
        noticeDismissed = true
    }

    // MARK: Requests

    /// Audit 4, A19: "8 palettes", or the nothing-understood heading.
    static func announcement(_ result: TopicResult) -> String {
        if result.nothingUnderstood { return "None of these words are in the vocabulary yet" }
        let n = result.set.proposals.count
        return n == 1 ? "1 palette" : "\(n) palettes"
    }

    func run(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.text = trimmed
        guard !trimmed.isEmpty else { return }
        let lens = lens
        await perform(words: Self.wordCount(trimmed)) { [service] in try await service.make(text: trimmed, lens: lens) }
    }

    func setLens(_ lens: LensMode) async {
        guard lens != self.lens else { return }
        self.lens = lens
        if !text.isEmpty { await run(text) }
    }

    /// E, and the command palette's Explain (A51): Explain for the selected proposal, in the inspector.
    func toggleExplain(session: PaletteSession) {
        guard selectedProposal != nil else { return }
        explaining.toggle()
        if explaining { session.inspectorVisible = true }
    }

    func newSet() async {
        guard state == .results, let result else { return }
        await perform(words: Self.wordCount(text)) { [service] in try await service.newSet(result) }
    }

    func moreLikeSelected() async {
        guard let result, let proposal = selectedProposal else { return }
        await perform(words: Self.wordCount(text)) { [service] in try await service.moreLike(proposal, in: result) }
    }

    /// Stops the running request (Stop, esc); the previous result stays.
    func stop() {
        guard isRunning else { return }
        request += 1
        isRunning = false
        isThinking = false
        Task { [service] in await service.cancel() }
    }

    /// B33 (doc 06 6.3): 1 to 8 select that proposal; false when there is none with that number.
    @discardableResult func select(number n: Int) -> Bool {
        guard state == .results, let count = result?.set.proposals.count, (1...count).contains(n) else { return false }
        selected = n - 1
        return true
    }

    func move(by offset: Int) {
        guard let count = result?.set.proposals.count, count > 0, state == .results else { return }
        let before = selected
        selected = min(max(0, selected + offset), count - 1)
        // Audit 4, A21: the proposal an arrow lands on is spoken.
        if selected != before, let p = selectedProposal { KAnnounce.post(p.label) }
    }

    private func perform(words: Int, _ work: @escaping @Sendable () async throws -> TopicResult) async {
        request += 1
        let mine = request
        isRunning = true
        isThinking = false
        thinkingWasShown = false
        startedAt = Date()
        readingWordCount = words
        let delay = Task { [weak self] in
            try await Task.sleep(for: KMetrics.Topic.thinkingDelay)
            guard let self, self.request == mine, self.isRunning else { return }
            self.isThinking = true
            self.thinkingWasShown = true
        }
        defer { delay.cancel() }
        do {
            let value = try await work()
            guard request == mine else { return }
            result = value
            selected = 0
            // Audit 4, A19: the results are spoken when they arrive.
            KAnnounce.post(Self.announcement(value))
        } catch {
            // Cancelled: a newer request or Stop owns the screen.
        }
        if request == mine {
            isRunning = false
            isThinking = false
        }
    }

    // MARK: Helpers

    /// Words the interpreter reads: everything but stop words.
    static func wordCount(_ text: String) -> Int {
        words(in: text).filter { !KeywordInterpreter.stopWords.contains($0.lowercased()) }.count
    }

    static func words(in text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber && $0 != "-" && $0 != "'" }.map(String.init)
    }

    /// The words screen 06 offers, kept only if the vocabulary or an industry knows them.
    static let suggestedWords = ["calm", "dawn", "linen", "alpine", "coffee", "playful", "coastal", "1970s"]

    static func exampleWords(in data: TopicData) -> [String] {
        let known = Set(data.vocabulary.flatMap(\.forms) + data.industries.flatMap(\.forms))
        return suggestedWords.filter { known.contains($0) }
    }
}

/// The topic field's words (screens 04 to 06): matched words as chips with their kind, the rest greyed.
enum TopicField {
    struct Token: Hashable, Identifiable {
        let id: Int
        let text: String
        let matched: Bool
        /// The vocabulary group ("mood", "light", "place" …); for an industry its group when it has one ("mount fuji"
        /// is a place, screen 04), else "category".
        let kind: String?
    }

    /// In text order. Stop words are left out unless nothing matched, when every word shows struck (screen 06).
    static func tokens(_ parse: ParseResult, data: TopicData) -> [Token] {
        let chars = Array(parse.text)
        var covered = [Bool](repeating: false, count: chars.count)
        var starts: [Int: MatchedTerm] = [:]
        for m in parse.matched {
            starts[m.span.start] = m
            for i in m.span.start..<min(chars.count, m.span.start + m.span.length) { covered[i] = true }
        }
        let showStopWords = parse.matched.isEmpty
        var out = [Token]()
        var i = 0
        while i < chars.count {
            if let m = starts[i] {
                out.append(Token(id: i, text: TopicResult.text(of: m.span, in: parse.text), matched: true,
                                 kind: kind(of: m, data: data)))
                i += max(1, m.span.length)
                continue
            }
            guard chars[i].isLetter || chars[i].isNumber else { i += 1; continue }
            var j = i
            while j < chars.count, !covered[j], chars[j].isLetter || chars[j].isNumber || chars[j] == "-" || chars[j] == "'" {
                j += 1
            }
            let word = String(chars[i..<max(j, i + 1)])
            if showStopWords || !KeywordInterpreter.stopWords.contains(word.lowercased()) {
                out.append(Token(id: i, text: word, matched: false, kind: nil))
            }
            i = max(j, i + 1)
        }
        return out
    }

    static func kind(of term: MatchedTerm, data: TopicData) -> String {
        switch term.kind {
        case .industry: data.industries.first { $0.id == term.id }?.group?.rawValue ?? "category"
        case .vocabulary: data.vocabulary.first { $0.id == term.id }?.group.rawValue ?? "word"
        }
    }
}

/// What the explain panel shows for a proposal (doc 03 section 11), all from the engine's readings.
enum TopicExplain {
    struct Row: Identifiable {
        let axis: Axis
        let name: String
        let value: String
        /// The proposal's value along the axis scale, 0 to 1.
        let position: Double
        /// The target band (ideal ± tolerance) along the scale, 0 to 1.
        let bandStart: Double
        let bandEnd: Double
        let setBy: [String]
        var id: Axis { axis }
    }

    static func name(_ axis: Axis) -> String {
        switch axis {
        case .key: "Lightness"
        case .contrast: "Contrast"
        case .chroma: "Chroma"
        case .temperature: "Temperature"
        case .spread: "Hue spread"
        case .neutral: "Neutrals"
        }
    }

    static func rows(_ p: Proposal) -> [Row] {
        p.readings.map { r in
            let lo = r.axis.scale.lowerBound, span = r.axis.scale.upperBound - lo
            func at(_ v: Double) -> Double { min(max((v - lo) / span, 0), 1) }
            return Row(axis: r.axis, name: name(r.axis), value: format(r.value, axis: r.axis),
                       position: (r.value - lo) / span,
                       bandStart: at(r.target.ideal - r.target.tolerance), bandEnd: at(r.target.ideal + r.target.tolerance),
                       setBy: r.setBy)
        }
    }

    /// Two decimals; chroma three; temperature signed.
    static func format(_ v: Double, axis: Axis) -> String {
        switch axis {
        case .chroma: String(format: "%.3f", v)
        case .temperature:
            v < 0 ? "−" + String(format: "%.2f", -v) : "+" + String(format: "%.2f", v)
        default: String(format: "%.2f", v)
        }
    }

    /// The word as typed for an ID, or the ID.
    static func display(_ id: String, parse: ParseResult) -> String {
        parse.matched.first { $0.id == id }.map { TopicResult.text(of: $0.span, in: parse.text) } ?? id
    }

    static func axisList(_ axes: [Axis]) -> String {
        let names = axes.map { name($0).lowercased() }
        guard names.count > 1 else { return names.first ?? "" }
        // Safe: reached only when names.count > 1.
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// The target the proposal was picked for.
    static func target(of p: Proposal, in set: ProposalSet) -> MoodTarget {
        if p.standsOut, let t = set.targets.standOut { return t }
        if let t = set.targets.fitIn, !p.standsOut { return t }
        return set.targets.plain
    }

    /// Sentences for the card: which axes each word set, the conflicts, and the lens.
    static func sentences(_ p: Proposal, result: TopicResult, data: TopicData) -> [(word: String?, rest: String)] {
        var out: [(String?, String)] = []
        var order: [String] = []
        var axes: [String: [Axis]] = [:]
        for r in p.readings {
            for id in r.setBy {
                if axes[id] == nil { order.append(id) }
                axes[id, default: []].append(r.axis)
            }
        }
        for id in order {
            // B37 (screen 05): what the word brought to this proposal, by its tones; the axes when no tone shows it.
            let tones = toneNames(for: id, in: p, data: data)
            let rest = tones.isEmpty ? " sets \(axisList(axes[id] ?? []))." : " brings \(list(tones))."
            out.append((display(id, parse: result.parse), rest))
        }
        let target = target(of: p, in: result.set)
        for c in target.conflicts {
            let lower = c.lower.map { display($0, parse: result.parse) }.joined(separator: ", ")
            let upper = c.upper.map { display($0, parse: result.parse) }.joined(separator: ", ")
            let leaning = c.leaning.map { display($0, parse: result.parse) }.joined(separator: ", ")
            out.append((nil, "\(lower) and \(upper) pull against each other on \(name(c.axis).lowercased()); leaning \(leaning)."))
        }
        if let industry = result.set.targets.industry,
           let entry = data.industries.first(where: { $0.id == industry }) {
            let word = display(industry, parse: result.parse)
            if p.standsOut {
                out.append((nil, "Stands out from \(word): avoids its usual \(entry.summary)."))
            } else if target.lens == .fitIn {
                out.append((nil, "Fits in with \(word): uses its usual \(entry.summary)."))
            }
        }
        return out
    }

    /// "Words read as" (screen 05): each matched word with its kind and the colours it brought to this proposal
    /// ("place, ultramarine, snow"); the axes it set when no tone shows it.
    static func wordsRead(_ p: Proposal, result: TopicResult, data: TopicData) -> [(word: String, detail: String)] {
        result.parse.matched.map { m in
            let kind = TopicField.kind(of: m, data: data)
            let tones = toneNames(for: m.id, in: p, data: data)
            let axes = p.readings.filter { $0.setBy.contains(m.id) }.map { name($0.axis).lowercased() }
            return (TopicResult.text(of: m.span, in: result.parse.text), ([kind] + (tones.isEmpty ? axes : tones)).joined(separator: ", "))
        }
    }

    /// Below this chroma a tone reads as neutral, as the engine counts it (doc 03).
    static let chromaticMin = 0.04

    /// B37: the hue arcs a word or industry asks for.
    static func hues(of id: String, data: TopicData) -> [HueArc] {
        data.vocabulary.first { $0.id == id }?.hues ?? data.industries.first { $0.id == id }?.conventionalHues ?? []
    }

    /// B37: the proposal's chromatic tones that lie in the word's hues, heaviest first, by their names in the
    /// palette (unique within it); the word's accent tone is called an accent ("gold accent").
    static func toneNames(for id: String, in p: Proposal, data: TopicData) -> [String] {
        let arcs = hues(of: id, data: data)
        guard !arcs.isEmpty else { return [] }
        let tones = p.palette.tones
        let names = PaletteLabel.toneNames(tones.map(\.color), naming: data.naming)
        let accentWord = data.vocabulary.first { $0.id == id }?.accent ?? false
        let mostChromatic = tones.indices.max { tones[$0].color.C < tones[$1].color.C }
        return tones.indices
            .filter { i in tones[i].color.C >= chromaticMin && arcs.contains { $0.contains(tones[i].color.h) } }
            .sorted { tones[$0].weight != tones[$1].weight ? tones[$0].weight > tones[$1].weight : $0 < $1 }
            .map { accentWord && $0 == mostChromatic ? "\(names[$0]) accent" : names[$0] }
    }

    /// "a", "a and b", "a, b and c".
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        // Safe: reached only when items.count > 1.
        return items.dropLast().joined(separator: ", ") + " and " + items.last!
    }

    /// The industry's usual hues as swatches: each arc's middle at the industry's usual lightness and chroma.
    static func conventionalSwatches(_ targets: TopicTargets, data: TopicData) -> [RGBA] {
        guard let id = targets.industry, let entry = data.industries.first(where: { $0.id == id }) else { return [] }
        let L = entry.conventionalAxes[.key]?.ideal ?? Axis.key.neutralPoint
        let C = entry.conventionalAxes[.chroma]?.ideal ?? Axis.chroma.neutralPoint
        return entry.conventionalHues.prefix(KMetrics.Topic.maxSwatches).map { arc in
            var to = arc.to
            if to < arc.from { to += 360 }
            let h = ((arc.from + to) / 2).truncatingRemainder(dividingBy: 360)
            let hex = OKLCH(L: L, C: C, h: h).mapped(to: .sRGB).hex
            let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
            return RGBA(v)
        }
    }

    /// The category line in the lens bar, from the industry's summary.
    static func categoryLine(_ targets: TopicTargets, result: TopicResult, data: TopicData) -> String? {
        guard let id = targets.industry, let entry = data.industries.first(where: { $0.id == id }) else { return nil }
        // B29: the category's name where it has one ("Mountains usually look like …"), else the word typed.
        if let title = entry.title { return "\(title) usually look like \(entry.summary)." }
        let word = display(id, parse: result.parse)
        return "\(word.prefix(1).uppercased() + word.dropFirst()) usually looks like \(entry.summary)."
    }
}

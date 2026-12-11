import Foundation
import KoppsaEngine
import KoppsaWallpaper

/// K6 (doc 10 5.6; screens 92 and 93): Describe it. A pill in the editor's header (⌘J) opens a field under it; the
/// words are marked 150 ms after the last key with the built-in words; Return reads the text (the on-device model
/// where it runs, else the built-in words) and applies the intent as one undo step; the row then shows what
/// changed until any other edit or Esc collapses it back to the pill.
@Observable @MainActor final class WallpaperDescribeModel {
    typealias M = KMetrics.Wallpaper

    /// The applied state (screen 93).
    struct Applied: Equatable {
        /// The form the wallpaper has now.
        let form: String
        /// What changed, joined with " · " in mono ("softness 0.90 · grain 0.30 medium · blend Soft").
        let changes: [String]
        let paletteName: String
        /// The recipe right after it; any other change collapses the row.
        let recipe: WallpaperRecipe
        /// Describe it: colour requests. What changed, as one sentence ("Tones set to purple and blue.").
        var summary: String = ""
    }

    /// The field row is open (else the pill).
    private(set) var isOpen = false
    private(set) var text = ""
    /// The words as marked, for the text shown (nil until the first marking after a key).
    private(set) var marks: WallpaperWordsResult?
    /// The model is reading the text (the quiet progress state).
    private(set) var running = false
    /// Describe it: never silent. Why the last Return changed nothing, said in the line under the field.
    enum Failure: Equatable, Sendable {
        /// The on-device model is not available and the built-in words found nothing to change.
        case unavailable
        /// The request failed, gave nothing usable or ran past `timeout`.
        case nothing

        var message: String {
            switch self {
            case .unavailable: "Describe it needs Apple Intelligence, which isn’t available on this Mac right now."
            case .nothing: "Couldn’t make a wallpaper from that. Try other words."
            }
        }
    }

    /// The last Return changed nothing: the line says why (until the next key, Return or close).
    private(set) var failure: Failure?
    /// Return found nothing to change.
    var nothingUnderstood: Bool { failure != nil }
    private(set) var applied: Applied?
    /// The field takes the keyboard when it opens.
    var focusRequest = 0

    @ObservationIgnored weak var editor: WallpaperEditorModel?
    /// The built-in words in a test host (tests give the model path a fake).
    @ObservationIgnored var describer: any WallpaperDescriber = WallpaperDescribers.preferred(
        forceKeyword: AppServices.isTesting
            || UserDefaults.standard.bool(forKey: WallpaperDescribers.forceKeywordDefaultsKey))
    @ObservationIgnored var words: WallpaperWords = .shared
    @ObservationIgnored var markDelay: Double = M.describeMarkDelay
    /// The on-device model cannot run on this Mac now (no Apple Intelligence, switched off or still downloading),
    /// so the built-in words read the text; the hidden keyword setting and the test host do not count.
    @ObservationIgnored var modelUnavailable = !AppServices.isTesting
        && !UserDefaults.standard.bool(forKey: WallpaperDescribers.forceKeywordDefaultsKey)
        && !WallpaperDescribers.modelAvailable
    /// The whole request ends here: cancelled, and the line says so.
    @ObservationIgnored var timeout: Double = M.describeTimeout
    @ObservationIgnored private(set) var markTask: Task<Void, Never>?
    @ObservationIgnored private var runTask: Task<Void, Never>?

    /// The right of the field: which engine reads the text.
    var engineLabel: String { describer.engine.rawValue }

    static let hint = "Try words about mood, texture or shape, like calm, grainy or waves"
    static let scope = "Changes form, layout and finish. The palette stays."
    /// The field's hint text while the request runs.
    static let busy = "Making it…"

    // MARK: Open and close

    /// ⌘J or the pill: opens the field (again: focuses it).
    func open() {
        isOpen = true
        focusRequest += 1
    }

    /// ⌘J toggles: it closes an open row.
    func toggle() { if isOpen { close() } else { open() } }

    /// Esc, or any other edit after an applied change: back to the pill. The text stays for next time.
    func close() {
        isOpen = false
        applied = nil
        failure = nil
        runTask?.cancel()
        running = false
    }

    // MARK: Typing

    /// A key in the field: the words are marked once the keys pause for 150 ms. Typing again after an applied
    /// change goes back to the typing state.
    func textChanged(_ new: String) {
        guard new != text else { return }
        text = new
        applied = nil
        failure = nil
        markTask?.cancel()
        let delay = markDelay
        markTask = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            self?.markNow()
        }
    }

    /// Marks the words of the text as it is now.
    func markNow() {
        marks = text.isEmpty ? nil : words.parse(text)
    }

    /// The line under the field: "5 words understood · lake is not in the vocabulary, ignored", or the hint.
    var summary: (understood: String?, unknown: [String]) {
        guard failure == nil, let m = marks, m.text == text, !m.understood.isEmpty else { return (nil, []) }
        let n = m.understood.count
        return ("\(n) \(n == 1 ? "word" : "words") understood", Self.unique(m.unknown))
    }

    /// "is not" or "are not", after the unknown words.
    static func unknownTail(_ count: Int) -> String {
        count == 1 ? " is not in the vocabulary, ignored" : " are not in the vocabulary, ignored"
    }

    /// "lake", "lake and pier", "lake, pier and boat".
    static func list(_ words: [String]) -> String {
        guard words.count > 1 else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + (words.last ?? "")
    }

    private static func unique(_ words: [String]) -> [String] {
        var seen = Set<String>()
        return words.filter { seen.insert($0).inserted }
    }

    // MARK: Return

    /// Return: reads the text and applies the intent as one step. Nothing understood: the hint, nothing changes.
    /// Describe it: never silent. Every Return ends in the applied row or a line saying why nothing changed; the
    /// request is cancelled at `timeout`, and the field is usable again whatever happened.
    func submit() {
        guard !running, applied == nil else { return }
        let text = self.text
        failure = nil
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let editor else {
            failure = .nothing
            return
        }
        markTask?.cancel()
        markNow()
        let tones = Self.tones(of: editor)
        running = true
        let timeout = self.timeout
        runTask = Task { [weak self, describer] in
            let intent: WallpaperIntent?
            do {
                intent = try await Deadline.race(timeout, timeout: { CancellationError() }) {
                    await describer.interpret(text, tones: tones)
                }
            } catch {
                intent = nil
            }
            guard let self, !Task.isCancelled else { return }
            // Audit 1, S14: the request is over whatever happened to the text, so Return works again.
            self.running = false
            self.focusRequest += 1
            guard self.text == text else { return }
            guard let intent else {
                self.failure = .nothing
                return
            }
            self.finish(intent, tones: tones)
        }
    }

    /// Waits for the running request (tests).
    func settle() async { await runTask?.value }

    private func finish(_ intent: WallpaperIntent, tones: [IntentTone]) {
        guard let editor else { return }
        let words = intent.usedWords
        var intent = intent
        intent.usedWords = []
        guard !intent.isEmpty, let palette = editor.formPalette else {
            failure = modelUnavailable && describer.engine == .words ? .unavailable : .nothing
            return
        }
        intent.usedWords = words
        let aspect = WallpaperDisplay.aspect(editor.display)
        // One undo step, and none when the request asks for what the wallpaper already is.
        guard let next = try? IntentMapper.apply(intent, to: editor.recipe, palette: palette, aspect: aspect) else {
            failure = .nothing
            return
        }
        if next != editor.recipe { editor.apply { $0 = next } }
        applied = Applied(form: editor.recipe.form.title, changes: IntentMapper.changes(intent, tones: tones),
                          paletteName: editor.paletteName.isEmpty ? "frozen colours" : editor.paletteName,
                          recipe: editor.recipe, summary: IntentMapper.summary(intent, tones: tones))
    }

    /// Undo in the applied row (⌘Z): the step goes; the row goes back to the pill.
    func undo() {
        editor?.undo()
        close()
    }

    /// Every change of the recipe: one that is not the applied one collapses the applied row.
    func recipeChanged(_ recipe: WallpaperRecipe) {
        guard let applied, recipe != applied.recipe else { return }
        close()
    }

    static func tones(of editor: WallpaperEditorModel) -> [IntentTone] {
        guard let table = try? ToneTable(recipe: editor.recipe, palette: editor.palette) else { return [] }
        return IntentTone.of(table)
    }
}

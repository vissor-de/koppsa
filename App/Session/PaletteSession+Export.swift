import AppKit
import Foundation
import KoppsaStore
import KoppsaTokens

// MARK: Models (screens 21, 63, 64 and 65)

/// What Export shows: the setup being edited, the preset it came from, and what the preview reads.
/// One Export settings change, for ⌘Z: the setup before it (audit 1, S11).
struct ExportSettingsStep: Hashable, Sendable {
    let name: String
    let state: ExportState
    /// Audit 2, I20 (decided): a deleted preset this step puts back in palette.json (undo of Delete preset).
    var restores: ExportPreset? = nil
    /// The preset this step deletes again (redo of Delete preset).
    var removes: UUID? = nil
}

struct ExportState: Hashable, Sendable {
    /// The formats and options as set now.
    var draft: ExportPreset
    /// The saved preset the draft belongs to; nil before one is saved.
    var presetID: UUID?
    /// The last options every exporter accepted: the preview shows these while an option is invalid.
    var lastValid: ExportPreset
    /// The format whose file the preview shows.
    var format: ExportFormat = .css
    /// The file shown, for a format with more than one (Design Tokens JSON).
    var file: String?
}

/// One row of screen 21's format list.
struct ExportFormatRow: Hashable, Sendable, Identifiable {
    var id: ExportFormat { format }
    let format: ExportFormat
    /// "CSS custom properties".
    let title: String
    /// "koppsa-tokens.css", "3 files, DTCG 2025.10".
    let detail: String
    let on: Bool
    /// Its file is the one previewed.
    let selected: Bool
}

struct ExportPresetItem: Hashable, Sendable, Identifiable {
    let id: UUID
    let name: String
}

/// Screen 21: the heading line, the format list, the preview and the inspector's preset and options.
/// A file tab: the file's name and the format it belongs to.
struct ExportTab: Hashable, Sendable, Identifiable {
    let file: String
    let format: ExportFormat
    var id: String { file }
}

struct ExportScreen: Hashable, Sendable {
    /// "4 formats, 6 files, 16 tokens".
    let summary: String
    let rows: [ExportFormatRow]
    let format: ExportFormat
    /// The selected format's files, for the file switcher.
    let files: [String]
    /// The file tabs (E71): the selected format's files; a format of one file shows the first file of each
    /// checked code format beside its own, as screen 21 draws the CSS view (at most three).
    var tabs: [ExportTab] = []
    let file: String
    /// Exactly as exported.
    let contents: String
    /// The exporter's message when an option is refused; the preview then shows the last valid output.
    let error: String?
    /// "Choose at least one format." with nothing checked (doc 06 4.9).
    let hint: String?
    /// The saved preset's name; nil before one is saved.
    let presetName: String?
    let presets: [ExportPresetItem]
    let options: ExportPreset
    /// The folder as shown ("~/Sites/…"); nil before one is chosen.
    let destination: String?
    /// Off with no format or no folder.
    let canExport: Bool
    /// "Export 6 files".
    let exportTitle: String
    /// Under the button, in the hint style: why the last export wrote nothing.
    let message: String?
}

// MARK: Session

extension PaletteStore {
    /// Updates a preset's setup, keeping what the store knows about its exports (folder, files written, last export),
    /// so an option change never puts back older export records.
    func updatePreset(_ preset: ExportPreset, keepingExportOf paletteID: UUID) throws {
        var p = preset
        if let current = try load(paletteID).presets.first(where: { $0.id == preset.id }) {
            p.destinationBookmark = current.destinationBookmark
            p.destinationPath = current.destinationPath
            p.lastWritten = current.lastWritten
            p.lastExport = current.lastExport
            p.replacesKoppsaFiles = current.replacesKoppsaFiles
        }
        try updatePreset(p, in: paletteID)
    }
}

extension PaletteSession {
    /// The draft before any preset is saved. Its ID is never stored: saving gives the preset a new one.
    // Safe: a constant, well-formed UUID literal.
    nonisolated static let unsavedPresetID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    nonisolated static func formatTitle(_ format: ExportFormat) -> String {
        switch format {
        case .css: "CSS custom properties"
        case .tailwind: "Tailwind v4"
        case .dtcg: "Design Tokens JSON"
        case .markdown: "colors.md"
        }
    }

    nonisolated static func formatDetail(_ format: ExportFormat) -> String {
        switch format {
        case .css: CSSExporter.fileName
        case .tailwind: TailwindExporter.fileName
        case .dtcg: "\(DTCGExporter.fileNames.count) files, DTCG 2025.10"
        case .markdown: "For Claude Code and other AI tools"
        }
    }

    nonisolated static func fileCount(_ format: ExportFormat) -> Int { format == .dtcg ? DTCGExporter.fileNames.count : 1 }

    /// The setup shown: the edited one, else the palette's last used preset, else its first, else every format with
    /// Settings' Export defaults (screen 21 draws all four on; screen 31).
    var exportState: ExportState {
        if let exportStored { return exportStored }
        let presets = document?.presets ?? []
        let preset = presets.first { $0.id == document?.lastPresetID } ?? presets.first
        let draft = preset ?? settings.exportDraft(id: Self.unsavedPresetID)
        return ExportState(draft: draft, presetID: preset?.id, lastValid: draft)
    }

    var exportDraft: ExportPreset { exportState.draft }

    /// Where the folder chooser opens: the palette's last folder, else Settings' default folder.
    var exportChooserStart: URL {
        exportDraft.destinationPath.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? settings.exportFolderURL
    }
    var exportPresetID: UUID? { exportState.presetID }
    var exportFormat: ExportFormat { exportState.format }

    /// The app version from the bundle, the palette's name and today's date (doc 05 8's header).
    var exportContext: ExportContext {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return ExportContext(appVersion: version, paletteName: palette?.name ?? "", date: formatter.string(from: Date()))
    }

    /// One format's files from the real exporters.
    func exportFiles(_ format: ExportFormat, _ preset: ExportPreset, _ system: TokenSystem) throws -> [ExportFile] {
        var p = preset
        p.formats = [format]
        // The format's own files: koppsa-export.json is written with them but not previewed as one of them.
        return try ExportWriter.files(for: p, tokens: system, context: exportContext)
            .filter { $0.name != ExportWriter.presetFileName }
    }

    /// The first exporter message for these options, checking every format; nil when all accept them.
    func exportError(_ preset: ExportPreset, _ system: TokenSystem) -> String? {
        for format in ExportFormat.allCases {
            do {
                _ = try exportFiles(format, preset, system)
            } catch let e as TokenError {
                return e.message
            } catch {
                return String(describing: error)
            }
        }
        return nil
    }

    var exportScreen: ExportScreen? {
        guard let system = shownTokens else { return nil }
        let state = exportState, draft = state.draft
        let error = exportError(draft, system)
        let source = error == nil ? draft : state.lastValid
        let files = (try? exportFiles(state.format, source, system)) ?? []
        let shown = files.first { $0.name == state.file } ?? files.first
        // koppsa-export.json goes with any format (E80).
        let n = draft.formats.count, fileTotal = draft.formats.map(Self.fileCount).reduce(0, +) + (n > 0 ? 1 : 0)
        let summary = "\(n) format\(n == 1 ? "" : "s"), \(fileTotal) file\(fileTotal == 1 ? "" : "s"), "
            + "\(system.semantic.count) tokens"
        let rows = ExportFormat.allCases.map {
            ExportFormatRow(format: $0, title: Self.formatTitle($0), detail: Self.formatDetail($0),
                            on: draft.formats.contains($0), selected: $0 == state.format)
        }
        var tabs = files.map { ExportTab(file: $0.name, format: state.format) }
        if files.count == 1 {
            let others = draft.formats.filter { $0 != state.format && $0 != .markdown }.compactMap { f in
                (try? exportFiles(f, source, system))?.first.map { ExportTab(file: $0.name, format: f) }
            }
            tabs = Array((tabs + others).prefix(Self.maxTabs))
        }
        return ExportScreen(summary: summary, rows: rows, format: state.format, files: files.map(\.name), tabs: tabs,
                            file: shown?.name ?? "", contents: shown?.contents ?? "", error: error,
                            // Audit 2, I67: a disabled Export says why.
                            hint: draft.formats.isEmpty ? "Choose at least one format."
                                : draft.destinationBookmark == nil ? "Choose a destination folder." : nil,
                            presetName: state.presetID == nil ? nil : draft.name,
                            presets: (document?.presets ?? []).map { ExportPresetItem(id: $0.id, name: $0.name) },
                            options: draft,
                            destination: draft.destinationPath.map(Self.displayPath),
                            canExport: !draft.formats.isEmpty && draft.destinationBookmark != nil && state.presetID != nil,
                            exportTitle: "Export \(fileTotal) file\(fileTotal == 1 ? "" : "s")",
                            message: exportMessage)
    }

    // MARK: Formats and files

    func selectExportFormat(_ format: ExportFormat) {
        var s = exportState
        s.format = format
        s.file = nil
        exportStored = s
    }

    /// Screen 21's CSS view draws three tabs.
    nonisolated static let maxTabs = 3

    /// A tab: its file, switching to its format first when it is another format's (E71).
    func selectExportTab(_ tab: ExportTab) {
        if tab.format != exportState.format { selectExportFormat(tab.format) }
        selectExportFile(tab.file)
    }

    func selectExportFile(_ name: String) {
        var s = exportState
        s.file = name
        exportStored = s
    }

    func setExportFormat(_ format: ExportFormat, on: Bool) {
        updateExport("Export format") { p in
            p.formats = on ? p.formats + [format] : p.formats.filter { $0 != format }
        }
    }

    /// Copy: the file shown, exactly as exported.
    func copyExportFile() {
        guard let screen = exportScreen, !screen.file.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.setString(screen.contents, forType: .string)
        // Doc 07 7.2: a brief confirmation. Audit 2, I66 (decided): the one Copied toast, no swatch (no colour).
        copied = CopiedNote(text: screen.file)
    }

    // MARK: Options (screen 21's inspector, shared by the formats that have each option)

    /// Dark mode switch: CSS, Tailwind and colors.md's rule.
    func setExportDarkSwitch(_ value: DarkSwitch) {
        updateExport("Dark mode switch") { p in
            p.css.darkSwitch = value
            p.tailwind.darkSwitch = value
            p.markdown.css.darkSwitch = value
        }
    }

    /// Attribute: the dark selector for CSS, Tailwind and colors.md.
    func setExportDarkSelector(_ value: String) {
        updateExport("Dark selector") { p in
            p.css.darkSelector = value
            p.tailwind.darkSelector = value
            p.markdown.css.darkSelector = value
        }
    }

    /// Ramps, All steps or Only used: CSS and colors.md (Tailwind has no such option, doc 05 8.2).
    func setExportOnlyStepsInUse(_ value: Bool) {
        updateExport("Steps") { p in
            p.css.onlyStepsInUse = value
            p.markdown.css.onlyStepsInUse = value
        }
    }

    /// Colour format: hex, oklch or both, for every format (doc 05 8).
    func setExportColorFormat(_ value: ColorFormat) {
        updateExport("Colour format") { p in p.colorFormat = value }
    }

    /// The CSS variable prefix (doc 05 8.1). No Export screen draws a control for it.
    func setExportPrefix(_ value: String) {
        updateExport("Prefix") { p in
            p.css.prefix = value
            p.markdown.css.prefix = value
        }
    }

    private func updateExport(_ name: String, _ change: (inout ExportPreset) -> Void) {
        var s = exportState
        change(&s.draft)
        guard s.draft != exportState.draft else { return }
        if let system = shownTokens, exportError(s.draft, system) == nil { s.lastValid = s.draft }
        // Audit 1, S11: Export settings keep their own history, per palette.
        if let id = document?.id {
            exportUndo[id, default: []].append(ExportSettingsStep(name: name, state: exportState))
            exportRedo[id] = []
        }
        storeExport(s)
    }

    // MARK: Export settings undo (audit 1, S11)

    var exportUndoName: String? { document.flatMap { exportUndo[$0.id]?.last?.name } }
    var exportRedoName: String? { document.flatMap { exportRedo[$0.id]?.last?.name } }

    /// ⌘Z on the Export stage: the setup before the last option changed.
    @discardableResult func undoExportSettings() -> Bool {
        guard let id = document?.id, let step = exportUndo[id]?.popLast() else { return false }
        exportRedo[id, default: []].append(ExportSettingsStep(name: step.name, state: exportState,
                                                              removes: step.restores?.id))
        // Audit 2, I20 (decided): undoing Delete preset puts the preset back first, then shows it.
        if let preset = step.restores {
            enqueuePresetWork { store, paletteID in try await store.addPreset(preset, to: paletteID) }
        }
        storeExport(step.state)
        return true
    }

    /// ⇧⌘Z on the Export stage.
    @discardableResult func redoExportSettings() -> Bool {
        guard let id = document?.id, let step = exportRedo[id]?.popLast() else { return false }
        let restores = step.removes.flatMap { removed in document?.presets.first { $0.id == removed } }
        exportUndo[id, default: []].append(ExportSettingsStep(name: step.name, state: exportState, restores: restores))
        if let removed = step.removes {
            enqueuePresetWork { store, paletteID in try await store.removePreset(removed, from: paletteID) }
        }
        storeExport(step.state)
        return true
    }

    /// The setup shown, and its preset written when it has one.
    private func storeExport(_ s: ExportState) {
        exportStored = s
        // A saved preset keeps the last valid setup.
        if let id = s.presetID {
            var stored = s.lastValid
            stored.name = s.draft.name
            stored = Self.withID(stored, id)
            let preset = stored
            enqueuePresetWork { store, paletteID in try await store.updatePreset(preset, keepingExportOf: paletteID) }
        }
    }

    // MARK: Presets (doc 05 9)

    /// Waits until every preset write so far has finished.
    func exportSettled() async {
        while let t = exportTask {
            _ = await t.value
            if exportTask == t { break }
        }
    }

    /// Save the current setup under a name: a new preset in palette.json. Nil when saved, else the store's message.
    func saveExportPreset(_ name: String) async -> String? {
        let s = exportState
        let id = UUID()
        var preset = Self.withID(s.lastValid, id)
        preset.name = name
        preset.lastWritten = []
        preset.lastExport = nil
        let adding = preset
        if let error = await presetWork({ store, paletteID in try await store.addPreset(adding, to: paletteID) }) {
            return error
        }
        let saved = document?.presets.first { $0.id == id }
        var next = exportState
        next.presetID = id
        next.draft = Self.withID(next.draft, id)
        next.draft.name = saved?.name ?? name
        next.lastValid = Self.withID(next.lastValid, id)
        next.lastValid.name = next.draft.name
        exportStored = next
        return nil
    }

    /// Shows a saved preset's setup.
    func selectExportPreset(_ id: UUID) {
        guard let preset = document?.presets.first(where: { $0.id == id }) else { return }
        let s = exportState
        exportStored = ExportState(draft: preset, presetID: id, lastValid: preset, format: s.format, file: s.file)
    }

    func renameExportPreset(_ name: String) async -> String? {
        guard let id = exportPresetID, var preset = document?.presets.first(where: { $0.id == id }) else { return nil }
        preset.name = name
        let renamed = preset
        if let error = await presetWork({ store, paletteID in try await store.updatePreset(renamed, keepingExportOf: paletteID) }) {
            return error
        }
        var s = exportState
        s.draft.name = document?.presets.first { $0.id == id }?.name ?? name
        s.lastValid.name = s.draft.name
        exportStored = s
        return nil
    }

    /// Deletes the shown preset; its setup stays on screen, unsaved.
    func deleteExportPreset() async -> String? {
        guard let id = exportPresetID else { return nil }
        let before = exportState
        let deleted = document?.presets.first { $0.id == id }
        if let error = await presetWork({ store, paletteID in try await store.removePreset(id, from: paletteID) }) {
            // Audit 2, I20: never silent.
            toastCenter.push(.message(Self.deletePresetFailed), kind: .error)
            return error
        }
        var s = exportState
        s.presetID = nil
        s.draft = Self.withID(s.draft, Self.unsavedPresetID)
        s.draft.name = ""
        s.lastValid = Self.withID(s.lastValid, Self.unsavedPresetID)
        s.lastValid.name = ""
        // Audit 2, I20 (decided): ⌘Z brings the preset back, through the export settings' own history.
        if let paletteID = document?.id, let deleted {
            exportUndo[paletteID, default: []].append(ExportSettingsStep(name: Self.deletePresetStep, state: before,
                                                                         restores: deleted))
            exportRedo[paletteID] = []
        }
        exportStored = s
        return nil
    }

    static let deletePresetStep = "Delete preset"
    static let deletePresetFailed = "Couldn’t delete the preset"

    nonisolated static func withID(_ p: ExportPreset, _ id: UUID) -> ExportPreset {
        var out = ExportPreset(id: id, name: p.name, formats: p.formats, css: p.css, tailwind: p.tailwind, dtcg: p.dtcg,
                               markdown: p.markdown, destinationBookmark: p.destinationBookmark,
                               destinationPath: p.destinationPath, lastWritten: p.lastWritten, lastExport: p.lastExport)
        out.colorFormat = p.colorFormat
        return out
    }

    /// Runs a store change after the pending saves, then takes the stored presets into the open document; nil when
    /// done, else the store's message.
    func presetWork(_ work: @escaping @Sendable (PaletteStore, UUID) async throws -> Void) async -> String? {
        await enqueuePresetWork(work).value
    }

    /// Takes the presets and last preset as stored into the open document.
    func takeStoredPresets(_ store: PaletteStore, _ paletteID: UUID) async {
        guard let stored = try? await store.load(paletteID), openID == paletteID, var doc = document else { return }
        doc.presets = stored.presets
        doc.lastPresetID = stored.lastPresetID
        document = doc
        // A change noted meanwhile carries the document without them: hand the autosaver this one.
        if saveState != .saved { note(doc, []) }
    }

    @discardableResult
    func enqueuePresetWork(_ work: @escaping @Sendable (PaletteStore, UUID) async throws -> Void) -> Task<String?, Never> {
        let previous = exportTask
        let task = Task { [weak self] () -> String? in
            _ = await previous?.value
            guard let self, let env = self.environment, let paletteID = self.openID else { return nil }
            // Pending saves first, so a save of the document never writes older presets over these.
            await self.flush()
            do {
                try await work(env.store, paletteID)
            } catch {
                return (error as? StoreError)?.message ?? String(describing: error)
            }
            await self.takeStoredPresets(env.store, paletteID)
            return nil
        }
        exportTask = task
        return task
    }
}

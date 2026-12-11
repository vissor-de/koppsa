import AppKit
import Foundation
import KoppsaStore
import KoppsaTokens

// MARK: Models (screens 22, 28 and 35)

/// Export's dialog over the window.
enum ExportFlow: Hashable {
    /// Screen 22: files already there that Koppsa may not simply replace.
    case conflicts(ExportConflictModel)
    /// Screen 28.
    case done(ExportDoneModel)
    /// Screen 35: the folder is gone or its access ran out.
    case folderError(ExportFolderErrorModel)
}

struct ExportConflictRow: Hashable, Identifiable {
    var id: String { name }
    let name: String
    /// Lines the new version adds and removes against the file there: "+6 −2".
    let diff: String
}

/// Screen 22.
struct ExportConflictModel: Hashable {
    /// "1 of 6 files already exist".
    let title: String
    /// "In <folder>. <why, per file>. Overwrite, or save the new version next to it?"
    let subtitle: String
    let rows: [ExportConflictRow]
    /// "Replace 1 file".
    let replaceTitle: String
    let presetID: UUID
    let plan: ExportPlan
    /// Some file listed carries Koppsa's header: screen 22's "Don't ask again for files Koppsa wrote" shows (E83).
    var offersDontAskAgain = false
}

struct ExportDoneRow: Hashable, Identifiable {
    enum Status: Hashable { case written, unchanged, skipped }
    var id: String { name }
    /// The name written (a "save next to" file under its new name).
    let name: String
    /// "CSS", "Tailwind v4", "DTCG primitives", "For AI tools".
    let kind: String
    /// "6.8 KB".
    let size: String
    let status: Status
    let isMarkdown: Bool
}

/// Screen 28.
struct ExportDoneModel: Hashable {
    /// "6 files exported", or "1 of 6 files exported" when some were unchanged or skipped.
    let title: String
    /// "Fuji dawn, 16 tokens, light and dark, in 0.1 s".
    let subtitle: String
    let rows: [ExportDoneRow]
    /// The folder as shown.
    let path: String
    let folder: URL
    let written: [String]
    let skipped: [String]
}

/// Screen 35.
struct ExportFolderErrorModel: Hashable {
    let title: String
    /// "Nothing was written. 0 of 6 files."
    let subtitle: String
    /// The folder as last chosen, shown.
    let path: String
    let body: String
    /// Where the folder chooser starts for "Choose folder again".
    let lastFolder: URL?
}

/// Export again's quiet confirmation (doc 06 4.9).
struct ExportToast: Hashable {
    let written: [String]
    /// "6 files to ~/Sites/lake-hours", "Nothing changed".
    let text: String
}

// MARK: Session

extension PaletteSession {
    /// The app version written into each file's header.
    var exportAppVersion: String { exportContext.appVersion }

    /// "~/…" for a folder in the home folder (the real one, not the sandbox container).
    nonisolated static func displayPath(_ path: String) -> String {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir.map { String(cString: $0) } } ?? NSHomeDirectory()
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// The system folder chooser: folders only, one, new folders allowed.
    static func openFolderPanel(_ start: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.directoryURL = start
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Export again works on an open palette.
    var canExportAgain: Bool { document != nil }

    // MARK: Destination

    /// Destination: the folder chooser; the folder's bookmark goes into the preset. With no preset saved yet, the
    /// setup is saved as one named after the folder.
    func chooseExportDestination() async {
        guard let folder = chooseFolder(exportChooserStart) else { return }
        _ = await setExportDestination(folder)
    }

    /// Puts a folder into the shown preset (saving one first if needed); false when that failed (the message shows).
    func setExportDestination(_ folder: URL) async -> Bool {
        guard let env = environment else { return false }
        exportMessage = nil
        let bookmark: Data
        do {
            bookmark = try env.bookmarks.makeBookmark(for: folder)
        } catch {
            exportMessage = "Koppsa can’t keep access to this folder. Choose another."
            return false
        }
        let path = folder.path
        var s = exportState
        s.draft.destinationBookmark = bookmark
        s.draft.destinationPath = path
        s.lastValid.destinationBookmark = bookmark
        s.lastValid.destinationPath = path
        exportStored = s
        guard let id = s.presetID else {
            if let error = await saveExportPreset(Self.presetName(for: folder, taken: document?.presets ?? [])) {
                exportMessage = error
                return false
            }
            return true
        }
        let error = await presetWork { store, paletteID in
            try await store.setDestination(bookmark: bookmark, path: path, preset: id, in: paletteID)
        }
        if let error { exportMessage = error }
        return error == nil
    }

    /// The folder's name, made unique among the presets ("Project 2"), at most 40 characters.
    nonisolated static func presetName(for folder: URL, taken: [ExportPreset]) -> String {
        let raw = folder.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = String((raw.isEmpty ? "Export" : raw).prefix(ExportPreset.nameLength.upperBound))
        let names = Set(taken.map { $0.name.lowercased() })
        if !names.contains(base.lowercased()) { return base }
        var n = 2
        while true {
            let suffix = " \(n)"
            let name = String(base.prefix(ExportPreset.nameLength.upperBound - suffix.count)) + suffix
            if !names.contains(name.lowercased()) { return name }
            n += 1
        }
    }

    // MARK: Export

    /// Export: writes when nothing is in conflict and shows done; otherwise the overwrite check.
    func exportNow() async {
        guard exportScreen?.canExport == true, let id = exportPresetID else { return }
        await runExport(presetID: id) { store, paletteID, version, resolver in
            try await store.export(paletteID: paletteID, presetID: id, appVersion: version, resolver: resolver)
        }
    }

    /// Export again (⇧⌘E): the last preset, from anywhere. Done is a quiet confirmation (the done dialog when Export
    /// is showing); conflicts or a missing folder open Export with the dialog; with no preset, Export opens.
    func exportAgain() async {
        guard canExportAgain else { return }
        await flush()
        await exportSettled()
        guard let id = document?.lastPresetID, document?.presets.contains(where: { $0.id == id }) == true else {
            show(.export)
            return
        }
        await runExport(presetID: id, quiet: stage != .export) { store, paletteID, version, resolver in
            try await store.export(paletteID: paletteID, presetID: id, appVersion: version, resolver: resolver)
        }
    }

    /// Screen 22's choice for every file listed: Replace (overwrite), Keep both (save next to it), or skip. With
    /// "Don't ask again" ticked, the preset replaces files with Koppsa's header from now on without asking (E83).
    func resolveExportConflicts(_ resolution: Resolution, dontAskAgain: Bool) async {
        guard case .conflicts(let m) = exportFlow else { return }
        if dontAskAgain, m.offersDontAskAgain { _ = await setReplacesKoppsaFiles(true, presetID: m.presetID) }
        await resolveExportConflicts(resolution)
    }

    /// The preset's "Don't ask again for files Koppsa wrote", stored with the preset.
    func setReplacesKoppsaFiles(_ on: Bool, presetID: UUID) async -> String? {
        guard var preset = document?.presets.first(where: { $0.id == presetID }) else { return nil }
        preset.replacesKoppsaFiles = on
        let stored = preset
        let error = await presetWork { store, paletteID in try await store.updatePreset(stored, in: paletteID) }
        if let env = environment, let id = openID { await takeStoredPresets(env.store, id) }
        return error
    }

    /// Screen 22's choice for every file listed: Replace (overwrite), Keep both (save next to it), or skip.
    func resolveExportConflicts(_ resolution: Resolution) async {
        guard case .conflicts(let m) = exportFlow else { return }
        let all = Dictionary(m.plan.items.filter { if case .conflict = $0.action { true } else { false } }
            .map { ($0.file.name, resolution) }, uniquingKeysWith: { a, _ in a })
        await resolveExportConflicts(all)
    }

    /// A choice per file. Nothing is written until every listed file has one.
    func resolveExportConflicts(_ resolutions: [String: Resolution]) async {
        guard case .conflicts(let m) = exportFlow else { return }
        await runExport(presetID: m.presetID, resolutions: resolutions, plan: m.plan) { store, paletteID, _, resolver in
            .done(try await store.performExport(paletteID: paletteID, presetID: m.presetID, plan: m.plan,
                                                resolutions: resolutions, resolver: resolver))
        }
    }

    /// Cancel, Done or esc: the dialog closes; nothing more is written.
    func closeExportFlow() { exportFlow = nil }

    /// Screen 35: choose the folder (again, or somewhere else), put it into the preset, and export.
    func chooseFolderAndRetry(startingAtLastFolder: Bool = true) async {
        guard case .folderError(let m) = exportFlow else { return }
        guard let folder = chooseFolder(startingAtLastFolder ? m.lastFolder : nil) else { return }
        exportFlow = nil
        let preset = exportPresetID
        guard await setExportDestination(folder), let id = preset ?? exportPresetID else { return }
        await runExport(presetID: id) { store, paletteID, version, resolver in
            try await store.export(paletteID: paletteID, presetID: id, appVersion: version, resolver: resolver)
        }
    }

    /// Show in Finder: the folder with the files listed selected.
    func showExportInFinder() {
        guard case .done(let m) = exportFlow else { return }
        revealInFinder(m.rows.map { m.folder.appendingPathComponent($0.name) })
    }

    /// Copy path: the folder's full path.
    func copyExportPath() {
        guard case .done(let m) = exportFlow else { return }
        pasteboard.clearContents()
        pasteboard.setString(m.folder.path, forType: .string)
    }

    // MARK: Running

    private typealias ExportRun = @Sendable (PaletteStore, UUID, String, any BookmarkResolver) async throws -> ExportAgainResult

    /// Pending saves and preset writes first, then the store's export inside its folder access; the stored presets
    /// come back into the document, and the result picks the dialog.
    private func runExport(presetID: UUID, quiet: Bool = false, resolutions: [String: Resolution] = [:],
                           plan: ExportPlan? = nil, _ run: @escaping ExportRun) async {
        guard let env = environment, let paletteID = openID, !isExporting else { return }
        isExporting = true
        defer { isExporting = false }
        exportMessage = nil
        exportToast = nil
        await flush()
        await exportSettled()
        let version = exportAppVersion
        let started = ContinuousClock.now
        let outcome: Result<ExportAgainResult, Error>
        do {
            outcome = .success(try await run(env.store, paletteID, version, env.bookmarks))
        } catch {
            outcome = .failure(error)
        }
        let elapsed = ContinuousClock.now - started
        await takeStoredPresets(env.store, paletteID)
        guard openID == paletteID, let doc = document,
              let preset = doc.presets.first(where: { $0.id == presetID }) else { return }
        // The setup shown follows the preset exported.
        syncShownPreset(preset)
        let files = (try? ExportWriter.files(for: preset, tokens: doc.tokens, context: exportContext)) ?? []
        switch outcome {
        case .success(.done(let result)):
            let done = doneModel(result, files: plan?.items.map(\.file) ?? files, resolutions: resolutions,
                                 tokens: doc.tokens.semantic.count, elapsed: elapsed)
            if quiet {
                exportToast = ExportToast(written: result.written, text: Self.toastText(done))
            } else {
                exportFlow = .done(done)
            }
        case .success(.needsResolution(let plan)):
            show(.export)
            exportFlow = .conflicts(conflictModel(plan, presetID: presetID, folder: preset.destinationPath ?? ""))
        case .failure(ExportError.destinationMissing):
            show(.export)
            exportFlow = .folderError(folderErrorModel(preset, total: files.count))
        case .failure(let error) where Self.isWriteDenied(error):
            // E85: macOS refused the write (permission, a locked or read-only folder): screen 35, as drawn.
            show(.export)
            exportFlow = .folderError(folderErrorModel(preset, total: files.count, denied: true))
        case .failure(let error):
            if quiet { show(.export) }
            exportFlow = nil
            exportMessage = (error as? ExportError)?.message ?? (error as? StoreError)?.message ?? error.localizedDescription
        }
    }

    /// The shown setup takes the stored preset (its folder and records), keeping the file previewed.
    private func syncShownPreset(_ preset: ExportPreset) {
        let s = exportState
        let draft = s.presetID == preset.id && s.draft != s.lastValid ? s.draft : preset
        var next = ExportState(draft: draft, presetID: preset.id, lastValid: preset, format: s.format, file: s.file)
        next.draft.destinationBookmark = preset.destinationBookmark
        next.draft.destinationPath = preset.destinationPath
        next.draft.lastWritten = preset.lastWritten
        next.draft.lastExport = preset.lastExport
        exportStored = next
    }

    // MARK: Models

    nonisolated static func kind(_ name: String) -> String {
        switch name {
        case CSSExporter.fileName: "CSS"
        case TailwindExporter.fileName: "Tailwind v4"
        case DTCGExporter.fileNames[0]: "DTCG primitives"
        case DTCGExporter.fileNames[1]: "DTCG light"
        case DTCGExporter.fileNames[2]: "DTCG dark"
        // Audit 3, D76 (screen 28).
        case ExportWriter.presetFileName: "Settings for re-export"
        default: "For AI tools"
        }
    }

    /// Kilobytes of 1000 bytes, one decimal: "6.8 KB".
    nonisolated static func size(_ bytes: Int) -> String {
        String(format: "%.1f KB", locale: Locale(identifier: "en_US_POSIX"), Double(bytes) / 1000)
    }

    nonisolated static func files(_ n: Int) -> String { "\(n) file\(n == 1 ? "" : "s")" }

    private func doneModel(_ result: ExportResult, files: [ExportFile], resolutions: [String: Resolution],
                           tokens: Int, elapsed: Duration) -> ExportDoneModel {
        var queue = result.written[...]
        let rows = files.map { file -> ExportDoneRow in
            let size = Self.size(file.contents.utf8.count)
            let kind = Self.kind(file.name), md = file.name == MarkdownExporter.fileName
            if result.skipped.contains(file.name) {
                return ExportDoneRow(name: file.name, kind: kind, size: size, status: .skipped, isMarkdown: md)
            }
            // Written in file order: this file's name, or its "save next to" name.
            if let next = queue.first, next == file.name || resolutions[file.name] == .saveNextTo {
                queue = queue.dropFirst()
                return ExportDoneRow(name: next, kind: kind, size: size, status: .written, isMarkdown: md)
            }
            return ExportDoneRow(name: file.name, kind: kind, size: size, status: .unchanged, isMarkdown: md)
        }
        let n = result.written.count, total = files.count
        let title = n == total ? "\(Self.files(n)) exported" : "\(n) of \(Self.files(total)) exported"
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let subtitle = "\(palette?.name ?? ""), \(tokens) tokens, light and dark, in "
            + String(format: "%.1f s", locale: Locale(identifier: "en_US_POSIX"), seconds)
        return ExportDoneModel(title: title, subtitle: subtitle, rows: rows, path: Self.displayPath(result.folder.path),
                               folder: result.folder, written: result.written, skipped: result.skipped)
    }

    nonisolated static func toastText(_ done: ExportDoneModel) -> String {
        done.written.isEmpty ? "Nothing changed in \(done.path)" : "\(files(done.written.count)) to \(done.path)"
    }

    /// Doc 06 4.9's sentence, one per file and reason, in the files' order.
    nonisolated static func reason(_ name: String, _ reason: ConflictReason) -> String {
        switch reason {
        case .editedSinceLastExport: "\(name) was changed since Koppsa last wrote it."
        case .notTracked: "\(name) has Koppsa’s header, but Koppsa has no record of writing it."
        case .notKoppsaFile: "\(name) was not written by Koppsa."
        }
    }

    private func conflictModel(_ plan: ExportPlan, presetID: UUID, folder: String) -> ExportConflictModel {
        let conflicts = plan.items.compactMap { item -> (PlanItem, ConflictReason)? in
            if case .conflict(let r) = item.action { return (item, r) }
            return nil
        }
        let n = conflicts.count
        let ending = n == 1 ? "Overwrite, or save the new version next to it?"
            : "Overwrite, or save the new versions next to them?"
        let subtitle = (["In \(Self.displayPath(folder))."] + conflicts.map { Self.reason($0.0.file.name, $0.1) } + [ending])
            .joined(separator: " ")
        let rows = conflicts.map { item, _ in
            ExportConflictRow(name: item.file.name, diff: Self.diff(old: item.disk.map { String(decoding: $0, as: UTF8.self) } ?? "",
                                                                    new: item.file.contents))
        }
        let koppsaFiles = conflicts.contains { $0.1 != .notKoppsaFile }
        return ExportConflictModel(title: "\(n) of \(Self.files(plan.items.count)) already exist", subtitle: subtitle,
                                   rows: rows, replaceTitle: "Replace \(Self.files(n))", presetID: presetID, plan: plan,
                                   offersDontAskAgain: koppsaFiles)
    }

    /// A write macOS refused: no permission, a read-only volume or a locked file (E85).
    nonisolated static func isWriteDenied(_ error: Error) -> Bool {
        // Audit 1, S22: the store keeps a refusal apart from other failures.
        if case StoreError.writeDenied = error { return true }
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain,
           [NSFileWriteNoPermissionError, NSFileWriteVolumeReadOnlyError, NSFileReadNoPermissionError].contains(e.code) {
            return true
        }
        if e.domain == NSPOSIXErrorDomain, [Int(EACCES), Int(EPERM), Int(EROFS)].contains(e.code) { return true }
        if let underlying = e.userInfo[NSUnderlyingErrorKey] as? Error { return isWriteDenied(underlying) }
        return false
    }

    /// Screen 35's sentence when access ran out (drawn), and its sentence when macOS refused the write.
    nonisolated static let folderAccessRanOut = "macOS gives Koppsa access only to folders you pick yourself. This folder "
        + "was moved or renamed since the last export, so the access ran out. Choose it once more and Koppsa remembers it again."
    nonisolated static let folderWriteDenied = "macOS did not let Koppsa write here: the folder or a file in it is locked "
        + "or read-only. Choose a folder you can write to, or change its permissions in Finder."

    private func folderErrorModel(_ preset: ExportPreset, total: Int, denied: Bool = false) -> ExportFolderErrorModel {
        let path = preset.destinationPath ?? ""
        return ExportFolderErrorModel(
            title: "Koppsa can’t write to this folder",
            subtitle: "Nothing was written. 0 of \(Self.files(total)).",
            path: Self.displayPath(path),
            body: denied ? Self.folderWriteDenied : Self.folderAccessRanOut,
            lastFolder: path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true).deletingLastPathComponent())
    }

    /// "+added −removed": lines of the new version not in the file there, and lines of the file there not kept, by
    /// the longest common run of lines.
    nonisolated static func diff(old: String, new: String) -> String {
        func lines(_ s: String) -> [Substring] {
            var l = s.split(separator: "\n", omittingEmptySubsequences: false)
            if l.last == "" { l.removeLast() }
            return l
        }
        let a = lines(old), b = lines(new)
        var row = [Int](repeating: 0, count: b.count + 1)
        for i in 0 ..< a.count {
            var previousDiagonal = 0
            for j in 0 ..< b.count {
                let above = row[j + 1]
                row[j + 1] = a[i] == b[j] ? previousDiagonal + 1 : max(row[j], above)
                previousDiagonal = above
            }
        }
        let common = row[b.count]
        return "+\(b.count - common) \u{2212}\(a.count - common)"
    }
}

extension PaletteStore {
    /// Puts a chosen folder into a preset, keeping the rest of it as stored.
    func setDestination(bookmark: Data, path: String, preset presetID: UUID, in paletteID: UUID) throws {
        guard var preset = try load(paletteID).presets.first(where: { $0.id == presetID }) else {
            throw ExportError.presetNotFound(presetID)
        }
        preset.destinationBookmark = bookmark
        preset.destinationPath = path
        try updatePreset(preset, in: paletteID)
    }
}

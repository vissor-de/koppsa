import Foundation
import KoppsaTokens

public struct ExportResult: Sendable, Hashable {
    /// Names written, in plan order (a "save next to" file under its new name).
    public let written: [String]
    public let skipped: [String]
    public let folder: URL
}

public enum ExportAgainResult: Sendable, Hashable {
    case done(ExportResult)
    /// Conflicts need the designer's choice; nothing was written.
    case needsResolution(ExportPlan)
}

extension PaletteStore {
    // MARK: - Presets

    /// Trimmed, 1 to 40 characters, unique in the palette ignoring case.
    func checkedPresetName(_ raw: String, in doc: PaletteDocument, excluding id: UUID) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ExportPreset.nameLength.contains(name.count) else { throw StoreError.invalidPresetName(raw) }
        let folded = name.lowercased()
        if doc.presets.contains(where: { $0.id != id && $0.name.lowercased() == folded }) {
            throw StoreError.duplicatePresetName(raw)
        }
        return name
    }

    static func normalised(_ preset: ExportPreset, name: String) -> ExportPreset {
        var p = preset
        p.name = name
        p.formats = ExportFormat.normalised(p.formats)
        p.lastWritten.sort { $0.name < $1.name }
        return p
    }

    func presetIndex(_ doc: PaletteDocument, _ presetID: UUID) throws -> Int {
        guard let i = doc.presets.firstIndex(where: { $0.id == presetID }) else {
            throw ExportError.presetNotFound(presetID)
        }
        return i
    }

    public func addPreset(_ preset: ExportPreset, to id: UUID) throws {
        var doc = try load(id)
        let name = try checkedPresetName(preset.name, in: doc, excluding: preset.id)
        if doc.presets.contains(where: { $0.id == preset.id }) { throw StoreError.alreadyExists(preset.id) }
        doc.presets.append(Self.normalised(preset, name: name))
        try save(doc)
    }

    public func updatePreset(_ preset: ExportPreset, in id: UUID) throws {
        var doc = try load(id)
        let i = try presetIndex(doc, preset.id)
        let name = try checkedPresetName(preset.name, in: doc, excluding: preset.id)
        doc.presets[i] = Self.normalised(preset, name: name)
        try save(doc)
    }

    public func removePreset(_ presetID: UUID, from id: UUID) throws {
        var doc = try load(id)
        doc.presets.remove(at: try presetIndex(doc, presetID))
        if doc.lastPresetID == presetID { doc.lastPresetID = nil }
        try save(doc)
    }

    public func setLastPreset(_ presetID: UUID?, for id: UUID) throws {
        var doc = try load(id)
        if let presetID { _ = try presetIndex(doc, presetID) }
        doc.lastPresetID = presetID
        try save(doc)
    }

    // MARK: - Exporting

    /// Palette name, the caller's app version and today in the store's time zone.
    func exportContext(_ doc: PaletteDocument, appVersion: String) -> ExportContext {
        let day = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().format(clock.now())
        return ExportContext(appVersion: appVersion, paletteName: doc.name, date: day)
    }

    /// The preset's folder, resolved without access yet. A missing or unresolvable bookmark is `destinationMissing`.
    func resolveFolder(_ doc: PaletteDocument, _ i: Int, _ resolver: some BookmarkResolver) throws -> (url: URL, stale: Bool) {
        guard let data = doc.presets[i].destinationBookmark,
              let (url, stale) = try? resolver.resolve(data) else { throw ExportError.destinationMissing }
        return (url, stale)
    }

    /// Inside the folder access: the folder must exist; a stale bookmark is recreated and put into the document (the
    /// caller saves it). Returns whether the bookmark was refreshed.
    func prepareFolder(_ doc: inout PaletteDocument, _ i: Int, _ folder: (url: URL, stale: Bool),
                       _ resolver: some BookmarkResolver) throws -> Bool {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.url.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw ExportError.destinationMissing
        }
        guard folder.stale, let fresh = try? resolver.makeBookmark(for: folder.url) else { return false }
        doc.presets[i].destinationBookmark = fresh
        doc.presets[i].destinationPath = folder.url.path
        return true
    }

    public func exportPlan(paletteID: UUID, presetID: UUID, appVersion: String,
                           resolver: some BookmarkResolver) throws -> ExportPlan {
        var doc = try load(paletteID)
        let i = try presetIndex(doc, presetID)
        let folder = try resolveFolder(doc, i, resolver)
        let context = exportContext(doc, appVersion: appVersion)
        var refreshed = false
        let plan = try resolver.access(folder.url) { () throws -> ExportPlan in
            refreshed = try prepareFolder(&doc, i, folder, resolver)
            let files = try ExportWriter.files(for: doc.presets[i], tokens: doc.tokens, context: context)
            return ExportWriter.plan(files: files, in: folder.url, preset: doc.presets[i])
        }
        if refreshed { try save(doc) }
        return plan
    }

    /// Writes a plan inside one access to the folder, then saves the preset and lastPresetID into palette.json.
    public func performExport(paletteID: UUID, presetID: UUID, plan: ExportPlan, resolutions: [String: Resolution],
                              resolver: some BookmarkResolver) throws -> ExportResult {
        var doc = try load(paletteID)
        let i = try presetIndex(doc, presetID)
        let folder = try resolveFolder(doc, i, resolver)
        let date = now()
        let out: (preset: ExportPreset, written: [String], skipped: [String])
        do {
            out = try resolver.access(folder.url) {
                _ = try prepareFolder(&doc, i, folder, resolver)
                return try ExportWriter.write(plan: plan, resolutions: resolutions, in: folder.url, preset: doc.presets[i],
                                              date: date, atomic: { try writeAtomically($0, to: $1) })
            }
        } catch let partial as ExportWriter.PartialWrite {
            doc.presets[i] = partial.preset
            try? save(doc)
            throw partial.underlying
        }
        doc.presets[i] = out.preset
        doc.lastPresetID = presetID
        try save(doc)
        return ExportResult(written: out.written, skipped: out.skipped, folder: folder.url)
    }

    /// Exports a preset inside one access to the folder: writes when nothing is in conflict (and sets it as the last
    /// preset), otherwise writes nothing and returns the plan for `performExport`.
    public func export(paletteID: UUID, presetID: UUID, appVersion: String,
                       resolver: some BookmarkResolver) throws -> ExportAgainResult {
        try export(try load(paletteID), presetID: presetID, appVersion: appVersion, resolver: resolver)
    }

    func export(_ loaded: PaletteDocument, presetID: UUID, appVersion: String,
                resolver: some BookmarkResolver) throws -> ExportAgainResult {
        var doc = loaded
        let i = try presetIndex(doc, presetID)
        let folder = try resolveFolder(doc, i, resolver)
        let context = exportContext(doc, appVersion: appVersion)
        let date = now()
        var refreshed = false
        typealias Written = (preset: ExportPreset, written: [String], skipped: [String])
        let outcome: (ExportPlan, Written?)
        do {
        outcome = try resolver.access(folder.url) { () throws -> (ExportPlan, Written?) in
            refreshed = try prepareFolder(&doc, i, folder, resolver)
            let preset = doc.presets[i]
            let files = try ExportWriter.files(for: preset, tokens: doc.tokens, context: context)
            let plan = ExportWriter.plan(files: files, in: folder.url, preset: preset)
            if plan.hasConflicts { return (plan, nil) }
            return (plan, try ExportWriter.write(plan: plan, resolutions: [:], in: folder.url, preset: preset, date: date,
                                                 atomic: { try writeAtomically($0, to: $1) }))
        }
        } catch let partial as ExportWriter.PartialWrite {
            // Audit 1, S22: the files already written are recorded as Koppsa's.
            doc.presets[i] = partial.preset
            try? save(doc)
            throw partial.underlying
        }
        guard let out = outcome.1 else {
            if refreshed { try save(doc) }
            return .needsResolution(outcome.0)
        }
        doc.presets[i] = out.preset
        doc.lastPresetID = presetID
        try save(doc)
        return .done(ExportResult(written: out.written, skipped: out.skipped, folder: folder.url))
    }

    /// Reruns the last preset: writes when nothing is in conflict, otherwise writes nothing and returns the plan.
    public func exportAgain(paletteID: UUID, appVersion: String, resolver: some BookmarkResolver) throws -> ExportAgainResult {
        let doc = try load(paletteID)
        guard let presetID = doc.lastPresetID else { throw ExportError.noLastPreset }
        return try export(doc, presetID: presetID, appVersion: appVersion, resolver: resolver)
    }
}

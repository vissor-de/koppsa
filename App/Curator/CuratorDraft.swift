import Foundation
import KoppsaEngine
import KoppsaLibrary
import os

/// One palette waiting in the intake queue (doc 04 10.2): its colours and what the curator has set so far. Only
/// colour values are kept; an image a draft came from stays where it is and only its file name is noted.
struct CuratorDraft: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    /// Queue order: drafts are listed by this, oldest first.
    var order: Int
    var palette: Palette
    /// The palette in the store it was sent from ("Send to curator"); sending it again updates this draft.
    var documentID: UUID?
    /// The image's file name, for the record.
    var imageName: String?
    var name: String
    var tags: FileTags
    var lens: [String: LensValue]
    var sourceKind: SourceKind
    var sourceNote: String
    /// The tone marked as the accent (doc 04 3).
    var accentToneID: UUID?
    /// B93: the palette id given when the draft entered the queue ("kp-0415"); shown in the queue and the editor and
    /// written on Accept. Nil until the repo's library has been read.
    var paletteID: String?

    init(id: UUID = UUID(), order: Int, palette: Palette, documentID: UUID? = nil, imageName: String? = nil,
         name: String, accentToneID: UUID?) {
        self.id = id
        self.order = order
        self.palette = palette
        self.documentID = documentID
        self.imageName = imageName
        self.name = name
        tags = FileTags()
        lens = [:]
        sourceKind = .original
        sourceNote = ""
        self.accentToneID = accentToneID
    }
}

/// The drafts on disk: one JSON file per draft in the app's own folder (Application Support/Koppsa/Curator/drafts),
/// never in the repo. Without a folder (under the test runner unless a test gives one) drafts live in memory only.
struct CuratorDraftStore: Sendable {
    static let log = Logger(subsystem: "de.vissor.koppsa", category: "curator")
    let folder: URL?

    /// Application Support/Koppsa/Curator/drafts; created on the first save.
    static func live() -> URL? {
        guard let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: false) else { return nil }
        return support.appendingPathComponent("Koppsa/Curator/drafts", isDirectory: true)
    }

    func load() -> [CuratorDraft] {
        guard let folder, let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }
        return urls.filter { $0.pathExtension == "json" }.compactMap { url in
            do {
                return try JSONDecoder().decode(CuratorDraft.self, from: Data(contentsOf: url))
            } catch {
                Self.log.error("Unreadable draft \(url.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
                return nil
            }
        }.sorted { $0.order != $1.order ? $0.order < $1.order : $0.id.uuidString < $1.id.uuidString }
    }

    func save(_ draft: CuratorDraft) {
        guard let folder else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(draft).write(to: Self.url(draft.id, in: folder), options: .atomic)
        } catch {
            Self.log.error("Cannot save draft: \(String(describing: error), privacy: .public)")
        }
    }

    func remove(_ id: UUID) {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: Self.url(id, in: folder))
    }

    private static func url(_ id: UUID, in folder: URL) -> URL { folder.appendingPathComponent("\(id.uuidString).json") }

    // MARK: Rejected drafts (audit 1, S9)

    /// Rejected drafts wait here, hidden, for 30 days: Reject never deletes a draft at once.
    var rejectedFolder: URL? { folder?.appendingPathComponent(".rejected", isDirectory: true) }

    /// Moves a draft to the hidden trash, dated `now` (its file's modification date).
    func trash(_ draft: CuratorDraft, now: Date = Date()) {
        guard let folder, let rejectedFolder else { return }
        do {
            try FileManager.default.createDirectory(at: rejectedFolder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let to = Self.url(draft.id, in: rejectedFolder)
            try encoder.encode(draft).write(to: to, options: .atomic)
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: to.path)
            try? FileManager.default.removeItem(at: Self.url(draft.id, in: folder))
        } catch {
            Self.log.error("Cannot keep the rejected draft: \(String(describing: error), privacy: .public)")
        }
    }

    /// The drafts in the hidden trash.
    func rejected() -> [CuratorDraft] {
        guard let rejectedFolder, let urls = try? FileManager.default.contentsOfDirectory(at: rejectedFolder,
                                                                                          includingPropertiesForKeys: nil)
        else { return [] }
        return urls.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(CuratorDraft.self, from: Data(contentsOf: $0)) }
    }

    /// Back in the queue: written to the drafts folder and taken out of the hidden trash.
    func restore(_ draft: CuratorDraft) {
        save(draft)
        guard let rejectedFolder else { return }
        try? FileManager.default.removeItem(at: Self.url(draft.id, in: rejectedFolder))
    }

    /// At launch, with Recently deleted's purge: rejected drafts 30 days old or more go for good.
    @discardableResult func purgeRejected(now: Date = Date(), days: Int = 30) -> Int {
        guard let rejectedFolder, let urls = try? FileManager.default.contentsOfDirectory(
            at: rejectedFolder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return 0 }
        var removed = 0
        for url in urls {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            guard now.timeIntervalSince(date) >= Double(days) * 86_400 else { continue }
            if (try? FileManager.default.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}

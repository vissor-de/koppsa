import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
import Observation

/// A tone card under the image (screen 10): name, hex, coverage, lightest first.
struct ImageToneCard: Identifiable, Hashable {
    let id: UUID
    let name: String
    let hex: String
    let coverage: String
    let weight: Double
    let lightness: Double
    let colour: OKLCH
}

/// A tone's pin on the image: the centre of its pixels, in 0...1 of the image's width and height.
struct ImagePin: Identifiable, Hashable {
    let id: UUID
    let position: CGPoint
    let colour: OKLCH
}

/// A tone's sample set by hand: where its dot sits (0...1 of the image, y down) and the colour read there.
struct ImageSample: Hashable, Sendable {
    var position: CGPoint
    var colour: OKLCH
}

/// The selected tone in the inspector (screen 10).
struct ImageToneDetail: Hashable {
    let id: UUID
    let heading: String
    let name: String
    let hex: String
    let colour: OKLCH
    let coverage: String
    let rank: String
    let lch: String
    let explanation: String
    let neighbours: [OKLCH]
    let locked: Bool
}

/// The unreadable state (screen 34).
struct ImageUnreadable: Hashable {
    let title: String
    let explanation: String
    let filePill: String
}

/// A recent image: a security-scoped bookmark kept in the defaults, resolved again when it is opened. `url` is nil
/// when the bookmark no longer resolves (the file was deleted).
struct RecentImage: Identifiable, Hashable {
    /// Audit 2, I31: known by its bookmark, not its place in the list, so a forgotten one never lends its picture.
    var id: Data { bookmark }
    let bookmark: Data
    let url: URL?
    let name: String
}

/// The area Pick spot and the dots read (screen 27): one pixel of the working copy, or the 5 x 5 square at the
/// 320 px analysis size (doc 02 4.8).
enum PickArea: Int, CaseIterable, Hashable, Sendable {
    case point
    case area

    var title: String { self == .point ? "1 px" : "5 px" }
}

/// What the pointer is over in pick mode (screen 27): the colour there and the nearest tone with its ΔE.
struct PickReadout: Hashable {
    let colour: OKLCH
    let hex: String
    let nearest: String?
    let deltaE: String?
}

/// The Image door (screens 09, 10, 27, 34): the file, its extraction, the tone count, the selected tone, locks,
/// and the recent images. Every tone, coverage and number comes from the engine.
@Observable @MainActor final class ImageDoorModel {
    enum State {
        case empty
        case extracting(URL)
        case result(ExtractionResult)
        case unreadable(UnreadableImage)
    }

    /// The tone counts the design draws (screen 09's segmented control, 3 to 7).
    static let toneRange = 3...7
    static let defaultToneCount = 5
    static let recentKey = "recentImages"
    static let recentCount = 4

    let service: ExtractionService
    let naming: Naming
    let defaults: UserDefaults

    private(set) var state: State = .empty
    private(set) var toneCount = defaultToneCount
    /// The two options on screen 09: include small accents, ignore near white.
    private(set) var options = ExtractionOptions()
    private(set) var selectedID: UUID?
    private(set) var recents: [RecentImage] = []
    /// Cluster indices the user locked.
    private(set) var lockedClusters: Set<Int> = []
    private var seed = ExtractionService.defaultSeed
    private var request = 0

    /// Samples moved by hand (a dragged dot or Pick spot), by tone: they replace the extraction's colour and pin.
    private(set) var samples: [UUID: ImageSample] = [:]
    /// Tones added with Pick spot when no tone was selected.
    private(set) var extras: [Tone] = []
    /// The dot being dragged: its live sample, not yet kept.
    private(set) var preview: (id: UUID, sample: ImageSample)?
    /// Pick spot is waiting for a click on the photo.
    private(set) var picking = false
    /// Samples kept (one per drag released or spot picked): the door's own count of changes.
    private(set) var edits = 0
    /// The photo's working copy (long side at most 4096, a PDF's first page at 3000), read once per file and
    /// released when the image is replaced. The photo is drawn from it once it is read.
    private(set) var sampler: ImageSampler?
    private var samplerURL: URL?
    /// A sample asked for before the working copy was read: kept, then made once it is (C24).
    private var pendingSample: (id: UUID?, position: CGPoint)?
    /// Clusters whose tones are stood in for by tones kept by hand (`extras`): left out of the extraction's tones.
    private(set) var standIns: Set<Int> = []
    /// The area a sample reads (screen 27's 1 px / 5 px).
    var pickArea: PickArea = .area
    /// C14: the file being read, from its header (picture, name, size), shown at once while the tones are found;
    /// nil when nothing is being read.
    private(set) var loading: ImageDropPreview?
    /// Audit 1, S16: the file being read for `open`, until its result shows. The tone count and options apply to
    /// it, not to the photo still shown.
    private(set) var pendingURL: URL?
    private var rerunURL: URL? { pendingURL ?? result?.url }
    /// Audit 1, S15: this door's requests to the shared extraction service.
    private let caller = "image door \(UUID().uuidString)"
    /// C42: the tone whose card the pointer is over (its regions light on the photo), and the tone nearest the
    /// colour under the pointer on the photo (its dot pulses).
    var hoveredToneID: UUID?
    private(set) var nearestHoveredToneID: UUID?

    /// The door as it was before a replacing change (a new image over edited tones, Re-sample): one ⌘Z each.
    private struct Snapshot {
        /// The change it takes back, for "Undo …" (audit 1, S11).
        var name: String = ""
        let state: State
        let toneCount: Int
        let options: ExtractionOptions
        let seed: UInt64
        let lockedClusters: Set<Int>
        let samples: [UUID: ImageSample]
        let extras: [Tone]
        let standIns: Set<Int>
        let selectedID: UUID?
        let edits: Int
    }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    static let undoLimit = 10

    init(service: ExtractionService, naming: Naming, defaults: UserDefaults) {
        self.service = service
        self.naming = naming
        self.defaults = defaults
        // Settings' default tone count (doc 06 4.11).
        toneCount = AppSettings.toneCount(defaults)
        recents = Self.loadRecents(defaults)
        prepareRecentThumbnails()
    }

    // MARK: Reading

    /// Audit 4, A19: "6 tones from the image".
    nonisolated static func announcement(toneCount n: Int) -> String { n == 1 ? "1 tone from the image" : "\(n) tones from the image" }

    var result: ExtractionResult? { if case .result(let r) = state { r } else { nil } }

    var unreadable: ImageUnreadable? {
        guard case .unreadable(let u) = state else { return nil }
        let pill = [u.file.name, u.file.sizeText, u.file.kind].compactMap { $0 }.joined(separator: " · ")
        let title = u.reason == .missing ? "Koppsa can’t find \(u.file.name)" : "Koppsa can’t read \(u.file.name)"
        return ImageUnreadable(title: title, explanation: u.reason.explanation,
                               filePill: pill)
    }

    /// The Start drop or another window handed over a file: read it and clear it (it replaces the photo shown).
    func consumePending(in session: PaletteSession) async {
        guard let url = session.pendingImageURL else { return }
        session.pendingImageURL = nil
        await replace(with: url)
    }

    /// Tones were edited or locked: replacing them is a change ⌘Z takes back.
    var hasEdits: Bool { edits > 0 || !lockedClusters.isEmpty || extras.contains { $0.locked } }

    /// A file dropped on the photo, or handed over: it replaces the photo, asking nothing; edited tones can be
    /// had back with ⌘Z.
    /// Audit 2, I12: a file dropped on the door (its zone or its photo) is taken as the window takes one (C3): one it
    /// cannot read shows screen 34's message instead of nothing, and a folder is turned away. Whether it took it.
    @discardableResult func dropped(_ url: URL) async -> Bool {
        guard ImageDrop.takes(url) else { return false }
        await replace(with: url)
        return true
    }

    func replace(with url: URL) async {
        if hasEdits { pushUndo("Replace image") }
        await open(url)
    }

    /// New image (C43): back to the drop zone. Edited tones can be had back with ⌘Z.
    func newImage() {
        if hasEdits { pushUndo("New image") }
        clear()
    }

    /// A new file: the default seed, no locks, the current tone count. The photo before it is let go first.
    func open(_ url: URL) async {
        seed = ExtractionService.defaultSeed
        lockedClusters = []
        selectedID = nil
        clearHandEdits()
        // Audit 1, S33: the file's name shows at once; its picture and size are read off the main thread (a large
        // PNG, TIFF or PDF can take seconds), alongside the extraction.
        loading = ImageDropPreview(url: url, pixelSize: nil, thumbnail: nil)
        previewTask?.cancel()
        let read = readPreview
        previewTask = Task { [weak self] in
            let preview = await Task.detached(priority: .userInitiated) { read(url) }.value
            guard let self, !Task.isCancelled, self.loading?.url == url, self.pendingURL == url else { return }
            self.loading = preview
        }
        pendingURL = url
        // C14: a photo already shown stays while the new one is read (no flash of the drop zone); otherwise the
        // drop zone shows the new file's picture with a quiet progress.
        if result == nil {
            releaseSampler()
            state = .extracting(url)
        }
        await run(url, locked: [])
    }

    /// Reads a file's preview; always called off the main thread (audit 1, S33). Tests replace it.
    @ObservationIgnored var readPreview: @Sendable (URL) -> ImageDropPreview = { ImageDoorModel.preview($0) }
    @ObservationIgnored private var previewTask: Task<Void, Never>?

    /// C14: the file's header (its picture and size), read without decoding the whole image where the file allows.
    nonisolated static func preview(_ url: URL) -> ImageDropPreview {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        return ImageDropPreview.read(url)
    }

    /// C14: the file being read while no result shows.
    var extractingURL: URL? { if case .extracting(let url) = state { url } else { nil } }

    func clear() {
        request += 1
        loading = nil
        pendingURL = nil
        state = .empty
        selectedID = nil
        lockedClusters = []
        clearHandEdits()
        releaseSampler()
    }

    private func clearHandEdits() {
        samples = [:]
        extras = []
        standIns = []
        preview = nil
        picking = false
        pendingSample = nil
        edits = 0
    }

    // MARK: Undo

    // MARK: No colours found (audit 1, S18)

    /// Why a photo gave no tones: the door shows "No colours found" with this line, and Open and Make a wallpaper
    /// wait.
    enum NoColours: Hashable, Sendable {
        case transparent, nearWhite, other

        var reason: String {
            switch self {
            case .transparent: "The image is fully transparent."
            case .nearWhite: "Everything is near white. Turn off Ignore near white to include it."
            case .other: "No colour in this image could be read."
            }
        }
    }

    static let noColoursTitle = "No colours found"

    /// Set while the shown photo has no tones at all (none extracted and none kept by hand).
    var noColours: NoColours? {
        guard let r = result, r.tones.isEmpty, extras.isEmpty else { return nil }
        if r.clusters.clusters.isEmpty { return .transparent }
        if options.ignoreNearWhite, r.clusters.clusters.allSatisfy({ $0.centroid.L >= Extraction.Threshold.nearWhite }) {
            return .nearWhite
        }
        return .other
    }

    /// Open in Iterate, Return and Make a wallpaper: only with tones to open.
    var canOpen: Bool { result != nil && noColours == nil }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoActionName: String? { undoStack.last?.name }
    var redoActionName: String? { redoStack.last?.name }

    private func capture(_ name: String) -> Snapshot {
        Snapshot(name: name, state: state, toneCount: toneCount, options: options, seed: seed,
                 lockedClusters: lockedClusters, samples: samples, extras: extras, standIns: standIns,
                 selectedID: selectedID, edits: edits)
    }

    /// Before a change (audit 1, S29: every change to the tones, not only replacing ones): one ⌘Z each.
    private func pushUndo(_ name: String) {
        guard result != nil else { return }
        undoStack.append(capture(name))
        if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
        redoStack = []
    }

    /// ⌘Z in the door: the photo and tones as they were before the last change.
    @discardableResult func undo() async -> Bool {
        guard let s = undoStack.popLast() else { return false }
        redoStack.append(capture(s.name))
        await restore(s)
        return true
    }

    /// ⇧⌘Z in the door.
    @discardableResult func redo() async -> Bool {
        guard let s = redoStack.popLast() else { return false }
        undoStack.append(capture(s.name))
        await restore(s)
        return true
    }

    private func restore(_ s: Snapshot) async {
        request += 1
        loading = nil
        pendingURL = nil
        preview = nil
        picking = false
        pendingSample = nil
        state = s.state
        toneCount = s.toneCount
        options = s.options
        seed = s.seed
        lockedClusters = s.lockedClusters
        samples = s.samples
        extras = s.extras
        standIns = s.standIns
        selectedID = s.selectedID
        edits = s.edits
        if let r = result { await loadSampler(r.url) } else { releaseSampler() }
    }

    private func run(_ url: URL, locked: Set<Int>, select: Int? = nil) async {
        request += 1
        let mine = request
        do {
            var r = try await service.extract(url: url, toneCount: toneCount, seed: seed, locked: locked,
                                              options: options, caller: caller)
            guard mine == request else { return }
            // Tones kept by hand stand in for the clusters nearest them, so the extraction picks others.
            let stand = Self.standIns(for: extras, in: r.clusters).subtracting(locked)
            if !stand.isEmpty {
                r = try await service.extract(url: url, toneCount: toneCount, seed: seed, locked: locked.union(stand),
                                              options: options, caller: caller)
                guard mine == request else { return }
            }
            standIns = stand
            var tones = r.tones.filter { t in r.clusterIndex(of: t).map { !stand.contains($0) } ?? true }
            for i in tones.indices {
                tones[i].locked = r.clusterIndex(of: tones[i]).map(lockedClusters.contains) ?? false
            }
            let shown = ExtractionResult(url: r.url, imageID: r.imageID, file: r.file, thumbnail: r.thumbnail,
                                         clusters: r.clusters, toneCount: r.toneCount, locked: r.locked,
                                         options: r.options, tones: tones)
            // Audit 2, I51: a new file's working copy is read while the reading state still shows, so the result's
            // first frame has the sharp photo (a re-sample of the same file reads nothing).
            await loadSampler(url)
            guard mine == request else { return }
            state = .result(shown)
            // Audit 4, A19: the tones are spoken when they arrive.
            KAnnounce.post(Self.announcement(toneCount: shown.tones.count))
            loading = nil
            pendingURL = nil
            // Hand samples stay with the tones that are still there.
            let present = Set(tones.map(\.id) + extras.map(\.id))
            samples = samples.filter { present.contains($0.key) }
            if let select { selectedID = Extraction.toneID(seed: shown.clusters.seed, clusterIndex: select) }
            if selectedID == nil || !present.contains(selectedID!) {
                selectedID = cards.first { c in shown.tones.first { $0.id == c.id }?.salience ?? 0 >= 0.6 }?.id
                    ?? cards.first?.id
            }
            remember(url)
        } catch is CancellationError {
            // Audit 1, S15: this door's own request, stopped from outside: back to what showed before it.
            guard mine == request else { return }
            loading = nil
            pendingURL = nil
            if case .extracting = state { state = .empty }
        } catch let error as UnreadableImage {
            guard mine == request else { return }
            loading = nil
            pendingURL = nil
            releaseSampler()
            state = .unreadable(error)
        } catch {
            guard mine == request else { return }
            loading = nil
            pendingURL = nil
            releaseSampler()
            state = .unreadable(UnreadableImage(file: ImageFileInfo.read(url), reason: .corrupt))
        }
    }

    /// The cluster nearest each kept tone.
    static func standIns(for tones: [Tone], in set: ClusterSet) -> Set<Int> {
        Set(tones.compactMap { t in
            let lab = t.color.lab
            return set.clusters.min { lab.distance(to: $0.centroid) < lab.distance(to: $1.centroid) }?.index
        })
    }

    // MARK: Tone count, re-sample, lock, drop, pick

    /// Reruns the selection only (the clusters are cached).
    func setToneCount(_ n: Int) async {
        let n = min(max(n, Self.toneRange.lowerBound), Self.toneRange.upperBound)
        guard n != toneCount else { return }
        pushUndo("Tone count")
        toneCount = n
        if let url = rerunURL { await run(url, locked: lockedClusters) }
    }

    /// The options rerun the selection only (the clusters are cached).
    func setIncludeSmallAccents(_ on: Bool) async {
        guard on != options.includeSmallAccents else { return }
        pushUndo("Small accents")
        options.includeSmallAccents = on
        if let url = rerunURL { await run(url, locked: lockedClusters) }
    }

    func setIgnoreNearWhite(_ on: Bool) async {
        guard on != options.ignoreNearWhite else { return }
        pushUndo("Near white")
        options.ignoreNearWhite = on
        if let url = rerunURL { await run(url, locked: lockedClusters) }
    }

    /// Re-sample (C36): clusters the image again with a new seed. Locked tones stay as they are, with their
    /// sample points and colours; only the unlocked ones are read again. ⌘Z takes it back.
    func resample(seed: UInt64 = .random(in: 1 ... .max)) async {
        guard let r = result, pendingURL == nil else { return }
        // The locked tones as shown (hand samples applied) are kept by hand from now on: a new seed gives new
        // clusters, so they no longer belong to one.
        let kept = tones.filter(\.locked)
        guard kept.count < tones.count else { return }
        // A liked extraction can always be had back (audit 1, S29), edited or not.
        pushUndo("Re-sample")
        self.seed = seed
        lockedClusters = []
        samples = [:]
        extras = kept
        preview = nil
        picking = false
        pendingSample = nil
        await run(r.url, locked: [])
    }

    func select(_ id: UUID) { selectedID = id }

    /// Locks a tone a hand sample was set on (a dragged dot, Pick spot): Re-sample keeps it.
    private func lock(_ id: UUID) {
        if let i = extras.firstIndex(where: { $0.id == id }) {
            extras[i].locked = true
        } else if let r = result, let tone = r.tones.first(where: { $0.id == id }), let c = r.clusterIndex(of: tone) {
            lockedClusters.insert(c)
        }
    }

    /// Whether a tone is locked (its card and dot show the lock).
    func isLocked(_ id: UUID) -> Bool { tones.first { $0.id == id }?.locked ?? false }

    func toggleLock() async {
        if let id = selectedID { await toggleLock(id) }
    }

    /// One click on a tone's lock.
    func toggleLock(_ id: UUID) async {
        // Audit 1, S16: the shown photo's tones are on their way out while another loads; a lock would rerun the
        // old photo and throw the new one away.
        guard pendingURL == nil else { return }
        pushUndo(isLocked(id) ? "Unlock tone" : "Lock tone")
        if let i = extras.firstIndex(where: { $0.id == id }) {
            extras[i].locked.toggle()
            return
        }
        guard let r = result, let tone = r.tones.first(where: { $0.id == id }), let i = r.clusterIndex(of: tone) else { return }
        if lockedClusters.contains(i) { lockedClusters.remove(i) } else { lockedClusters.insert(i) }
        await run(r.url, locked: lockedClusters, select: selectedID == id ? i : nil)
    }

    /// Audit 2, I60: Drop is offered while a tone can go (the inspector's rule).
    var canDropTone: Bool { toneCount > Self.toneRange.lowerBound }

    /// Drops the selected tone: one fewer, the others kept.
    func dropSelected() async {
        guard pendingURL == nil else { return }
        if selectedID != nil { pushUndo("Remove tone") }
        if let id = selectedID, let i = extras.firstIndex(where: { $0.id == id }), tones.count > Self.toneRange.lowerBound {
            extras.remove(at: i)
            samples[id] = nil
            toneCount = max(toneCount - 1, Self.toneRange.lowerBound)
            selectedID = cards.first?.id
            return
        }
        guard let r = result, let tone = selectedTone, toneCount > Self.toneRange.lowerBound,
              let dropped = r.clusterIndex(of: tone) else { return }
        let others = Set(r.tones.compactMap(r.clusterIndex(of:))).subtracting([dropped])
        lockedClusters.remove(dropped)
        toneCount -= 1
        selectedID = nil
        await run(r.url, locked: others)
    }

    /// A colour picked on screen (screen 27): the image's closest cluster takes the selected tone's place.
    func pick(_ colour: OKLCH) async {
        guard let r = result, pendingURL == nil else { return }
        let lab = colour.lab
        guard let nearest = r.clusters.clusters.min(by: { lab.distance(to: $0.centroid) < lab.distance(to: $1.centroid) })
        else { return }
        let picked = Set(r.tones.compactMap(r.clusterIndex(of:)))
        if picked.contains(nearest.index) {
            selectedID = Extraction.toneID(seed: r.clusters.seed, clusterIndex: nearest.index)
            return
        }
        pushUndo("Pick colour")
        var keep = picked
        if let tone = selectedTone, let i = r.clusterIndex(of: tone) { keep.remove(i); lockedClusters.remove(i) }
        await run(r.url, locked: keep.union([nearest.index]), select: nearest.index)
    }

    // MARK: Sample dots and Pick spot

    /// Reads the photo's working copy for the dots, once per file; a sample asked for meanwhile is made then.
    private func loadSampler(_ url: URL) async {
        guard samplerURL != url else { return }
        samplerURL = url
        sampler = nil
        let loaded = await Task.detached(priority: .userInitiated) { ImageSampler.load(url) }.value
        guard samplerURL == url else { return }
        sampler = loaded
        if let pending = pendingSample {
            pendingSample = nil
            if let id = pending.id { commitSample(id, at: pending.position) } else { addTone(at: pending.position) }
        }
    }

    /// Lets the working copy go (a new image, New image): never two held at once.
    private func releaseSampler() {
        sampler = nil
        samplerURL = nil
        pendingSample = nil
    }

    /// The photo as drawn: the working copy once read, the extraction's thumbnail until then.
    var displayImage: CGImage? { sampler?.image ?? result?.thumbnail }

    /// The photo is still being read: a sample asked for now is made once it is.
    var isReadingPhoto: Bool { result != nil && sampler == nil }

    private static func clamped(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1)) }

    /// The sample a dot at `p` gives the tone; nil for an unknown tone or before the pixels are read.
    private func sample(_ id: UUID, at p: CGPoint) -> ImageSample? {
        guard let sampler, tones.contains(where: { $0.id == id }) else { return nil }
        let q = Self.clamped(p)
        return ImageSample(position: q, colour: sampler.sample(at: q, area: pickArea))
    }

    /// A dot dragged to `p` (0...1 of the image): the tone shows the colour under it, not yet kept.
    func previewSample(_ id: UUID, at p: CGPoint) {
        if let s = sample(id, at: p) { preview = (id, s) }
    }

    /// The dot let go at `p`: its sample is kept, one change, and the tone is locked so Re-sample keeps it.
    /// Before the photo is read, it is made once it is.
    func commitSample(_ id: UUID, at p: CGPoint) {
        defer { preview = nil }
        guard tones.contains(where: { $0.id == id }) else { return }
        guard let s = sample(id, at: p) else {
            pendingSample = (id, Self.clamped(p))
            return
        }
        pushUndo("Move sample")
        samples[id] = s
        edits += 1
        lock(id)
    }

    func cancelSamplePreview() { preview = nil }

    /// Audit 4, A25: a dot as VoiceOver hears it: "#3a5f9c, 42% across, 18% down".
    nonisolated static func pinValue(_ pin: ImagePin) -> String {
        let across = Int((pin.position.x * 100).rounded()), down = Int((pin.position.y * 100).rounded())
        return "\(pin.colour.hex.lowercased()), \(across)% across, \(down)% down"
    }

    /// Audit 4, A25: the arrow keys and VoiceOver's actions move a dot without the mouse, by 1% of the photo (Shift:
    /// 10%), each step one change, as a drag let go.
    func nudgeSample(_ id: UUID, dx: Int, dy: Int, large: Bool = false) {
        guard let pin = pins.first(where: { $0.id == id }) else { return }
        let step = large ? KMetrics.Image.pinNudgeLarge : KMetrics.Image.pinNudge
        commitSample(id, at: Self.clamped(CGPoint(x: pin.position.x + CGFloat(dx) * step,
                                                  y: pin.position.y + CGFloat(dy) * step)))
    }

    /// Pick spot (button and I): the next click on the photo picks. Esc cancels.
    func beginPick() {
        guard result != nil else { return }
        picking = true
    }

    func cancelPick() { picking = false }

    /// The tone a pick goes to: the selected one, or nil to add one.
    private var pickTargetID: UUID? {
        guard let id = selectedID, tones.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    /// Whether a pick can add a tone (none selected and fewer than the most).
    var canAddTone: Bool { tones.count < Self.toneRange.upperBound }

    /// Who the pick is for (screen 27's "Picking for").
    var pickTarget: String {
        if let id = pickTargetID, let card = cards.first(where: { $0.id == id }) { return "Picking for \(card.name)" }
        return canAddTone ? "Click the photo to add a tone" : "7 tones is the most: select one to pick for"
    }

    /// The click in pick mode at `p` (0...1 of the image), on the photo or on a dot: the selected tone takes that
    /// spot's colour; with none selected a new tone is added there (up to the most tones) and selected. The tone
    /// is locked. Pick mode ends, unless there is nothing to pick for.
    func pick(at p: CGPoint) {
        guard picking else { return }
        if let id = pickTargetID {
            picking = false
            commitSample(id, at: p)
            return
        }
        guard canAddTone else { return }
        picking = false
        addTone(at: p)
    }

    private func addTone(at p: CGPoint) {
        guard let r = result, canAddTone else { return }
        let q = Self.clamped(p)
        guard let sampler else {
            pendingSample = (nil, q)
            return
        }
        pushUndo("Add tone")
        let tone = Tone(color: sampler.sample(at: q, area: pickArea), weight: 0,
                        locked: true, origin: .image(imageID: r.imageID, position: ImagePosition(x: q.x, y: q.y)))
        extras.append(tone)
        toneCount = min(toneCount + 1, Self.toneRange.upperBound)
        selectedID = tone.id
        edits += 1
    }

    /// No tone selected (a click on the photo away from the dots, or Esc): Pick spot then adds a tone.
    func deselect() { selectedID = nil }

    /// Audit 3, D29: ΔE as History and Library write it, three decimals ("ΔE 0.016").
    nonisolated static func deltaEText(_ distance: Double) -> String { "ΔE " + String(format: "%.3f", distance) }

    /// The readout's words: "near Sunrise, ΔE 0.016" (screens 10 and 27).
    nonisolated static func readoutText(near: String, deltaE: String) -> String { "near \(near), \(deltaE)" }

    /// Screen 27's readout under the pointer in pick mode: the colour there and the nearest tone with its ΔE.
    func pickReadout(at p: CGPoint) -> PickReadout? {
        guard let sampler else { return nil }
        let c = sampler.sample(at: Self.clamped(p), area: pickArea)
        let near = nearestTone(to: c)
        return PickReadout(colour: c, hex: c.hex.lowercased(), nearest: near?.name,
                           deltaE: near.map { Self.deltaEText($0.distance) })
    }

    /// The tones as shown: the extraction's, each with its hand sample (or the live one being dragged), then the
    /// tones added by Pick spot.
    var tones: [Tone] {
        guard let r = result else { return [] }
        return (r.tones + extras).map { t in
            var t = t
            if let c = r.clusterIndex(of: t), r.tones.contains(where: { $0.id == t.id }) {
                t.locked = lockedClusters.contains(c)
            }
            if let s = preview?.id == t.id ? preview?.sample : samples[t.id] {
                t.color = s.colour
                t.origin = .image(imageID: r.imageID, position: ImagePosition(x: s.position.x, y: s.position.y))
            }
            return t
        }
    }

    /// The closest tone to a colour and its ΔE_OK.
    // MARK: Hover (C42)

    /// The pointer over the photo at `p` (0...1), or off it: the tone nearest the colour there, whose dot pulses.
    /// Not in pick mode, which has its own readout.
    func hoverPhoto(at p: CGPoint?) {
        guard let p, !picking, let sampler, result != nil else { nearestHoveredToneID = nil; return }
        let c = sampler.sample(at: Self.clamped(p), area: .area)
        let lab = c.lab
        nearestHoveredToneID = tones.min { lab.distance(to: $0.color.lab) < lab.distance(to: $1.color.lab) }?.id
    }

    /// The pointer over a tone's card, or off it.
    func hoverCard(_ id: UUID, _ inside: Bool) {
        if inside { hoveredToneID = id } else if hoveredToneID == id { hoveredToneID = nil }
    }

    @ObservationIgnored private var regionCache: (sampler: ImageSampler, colours: [OKLCH], map: RegionMap)?

    /// C42: where the photo is nearest each shown tone; read again when the photo or the tones change.
    var regionMap: RegionMap? {
        guard let sampler else { return nil }
        let colours = tones.map(\.color)
        if let cache = regionCache, cache.sampler === sampler, cache.colours == colours { return cache.map }
        guard let map = sampler.regions(nearest: colours.map(\.lab)) else { return nil }
        regionCache = (sampler, colours, map)
        return map
    }

    /// C42: the mask that dims the photo outside the hovered tone's regions; nil when no card is hovered.
    var hoveredRegionMask: CGImage? {
        guard let id = hoveredToneID, let index = tones.firstIndex(where: { $0.id == id }) else { return nil }
        return regionMap?.outsideMask(index)
    }

    func nearestTone(to colour: OKLCH) -> (name: String, distance: Double)? {
        guard result != nil else { return nil }
        let lab = colour.lab
        guard let tone = tones.min(by: { lab.distance(to: $0.color.lab) < lab.distance(to: $1.color.lab) })
        else { return nil }
        return (name(of: tone), lab.distance(to: tone.color.lab))
    }

    // MARK: Open

    /// Creates the palette and opens it in Iterate.
    @discardableResult func openInIterate(factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        let id = try await createPalette(factory: factory)
        session.destination = .palette(id)
        return id
    }

    /// The palette as shown, saved in Your library as Open in Iterate saves it (the file's name, its image link and
    /// origin picture, locked tones).
    func createPalette(factory: PaletteFactory) async throws -> UUID {
        guard let r = result else { throw CancellationError() }
        // The tones as shown: hand samples and added tones included.
        let shown = ExtractionResult(url: r.url, imageID: r.imageID, file: r.file, thumbnail: r.thumbnail,
                                     clusters: r.clusters, toneCount: r.toneCount, locked: r.locked,
                                     options: r.options, tones: tones)
        return try await factory.fromImage(result: shown, url: r.url)
    }

    /// The name the saved palette gets: the file's name without its extension.
    var paletteName: String { result?.url.deletingPathExtension().lastPathComponent ?? "" }

    /// The palette "Make a wallpaper" saved, per photo and tones.
    @ObservationIgnored let wallpaperMemo = ProposalPaletteMemo()

    /// What makes the result another proposal: the photo and the tones as shown.
    private struct WallpaperKey: Hashable {
        let url: URL
        let tones: [Tone]
    }

    /// "Make a wallpaper" (doc 10 2): the result saved once, then a wallpaper from it; the door keeps its photo and
    /// tones. Returns the palette's id.
    @discardableResult
    func makeWallpaper(factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        guard let r = result else { throw CancellationError() }
        return try await session.makeWallpaper(proposal: AnyHashable(WallpaperKey(url: r.url, tones: tones)),
                                               memo: wallpaperMemo) {
            try await createPalette(factory: factory)
        }
    }

    // MARK: What the screens show

    private var selectedTone: Tone? { tones.first { $0.id == selectedID } }

    /// Each tone's name from its colour, none twice in the palette.
    private var names: [UUID: String] { PaletteSession.autoToneNames(tones, naming: naming) }

    private func name(of tone: Tone) -> String {
        tone.name ?? names[tone.id] ?? PaletteLabel.toneName(tone.color, naming: naming)
    }

    /// Lightest first, as drawn.
    var cards: [ImageToneCard] {
        let names = names
        return tones.sorted { $0.color.L != $1.color.L ? $0.color.L > $1.color.L : $0.id.uuidString < $1.id.uuidString }
            .map { t in
                ImageToneCard(id: t.id, name: t.name ?? names[t.id] ?? t.hex.lowercased(), hex: t.hex,
                              coverage: Self.percent(t.weight), weight: t.weight, lightness: t.color.L, colour: t.color)
            }
    }

    /// "2576 × 1610 · sRGB".
    var header: String {
        guard let r = result else { return "" }
        var parts = [String]()
        if let s = r.file.pixelSize { parts.append("\(Int(s.width)) × \(Int(s.height))") }
        if let space = r.file.colourSpace { parts.append(space) }
        return parts.joined(separator: " · ")
    }

    /// Each tone where the extraction found it (H9b: the position stored in the tone's image origin).
    var pins: [ImagePin] {
        return tones.compactMap { tone in
            guard case .image(_, let p?) = tone.origin else { return nil }
            return ImagePin(id: tone.id, position: CGPoint(x: p.x, y: p.y), colour: tone.color)
        }
    }

    var detail: ImageToneDetail? {
        guard let r = result, let tone = selectedTone else { return nil }
        let cards = cards
        let position = (cards.firstIndex { $0.id == tone.id } ?? 0) + 1
        let shown = tones
        let rank = (shown.firstIndex { $0.id == tone.id } ?? 0) + 1
        var heading = "Tone \(position) of \(cards.count)"
        if let role = role(of: tone, in: r) { heading += " · \(role.rawValue)" }
        let c = tone.color
        let lch = "\(String(format: "%.1f", c.L * 100))% \(String(format: "%.3f", c.C)) \(Int(c.h.rounded()) % 360)"
        return ImageToneDetail(id: tone.id, heading: heading, name: name(of: tone),
                               hex: tone.hex, colour: c, coverage: Self.percent(tone.weight),
                               rank: "\(rank) of \(shown.count)", lch: lch, explanation: explanation(tone, in: r),
                               neighbours: neighbours(of: tone, in: r), locked: tone.locked)
    }

    static func percent(_ weight: Double) -> String { "\(Int((weight * 100).rounded()))%" }

    private func role(of tone: Tone, in r: ExtractionResult) -> Role? {
        guard let palette = try? Palette(name: "", tones: tones, source: .image(imageID: r.imageID, fileName: r.file.name))
        else { return nil }
        let map = Roles.automatic(for: palette)
        let roles: [(Role, RoleSource)] = [(.background, map.background), (.surface, map.surface), (.text, map.text),
                                           (.accent, map.accent), (.highlight, map.highlight)]
        return roles.first { $0.1 == .tone(tone.id) }?.0
    }

    /// Why the engine kept the tone, from its cluster: the base, an accent, or a distinct tone.
    private func explanation(_ tone: Tone, in r: ExtractionResult) -> String {
        let share = Self.percent(tone.weight)
        if r.clusterIndex(of: tone) == 0 {
            return "\(share) of the frame, the largest area. Koppsa always keeps the base of the image."
        }
        if tone.salience >= 0.6 {
            let mostSaturated = r.tones.allSatisfy { $0.color.C <= tone.color.C }
            let why = mostSaturated ? "the most saturated tone in it" : "it stands out from the tones around it"
            return "Only \(share) of the frame, but \(why). Koppsa kept it as the accent because it is where the eye "
                + "goes first."
        }
        return "\(share) of the frame. Koppsa kept it because it differs clearly from the other tones."
    }

    /// The clusters the tone stands for (its own and every unpicked one closest to it), largest first, up to five.
    private func neighbours(of tone: Tone, in r: ExtractionResult) -> [OKLCH] {
        let clusters = r.clusters.clusters
        let picked = r.tones.compactMap(r.clusterIndex(of:))
        guard let own = r.clusterIndex(of: tone) else { return [] }
        let members = clusters.indices.filter { i in
            if picked.contains(i) { return i == own }
            let nearest = picked.min { clusters[i].centroid.distance(to: clusters[$0].centroid)
                < clusters[i].centroid.distance(to: clusters[$1].centroid) }
            return nearest == own
        }
        return members.sorted { clusters[$0].coverage > clusters[$1].coverage }.prefix(5)
            .map { OKLCH(clusters[$0].centroid) }
    }

    // MARK: Recent images

    /// A bookmark's file: nil when it no longer resolves or the file is gone.
    static func resolve(_ bookmark: Data) -> URL? {
        var stale = false
        let url = (try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &stale))
            ?? (try? URL(resolvingBookmarkData: bookmark, options: [], bookmarkDataIsStale: &stale))
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private static func loadRecents(_ defaults: UserDefaults) -> [RecentImage] {
        let marks = defaults.array(forKey: recentKey) as? [Data] ?? []
        return marks.map { data in
            let url = resolve(data)
            let name = url?.lastPathComponent
                ?? URL.resourceValues(forKeys: [.nameKey], fromBookmarkData: data)?.name ?? "Image"
            return RecentImage(bookmark: data, url: url, name: name)
        }
    }

    /// The bookmark, made while the file's security-scoped access is held (C11): the scope a chosen or dropped
    /// file comes with is only good while it is started.
    static func bookmark(_ url: URL) -> Data? {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        return (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: [.nameKey],
                                      relativeTo: nil))
            ?? (try? url.bookmarkData(options: [], includingResourceValuesForKeys: [.nameKey], relativeTo: nil))
    }

    /// Kept when the image is opened, newest first.
    private func remember(_ url: URL) {
        guard let mark = Self.bookmark(url) else { return }
        var marks = defaults.array(forKey: Self.recentKey) as? [Data] ?? []
        let path = url.standardizedFileURL.path
        marks.removeAll { Self.resolve($0)?.standardizedFileURL.path == path }
        marks.insert(mark, at: 0)
        defaults.set(Array(marks.prefix(Self.recentCount)), forKey: Self.recentKey)
        recents = Self.loadRecents(defaults)
        prepareRecentThumbnails()
    }

    private func forget(_ recent: RecentImage) {
        var marks = defaults.array(forKey: Self.recentKey) as? [Data] ?? []
        marks.removeAll { $0 == recent.bookmark }
        defaults.set(marks, forKey: Self.recentKey)
        recents = Self.loadRecents(defaults)
        prepareRecentThumbnails()
    }

    // MARK: Recent thumbnails (audit 2, I31)

    /// Each recent image's picture, read once when the recents load or change (off the main thread, at the largest
    /// box a recent fills), so the door draws them on its first frame and never reads them again on the way.
    private(set) var recentThumbnails: [Data: NSImage] = [:]
    @ObservationIgnored private(set) var recentThumbnailsTask: Task<Void, Never>?

    /// The largest box a recent's picture fills (C12: twice the drawn height on wide windows) at 2x.
    static let recentThumbnailCover = (box: CGSize(width: KMetrics.Image.thumbMaxHeight * KMetrics.Image.thumbDrawnWidth
                                                        / KMetrics.Image.thumbHeight,
                                                   height: KMetrics.Image.thumbMaxHeight), scale: CGFloat(2))

    private func prepareRecentThumbnails() {
        let wanted = recents.filter { recentThumbnails[$0.bookmark] == nil }.compactMap { r in r.url.map { (r.bookmark, $0) } }
        recentThumbnails = recentThumbnails.filter { kept in recents.contains { $0.bookmark == kept.key } }
        guard !wanted.isEmpty else { return }
        let cover = Self.recentThumbnailCover
        let before = recentThumbnailsTask
        recentThumbnailsTask = Task { [weak self] in
            await before?.value
            let read = await Task.detached(priority: .userInitiated) { () -> [(Data, CGImage)] in
                wanted.compactMap { mark, url in
                    let started = url.startAccessingSecurityScopedResource()
                    defer { if started { url.stopAccessingSecurityScopedResource() } }
                    return ImageDropPreview.read(url, cover: cover).thumbnail?
                        .cgImage(forProposedRect: nil, context: nil, hints: nil).map { (mark, $0) }
                }
            }.value
            guard let self else { return }
            for (mark, image) in read where self.recents.contains(where: { $0.bookmark == mark }) {
                self.recentThumbnails[mark] = NSImage(cgImage: image, size: .zero)
            }
        }
    }

    /// A recent image, its bookmark resolved again. A file that is gone shows the missing-file notice and leaves
    /// Recent.
    func openRecent(_ recent: RecentImage) async {
        guard let url = Self.resolve(recent.bookmark) else {
            forget(recent)
            if hasEdits { pushUndo("Open image") }
            clear()
            state = .unreadable(UnreadableImage(
                file: ImageFileInfo(name: recent.name, byteCount: nil, kind: nil, pixelSize: nil, colourSpace: nil),
                reason: .missing))
            return
        }
        await replace(with: url)
    }

    // MARK: Paste

    /// The clipboard's file URL, or its image written to a temporary file (never into the store).
    /// Audit 2, I17: what Paste found.
    enum PasteOutcome: Equatable { case image(URL), nothing, failed }
    static let noImageOnClipboard = "No image on the clipboard"
    static let couldNotPaste = "Couldn\u{2019}t paste the image"

    static func pasted(_ pasteboard: NSPasteboard = .general) -> PasteOutcome {
        if let url = pastedImageURL(pasteboard) { return .image(url) }
        return NSImage(pasteboard: pasteboard) == nil ? .nothing : .failed
    }

    /// Paste (⌘V, on the drop zone and on a result): the image or image file on the clipboard replaces the photo;
    /// with none, or when it cannot be kept, `report` says so instead of nothing happening. Whether it took one.
    @discardableResult func paste(from pasteboard: NSPasteboard = .general, report: (String) -> Void) async -> Bool {
        switch Self.pasted(pasteboard) {
        case .image(let url):
            if await dropped(url) { return true }
            report(Self.noImageOnClipboard)
        case .nothing: report(Self.noImageOnClipboard)
        case .failed: report(Self.couldNotPaste)
        }
        return false
    }

    /// Audit 2, I17: why Re-sample can't run now; nil when it can.
    var resampleUnavailableReason: String? {
        if result == nil { return "Open an image first" }
        if pendingURL != nil { return "Reading the new image" }
        if !tones.isEmpty, tones.allSatisfy(\.locked) { return "Every tone is locked" }
        return nil
    }

    var canResample: Bool { resampleUnavailableReason == nil }

    static func pastedImageURL(_ pasteboard: NSPasteboard = .general) -> URL? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first { return url }
        guard let image = NSImage(pasteboard: pasteboard), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Pasted-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("Pasted image.png")
            try png.write(to: url)
            return url
        } catch {
            AppServices.log.error("Cannot keep the pasted image: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    // MARK: Pick from screen (doc 08 section 6.3)

    /// The colour under the system loupe, Display P3 to OKLCH; nil when cancelled.
    static func sample() async -> OKLCH? {
        await withCheckedContinuation { continuation in
            NSColorSampler().show { colour in
                guard let p3 = colour?.usingColorSpace(.displayP3) else { continuation.resume(returning: nil); return }
                let rgb = RGB(r: Double(p3.redComponent), g: Double(p3.greenComponent), b: Double(p3.blueComponent),
                              gamut: .displayP3)
                continuation.resume(returning: OKLCH(rgb))
            }
        }
    }
}

extension PaletteSession {
    /// ⌘Z goes to the Image door: it is shown and has a replacing change to take back.
    var imageDoorCanUndo: Bool { destination == .image && imageModel?.canUndo == true }
    /// F21: ⌘Z in Your library brings back a deleted project.
    var yourLibraryCanUndo: Bool { destination == .yourLibrary && yourLibraryModel?.canUndo == true }
    /// B100: ⌘Z on the curator screen brings back the last rejected draft.
    var curatorCanUndo: Bool { destination == .curator && curatorService?.canUndoReject == true }
}

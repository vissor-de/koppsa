import CryptoKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

/// Build plan I3: Fuji dawn end to end, headless, over the real sessions, services and a temporary store. Two ways
/// in (the topic "mount fuji at dawn" and fuji.jpg through the Image door), each through Iterate, Apply, Systemize
/// and Export into a folder, compared with the golden files in AppTests/Golden/FujiE2E; then the palette is saved,
/// closed and opened again from the store, and exports the same files. Nothing is put on screen.
///
/// The goldens are the files this flow wrote when they were recorded. To record again, delete the folder's files:
/// the test then writes them to `fuji-e2e/<flow>` in the test host's temporary folder and fails, so the new files
/// can be checked and copied in. Each run also writes `fuji-e2e/report.json` there (for docs/notes/e2e-fuji.md).
@MainActor @Suite(.serialized) struct FujiEndToEndTests {
    typealias F = OpenPaletteTests

    // MARK: Setup

    struct Env {
        let root: URL
        let store: PaletteStore
        let data: TopicData
        let catalog: LibraryCatalog
        let defaults: UserDefaults
        let suite: String
        let clock = HandClock()
        let bookmarks = CountingBookmarks()

        var factory: PaletteFactory { PaletteFactory(store: store, catalog: catalog, naming: data.naming, defaults: defaults) }

        var environment: PaletteSession.Environment {
            let store = store, naming = data.naming, clock = clock
            var env = PaletteSession.Environment(store: store, naming: naming) { id in
                AutosaveHandle(Autosaver(store: store, paletteID: id, clock: clock, naming: naming))
            }
            env.bookmarks = bookmarks
            return env
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
    }

    static func env() async throws -> Env {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-i3-\(UUID().uuidString)")
        let suite = "koppsa-i3-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return Env(root: root, store: PaletteStore(root: root), data: data, catalog: catalog, defaults: defaults, suite: suite)
    }

    /// A window on the palette: shuffles take fixed seeds, the folder chooser answers with `folder`.
    static func open(_ id: UUID, _ env: Env, folder: URL) async -> PaletteSession {
        let session = PaletteSession()
        var seeds: [UInt64] = [301, 302, 303, 304, 305, 306, 307, 308]
        session.seedSource = { seeds.isEmpty ? 399 : seeds.removeFirst() }
        session.chooseFolder = { _ in folder }
        session.revealInFinder = { _ in }
        session.attach(env.environment)
        session.destination = .palette(id)
        await session.settled()
        return session
    }

    nonisolated static var recordRoot: URL { FileManager.default.temporaryDirectory.appendingPathComponent("fuji-e2e", isDirectory: true) }

    // MARK: The report

    /// What one flow produced, for the report file.
    struct Step: Codable {
        var name: String
        var detail: [String]
        var passed: Bool
    }

    struct Flow: Codable {
        var name: String
        var paletteName = ""
        var tones: [String] = []
        var roles: [String] = []
        var contrast: [String] = []
        var ramps: [String] = []
        var tokenCount = 0
        var failures: [String] = []
        var files: [String] = []
        var historyRecords = 0
        var branches = 0
        var steps: [Step] = []
    }

    @MainActor final class Report {
        var topicDigest = ""
        var topicProposals: [String] = []
        var flows: [String: Flow] = [:]

        func write() {
            struct Out: Codable { let topicDigest: String; let topicProposals: [String]; let flows: [String: Flow] }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            guard let data = try? encoder.encode(Out(topicDigest: topicDigest, topicProposals: topicProposals, flows: flows))
            else { return }
            try? FileManager.default.createDirectory(at: FujiEndToEndTests.recordRoot, withIntermediateDirectories: true)
            try? data.write(to: FujiEndToEndTests.recordRoot.appendingPathComponent("report.json"))
        }
    }

    static func describe(_ tone: Tone) -> String {
        String(format: "%@ %@ L %.3f C %.3f h %.1f %.1f%%", tone.name ?? "-", tone.hex, tone.color.L, tone.color.C,
               tone.color.h, tone.weight * 100)
    }

    static func label(_ ref: StepRef, in system: TokenSystem) -> String {
        guard let ramp = system.ramps.first(where: { $0.id == ref.rampID }) else { return ref.rampID }
        let numbers = ramp.stepNumbers
        return numbers.indices.contains(ref.step) ? "\(ramp.name).\(numbers[ref.step])" : "\(ramp.name).\(ref.step)"
    }

    /// "text.on-accent light neutral.50 3.71 fails 4.5".
    static func contrast(_ system: TokenSystem, _ id: String, _ mode: TokenMode) -> String? {
        guard let token = system.semantic.first(where: { $0.id == id }), let e = system.enforced[id]?[mode] else { return nil }
        let ratio = e.ratio.map { String(format: "%.2f", $0) } ?? "ground"
        let target = token.target.map { String(format: "%.1f", $0) } ?? "-"
        return "\(id) \(mode == .light ? "light" : "dark") \(label(e.effective, in: system)) \(ratio) "
            + (e.ratio == nil ? "" : (e.passes ? "passes \(target)" : "fails \(target)"))
    }

    // MARK: Export and goldens

    /// The export's files, with today's date in their headers replaced, so the goldens hold for any day.
    static func exported(_ folder: URL, names: [String], date: String) throws -> [(name: String, text: String)] {
        try names.map { name in
            let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            return (name, text.replacingOccurrences(of: date, with: "YYYY-MM-DD"))
        }
    }

    static func golden(_ flow: String, _ name: String) -> String? {
        guard let folder = Bundle(for: CountingBookmarks.self).url(forResource: "FujiE2E", withExtension: nil) else { return nil }
        return try? String(contentsOf: folder.appendingPathComponent(flow).appendingPathComponent(name), encoding: .utf8)
    }

    /// Compares with the goldens; a missing golden is written to the record folder and fails.
    static func compare(_ files: [(name: String, text: String)], flow: String) -> Bool {
        var ok = true
        for file in files {
            if let golden = golden(flow, file.name) {
                if golden != file.text {
                    ok = false
                    Issue.record("\(flow)/\(file.name) differs from its golden file")
                }
            } else {
                ok = false
                let folder = recordRoot.appendingPathComponent(flow, isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? Data(file.text.utf8).write(to: folder.appendingPathComponent(file.name))
                Issue.record("no golden for \(flow)/\(file.name); recorded at \(folder.path)")
            }
        }
        return ok
    }

    static func sha(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Export: every format into `folder` (CSS, Tailwind v4, three DTCG files, colors.md and koppsa-export.json).
    static func export(_ session: PaletteSession, folder: URL) async throws -> [(name: String, text: String)] {
        #expect(session.show(.export))
        await session.chooseExportDestination()
        await session.exportNow()
        guard case .done(let done) = session.exportFlow else {
            Issue.record("export did not finish: \(String(describing: session.exportFlow))")
            return []
        }
        let names = done.rows.map(\.name)
        #expect(names == [CSSExporter.fileName, TailwindExporter.fileName] + DTCGExporter.fileNames
                + [MarkdownExporter.fileName, ExportWriter.presetFileName])
        session.closeExportFlow()
        return try exported(folder, names: names, date: session.exportContext.date)
    }

    // MARK: Iterate, Apply, Systemize, Export

    /// The steps after the door, the same for both flows. Returns the exported files.
    static func iterateToExport(_ session: PaletteSession, _ env: Env, folder: URL, flow: inout Flow)
        async throws -> [(name: String, text: String)] {
        let doc = try #require(session.document)
        flow.paletteName = doc.name

        // Iterate: lock the accent tone, shuffle the rest, one dial change, then undo and redo it.
        #expect(session.stage == .iterate)
        guard case .tone(let accentID) = doc.roles.accent else {
            Issue.record("the accent is not a palette tone")
            return []
        }
        #expect(session.apply(.setLock(toneID: accentID, locked: true)))
        let locked = try #require(session.palette?.tones.first { $0.id == accentID })
        session.shuffleUnlocked()
        let shuffled = try #require(session.palette)
        let accentKept = shuffled.tones.first { $0.id == accentID }?.color == locked.color
        let othersMoved = shuffled.tones.contains { $0.id != accentID && !$0.locked }
            && shuffled.tones != doc.palette.tones
        #expect(accentKept && othersMoved)
        session.dialBegin(.temperature)
        session.dialStep(.temperature, steps: 5)
        session.dialEnd(.temperature)
        let dialled = try #require(session.palette)
        #expect(dialled.dials.temperature != shuffled.dials.temperature)
        await session.undo()
        let undone = session.palette == shuffled
        await session.redo()
        let redone = session.palette == dialled
        #expect(undone && redone)
        // A branch marker, so the history has a second branch to survive the reopen.
        let branched = await session.branchOrSayWhy()
        flow.steps.append(Step(name: "Iterate", detail: [
            "locked the accent \(locked.hex)", "shuffled the unlocked tones: \(shuffled.tones.map(\.hex).joined(separator: " "))",
            String(format: "temperature dial +5 steps: %.3f to %.3f", shuffled.dials.temperature, dialled.dials.temperature),
            "undo returned to the shuffle: \(undone)", "redo returned to the dial change: \(redone)",
            "new branch: \(branched)",
        ], passed: accentKept && othersMoved && undone && redone && branched))
        flow.tones = (session.palette?.tones ?? []).map { Self.describe($0) }

        // Apply: the roles and the contrast on the page.
        #expect(session.show(.apply))
        let roles = try #require(session.document?.roles)
        let palette = try #require(session.palette)
        func role(_ name: String, _ source: RoleSource) -> String {
            switch source {
            case .tone(let id): "\(name): " + (palette.tones.first { $0.id == id }.map { "\($0.name ?? "-") \($0.hex)" } ?? "?")
            case .synthesised(let c): "\(name): synthesised \(NumberFormat.hex(c).lowercased())"
            }
        }
        flow.roles = [role("background", roles.background), role("surface", roles.surface),
                      role("text", roles.text), role("accent", roles.accent),
                      role("highlight", roles.highlight)]
        let page = try #require(session.applyContrast)
        let pairs = page.pairs.map { "\($0.name) \($0.ratio)" }
        flow.steps.append(Step(name: "Apply", detail: flow.roles + pairs, passed: !pairs.isEmpty))

        // Systemize: ramps and tokens; the pinned accent's pair suggestion when it fails; every dark rule on.
        #expect(session.show(.systemize))
        var system = try #require(session.document?.tokens)
        let accent = try #require(system.semantic.first { $0.id == "accent" })
        #expect(accent.pinned)
        var systemize = ["ramps: " + system.ramps.map(\.name).joined(separator: ", "),
                         "\(system.semantic.count) tokens", "accent pinned to \(label(accent.light, in: system))"]
        let failuresBefore = session.systemizeFailures.map { f in
            contrast(system, f.tokenID, f.mode) ?? "\(f.tokenID) \(f.mode == .light ? "light" : "dark")"
        }
        systemize.append("failures before: " + (failuresBefore.isEmpty ? "none" : failuresBefore.joined(separator: ", ")))
        for id in ["accent", "text.on-accent"] {
            if let inspector = session.failureInspector(id), let first = inspector.options.first {
                systemize.append("\(id) fix options: " + inspector.options.map { "\($0.title) \($0.ratioText)" }.joined(separator: ", "))
                if case .suggestion = first.fix {
                    #expect(session.applyFix(first))
                    systemize.append("applied: \(first.title)")
                }
                break
            }
        }
        for rule in DarkRule.allCases where !(session.document?.tokens.darkRules[rule] ?? false) {
            #expect(session.setDarkRule(rule.rawValue, true))
            systemize.append("dark rule on: \(rule.rawValue)")
        }
        system = try #require(session.document?.tokens)
        flow.failures = session.systemizeFailures.map { "\($0.tokenID) \($0.mode == .light ? "light" : "dark")" }
        systemize.append("failures after: " + (flow.failures.isEmpty ? "none" : flow.failures.joined(separator: ", ")))
        flow.tokenCount = system.semantic.count
        flow.ramps = system.ramps.map { ramp in
            "\(ramp.name) (\(ramp.kind == .neutral ? "neutral" : "palette")): " + ramp.stepNumbers.indices.map { i in
                "\(ramp.stepNumbers[i]) \(NumberFormat.hex(ramp.color(at: i)).lowercased())"
            }.joined(separator: ", ")
        }
        flow.contrast = ["text.primary", "text.secondary", "text.accent", "accent", "text.on-accent"].flatMap { id in
            [TokenMode.light, .dark].compactMap { contrast(system, id, $0) }
        }
        flow.steps.append(Step(name: "Systemize", detail: systemize + flow.contrast, passed: !system.ramps.isEmpty))

        // Export.
        let files = try await export(session, folder: folder)
        flow.files = files.map { "\($0.name) \(Data($0.text.utf8).count) bytes sha256 \(sha($0.text))" }
        return files
    }

    /// Save, close and open again: the document, history and branches are what was saved, and it exports the same.
    static func reopen(_ session: PaletteSession, _ env: Env, files: [(name: String, text: String)], flow: inout Flow,
                       root: URL) async throws {
        let id = try #require(session.document?.id)
        #expect(await session.flush() == nil)
        let saved = try #require(session.document)
        let savedHistory = try #require(session.history)
        session.destination = .start
        await session.settled()

        let again = await open(id, env, folder: root.appendingPathComponent("again", isDirectory: true))
        let doc = try #require(again.document)
        let history = try #require(again.history)
        let sameDoc = doc.palette == saved.palette && doc.tokens == saved.tokens && doc.roles == saved.roles
        let sameHistory = history.records == savedHistory.records && history.branches.count == savedHistory.branches.count
        #expect(sameDoc && sameHistory)
        #expect(history.branches.count >= 2)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("again"), withIntermediateDirectories: true)
        let reexported = try await export(again, folder: root.appendingPathComponent("again", isDirectory: true))
        let sameFiles = reexported.map(\.text) == files.map(\.text)
        #expect(sameFiles)
        flow.historyRecords = history.records.count
        flow.branches = history.branches.count
        flow.steps.append(Step(name: "Save, close, reopen", detail: [
            "document equal after reopening: \(sameDoc)",
            "history equal: \(sameHistory) (\(history.records.count) records, \(history.branches.count) branches)",
            "exports the same files: \(sameFiles)",
        ], passed: sameDoc && sameHistory && sameFiles))
    }

    static let report = Report()

    // MARK: Topic

    static let topicDigest = ProposalDigest.fuji

    @Test func topicFlow() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        var flow = Flow(name: "topic")

        // Topic: the keyword interpreter and seed 42, as KoppsaTopic's determinism test records them.
        let service = ProposalService(data: env.data, library: nil, defaults: env.defaults) { _ in
            KeywordInterpreter(useEmbedding: false)
        }
        let result = try await service.make(text: "mount fuji at dawn", lens: .mixed, seed: 42)
        let digest = ProposalDigest.digest(result.set)
        Self.report.topicDigest = digest
        Self.report.topicProposals = result.set.proposals.map { "\($0.label): " + $0.palette.tones.map(\.hex).joined(separator: " ") }
        #expect(digest == Self.topicDigest)
        #expect(result.set.proposals.count == 8)
        // The proposal the flow follows: the first, the best scored.
        let proposal = result.set.proposals[0]
        flow.steps.append(Step(name: "Topic", detail: [
            "\"mount fuji at dawn\", seed 42: \(result.set.proposals.count) proposals, digest \(digest)",
            "picked the first: \(proposal.label) " + proposal.palette.tones.map(\.hex).joined(separator: " "),
        ], passed: digest == Self.topicDigest && result.set.proposals.count == 8))

        let id = try await env.factory.fromTopic(proposal: proposal, set: result.set)
        let folder = env.root.appendingPathComponent("Export topic", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let session = await Self.open(id, env, folder: folder)
        let files = try await Self.iterateToExport(session, env, folder: folder, flow: &flow)
        let golden = Self.compare(files, flow: "topic")
        flow.steps.append(Step(name: "Export", detail: flow.files + ["matches the golden files: \(golden)"], passed: golden))
        try await Self.reopen(session, env, files: files, flow: &flow, root: env.root.appendingPathComponent("topic"))
        Self.report.flows["topic"] = flow
        Self.report.write()
    }

    // MARK: Image

    /// fuji.jpg as the Image door gives it, before any edit: the default roles, the Apply pairs and what Systemize
    /// shows first, with no fix applied. These are the numbers doc 07, 4 quotes.
    @Test func imageAsExtracted() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        var flow = Flow(name: "image-as-extracted")
        let model = try ImageDoorTests.model()
        await model.open(try ImageDoorTests.fuji)
        let session = PaletteSession(destination: .image)
        let id = try await model.openInIterate(factory: env.factory, session: session)
        let folder = env.root.appendingPathComponent("Export as extracted", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let window = await Self.open(id, env, folder: folder)
        let doc = try #require(window.document)
        let palette = doc.palette
        flow.paletteName = doc.name
        flow.tones = palette.tones.map(Self.describe)

        #expect(window.show(.apply))
        func role(_ name: String, _ source: RoleSource) -> String {
            switch source {
            case .tone(let id): "\(name): " + (palette.tones.first { $0.id == id }?.hex ?? "?")
            case .synthesised(let c): "\(name): synthesised \(NumberFormat.hex(c).lowercased())"
            }
        }
        let roles = doc.roles
        flow.roles = [role("background", roles.background), role("surface", roles.surface), role("text", roles.text),
                      role("accent", roles.accent), role("highlight", roles.highlight)]
        let page = try #require(window.applyContrast)
        let pairs = page.pairs.map { "\($0.name) \($0.ratio)" }
        flow.steps.append(Step(name: "Apply", detail: flow.roles + pairs + ["hint: \(page.hint)"], passed: !pairs.isEmpty))

        #expect(window.show(.systemize))
        let system = try #require(window.document?.tokens)
        flow.tokenCount = system.semantic.count
        flow.ramps = system.ramps.map { ramp in
            "\(ramp.name) (\(ramp.kind == .neutral ? "neutral" : "palette")): " + ramp.stepNumbers.indices.map { i in
                "\(ramp.stepNumbers[i]) \(NumberFormat.hex(ramp.color(at: i)).lowercased())"
            }.joined(separator: ", ")
        }
        var detail = window.systemizeFailures.map { f in
            "fails: " + (Self.contrast(system, f.tokenID, f.mode) ?? f.tokenID)
        }
        for id in ["accent", "text.on-accent"] {
            if let inspector = window.failureInspector(id) {
                detail.append("\(id) fix options: " + inspector.options.map { "\($0.title) \($0.ratioText)" }.joined(separator: ", "))
                break
            }
        }
        flow.contrast = ["bg", "text.primary", "text.secondary", "text.accent", "accent", "text.on-accent"].flatMap { id in
            [TokenMode.light, .dark].compactMap { Self.contrast(system, id, $0) }
        }
        flow.failures = window.systemizeFailures.map { "\($0.tokenID) \($0.mode == .light ? "light" : "dark")" }
        flow.steps.append(Step(name: "Systemize", detail: detail + flow.contrast, passed: !system.ramps.isEmpty))
        Self.report.flows["image-as-extracted"] = flow
        Self.report.write()
    }

    /// The five tones the Image door extracts from fuji.jpg, frozen (also in KoppsaEngine's ExtractionTuningTests).
    static let fujiHex = ["#1b2147", "#5c6493", "#b68979", "#02041e", "#e6ab5f"]

    @Test func imageFlow() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        var flow = Flow(name: "image")

        let url = try ImageDoorTests.fuji
        let model = try ImageDoorTests.model()
        await model.open(url)
        let extracted = try #require(model.result)
        #expect(extracted.tones.count == 5)
        #expect(extracted.tones.map { $0.hex.lowercased() } == Self.fujiHex)
        flow.steps.append(Step(name: "Image door", detail: [
            "fuji.jpg, 5 tones: " + extracted.tones.map(Self.describe).joined(separator: "; "),
            "names: " + extracted.tones.map { TokenSystem.hueName(of: $0.color, naming: env.data.naming) }.joined(separator: ", "),
        ], passed: extracted.tones.map { $0.hex.lowercased() } == Self.fujiHex))

        let session = PaletteSession(destination: .image)
        let id = try await model.openInIterate(factory: env.factory, session: session)
        let folder = env.root.appendingPathComponent("Export image", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let window = await Self.open(id, env, folder: folder)
        let files = try await Self.iterateToExport(window, env, folder: folder, flow: &flow)
        let golden = Self.compare(files, flow: "image")
        flow.steps.append(Step(name: "Export", detail: flow.files + ["matches the golden files: \(golden)"], passed: golden))
        try await Self.reopen(window, env, files: files, flow: &flow, root: env.root.appendingPathComponent("image"))
        Self.report.flows["image"] = flow
        Self.report.write()
    }
}

/// KoppsaTopic's determinism digest (ProposalTests.digest), for the app's own run of the same request.
enum ProposalDigest {
    /// KoppsaTopic's ProposalTests.fujiDigest.
    static let fuji = "9e76c1da25fde1978a4985e4e1646f874127fc027ce37e1cefb35fe920a5053c"

    static func digest(_ set: ProposalSet) -> String {
        var text = ""
        for p in set.proposals {
            text += p.palette.tones.map(\.hex).joined(separator: " ")
            text += "|" + p.label + "|" + String(format: "%.6f", p.score) + "\n"
        }
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

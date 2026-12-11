import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic

/// What a generated palette came from: a Seed door proposal or a Harmony door structure.
enum GeneratedKind: Sendable, Hashable {
    case seed(SeedProposalKind)
    case harmony(HarmonyStructure)

    /// The name the new palette gets: the Seed card titles of screen 11, and the harmony generator's label.
    var name: String {
        switch self {
        case .seed(let kind):
            switch kind {
            case .analogous: "Analogous"
            case .complementary: "Complementary"
            case .mutedCompanion: "Muted companion"
            case .highContrast: "High contrast"
            }
        case .harmony(let structure):
            switch structure {
            case .analogous: "Analogous"
            case .complementary: "Complementary"
            case .split: "Split complementary"
            case .triad: "Triad"
            case .square: "Square"
            case .rectangle: "Rectangle"
            }
        }
    }
}

/// Makes new palettes in the store. The library is only read: a library palette is copied, never changed.
struct PaletteFactory: Sendable {
    enum FactoryError: Error, Sendable, Hashable {
        case notInLibrary(String)
    }

    /// Set when the first palette is created; Start shows first launch until then (and while the store is empty).
    static let createdFirstPaletteKey = "createdFirstPalette"

    let store: PaletteStore
    let catalog: LibraryCatalog
    let naming: Naming
    let defaults: UserDefaults

    /// A new palette from a library palette: its tones, the engine's default roles, the token system built from
    /// them, the library palette's name, and its id as the origin. Returns the new palette's id.
    func fromLibrary(id: String) async throws -> UUID {
        guard let palette = catalog.palette(id: id), let entry = catalog.entry(id: id) else {
            throw FactoryError.notInLibrary(id)
        }
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        let doc = try await store.create(name: entry.file.name, palette: palette, roles: roles, tokens: tokens,
                                         topic: nil, libraryOrigin: id)
        defaults.set(true, forKey: Self.createdFirstPaletteKey)
        return doc.id
    }

    /// A new palette from a Topic proposal: its palette, the engine's default roles, the token system, the
    /// proposal's label as the name, and the provenance that rebuilds the set (doc 03 section 12): the text, the
    /// matched IDs, the targets, the lens and the seed.
    func fromTopic(proposal: Proposal, set: ProposalSet) async throws -> UUID {
        let palette = proposal.palette
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        let topic = TopicProvenance(text: set.text, matched: ProposalService.matchedIDs(set.targets),
                                    targets: set.targets, lens: set.targets.lens, seed: set.seed)
        let doc = try await store.create(name: proposal.label, palette: palette, roles: roles, tokens: tokens,
                                         topic: topic, libraryOrigin: nil)
        defaults.set(true, forKey: Self.createdFirstPaletteKey)
        return doc.id
    }

    /// A new palette from an Image door extraction: the extracted tones, the engine's default roles, the token
    /// system, and the file name without its extension as the name. Writes origin.jpg (at most 512 px) from the
    /// decoded thumbnail; the source file is never copied.
    func fromImage(result: ExtractionResult, url: URL) async throws -> UUID {
        // Audit 1, S28: "fuji_dawn-2024.jpg" is "fuji dawn 2024", within 40 characters.
        let name = NameClip.fromFileName(url.lastPathComponent)
        let palette = try Palette(name: name, tones: result.tones,
                                  source: .image(imageID: result.imageID, fileName: url.lastPathComponent))
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        let doc = try await store.create(name: name, palette: palette, roles: roles, tokens: tokens,
                                         topic: nil, libraryOrigin: nil)
        try await store.writeOrigin(result.thumbnail, for: doc.id)
        defaults.set(true, forKey: Self.createdFirstPaletteKey)
        return doc.id
    }

    /// A new palette from the Seed or Harmony door: the generated palette, the engine's default roles, the token
    /// system, and the kind's name.
    func fromGenerated(palette: Palette, kind: GeneratedKind) async throws -> UUID {
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        let doc = try await store.create(name: kind.name, palette: palette, roles: roles, tokens: tokens,
                                         topic: nil, libraryOrigin: nil)
        defaults.set(true, forKey: Self.createdFirstPaletteKey)
        return doc.id
    }
}

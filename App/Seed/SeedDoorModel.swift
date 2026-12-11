import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary

/// One tone of a proposal's strip (screen 11).
struct SeedStripTone: Sendable, Hashable {
    let colour: OKLCH
    let locked: Bool
}

/// One proposal card (screen 11): its strip lightest first, its title and the contrast line.
struct SeedCard: Sendable, Hashable, Identifiable {
    let kind: SeedProposalKind
    let title: String
    let tones: [SeedStripTone]
    /// "text 13.8:1 · seed 7.3:1": the default roles' text on their background, and the seed on that background.
    let contrast: String

    var id: SeedProposalKind { kind }
}

/// The Seed colour door (screen 11, doc 02 8.1): one seed, locked, and the generator's four proposals around it.
/// The field takes the forms SeedColourParser reads; anything else keeps the last valid seed and its proposals and
/// shows "Not a colour Koppsa can read" (doc 06 4.5).
@Observable @MainActor final class SeedDoorModel {
    /// Fuji from the example content (doc 07 section 4), as screen 11 draws it.
    // Safe: a constant hex from the design tokens; tests read it.
    static let exampleSeed = OKLCH(hex: KColor.exampleSeedHex)!

    /// What the field holds.
    private(set) var text: String
    private(set) var seed: OKLCH
    private(set) var proposals: [SeedProposal]
    /// Audit 2, I62 (decided): the proposal chosen with the arrows or a click, opened by Return, as on Topic. None
    /// until one is chosen, so screen 11 draws no outline at rest.
    var selected: Int?

    /// Arrows: the first one chooses the first card; then they move through the two columns, staying in range.
    func move(by offset: Int) {
        let count = proposals.count
        guard count > 0 else { return }
        let before = selected
        if let s = selected { selected = min(max(0, s + offset), count - 1) } else { selected = 0 }
        // Audit 4, A21: the card an arrow lands on is spoken.
        if selected != before, let i = selected, cards.indices.contains(i) { KAnnounce.post(cards[i].title) }
    }

    var selectedKind: SeedProposalKind? {
        guard let s = selected, proposals.indices.contains(s) else { return nil }
        return proposals[s].kind
    }

    init(seed: OKLCH = exampleSeed) {
        self.seed = seed
        self.text = Self.hex(seed)
        self.proposals = SeedGenerator.proposals(seed: seed)
    }

    /// Group 7A (C47): every form SeedColourParser reads. Nil for anything else.
    static func parse(_ text: String) -> OKLCH? { SeedColourParser.parse(text)?.colour }

    static let unreadable = "Not a colour Koppsa can read"
    static let clampedNote = "clamped to sRGB"

    /// C48: under the field while the text is not a colour (the last valid seed stays).
    private(set) var error: String?
    /// Under the field when the colour typed lay outside sRGB and was brought in.
    private(set) var note: String?

    /// Audit 2, I35 (decided): how long typing rests before text that is not a whole hex value is applied.
    static let settleDelay: Duration = .milliseconds(400)
    /// Waits out the pause; tests replace it to settle at once.
    @ObservationIgnored var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// A whole hex value (6 or 8 digits, with or without #): applied as it is typed.
    nonisolated static func appliesLive(_ text: String) -> Bool {
        var digits = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if digits.hasPrefix("#") { digits = digits.dropFirst() }
        return [6, 8].contains(digits.count) && digits.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// Typing in the field. Audit 2, I35 (decided): a whole hex value (6 or 8 digits) becomes the seed at once; any
    /// other text is applied after a 400 ms pause (or at once by Return, `commit()`), so "#1f4" on the way to
    /// "#1f40b6" never flashes the proposals. Text that is not a colour keeps the last seed and marks the field
    /// once it settles (an empty field shows nothing).
    func setText(_ value: String) {
        text = value
        pending?.cancel()
        pending = nil
        if Self.appliesLive(value) || value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            settle()
            return
        }
        let sleep = sleep
        pending = Task { [weak self] in
            do { try await sleep(Self.settleDelay) } catch { return }
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    /// Return: what was typed applies now.
    func commit() {
        pending?.cancel()
        pending = nil
        settle()
    }

    /// The text as typed, applied: a colour becomes the seed; anything else marks the field.
    private func settle() {
        if let r = SeedColourParser.parse(text) {
            use(r.colour)
            error = nil
            note = r.clamped ? Self.clampedNote : nil
        } else {
            error = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Self.unreadable
            note = nil
        }
    }

    /// A new seed, from the field or the screen. The field shows it as hex.
    func setSeed(_ colour: OKLCH) {
        pending?.cancel()
        pending = nil
        use(colour)
        text = Self.hex(colour)
        error = nil
        note = nil
    }

    private func use(_ colour: OKLCH) {
        guard colour != seed else { return }
        seed = colour
        proposals = SeedGenerator.proposals(seed: colour)
    }

    /// A colour picked from the screen with no image open (H6) becomes the seed; the hand-over is cleared.
    func consumePending(in session: PaletteSession) {
        guard let colour = session.pendingSeedColor else { return }
        session.pendingSeedColor = nil
        setSeed(colour)
    }

    /// Creates the proposal's palette and opens it in Iterate.
    @discardableResult
    func open(_ kind: SeedProposalKind, factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        let id = try await createPalette(kind, factory: factory)
        session.destination = .palette(id)
        return id
    }

    /// The proposal's palette, saved in Your library as Open in Iterate saves it (name, tones, the locked seed).
    func createPalette(_ kind: SeedProposalKind, factory: PaletteFactory) async throws -> UUID {
        guard let proposal = proposals.first(where: { $0.kind == kind }) else { throw CancellationError() }
        return try await factory.fromGenerated(palette: proposal.palette, kind: .seed(kind))
    }

    /// The palette "Make a wallpaper" saved, per proposal.
    @ObservationIgnored let wallpaperMemo = ProposalPaletteMemo()

    /// "Make a wallpaper" on a card (doc 10 2): the proposal saved once, then a wallpaper from it; the door keeps
    /// its seed and proposals. Returns the palette's id.
    @discardableResult
    func makeWallpaper(_ kind: SeedProposalKind, factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        guard let proposal = proposals.first(where: { $0.kind == kind }) else { throw CancellationError() }
        return try await session.makeWallpaper(proposal: AnyHashable(proposal), memo: wallpaperMemo) {
            try await createPalette(kind, factory: factory)
        }
    }

    // MARK: What the screen shows

    /// "#1f40b6": the seed as shown (mapped into sRGB when it lies outside).
    var hexText: String { Self.hex(seed) }

    /// "L 43.1 · C 0.190 · H 266" (doc 07 8.1: never the function's name).
    var lchText: String { Self.lch(seed) }

    var cards: [SeedCard] {
        proposals.map { p in
            let tones = p.palette.tones
                .sorted { $0.color.L != $1.color.L ? $0.color.L > $1.color.L : $0.id.uuidString < $1.id.uuidString }
                .map { SeedStripTone(colour: $0.color, locked: $0.locked) }
            return SeedCard(kind: p.kind, title: GeneratedKind.seed(p.kind).name, tones: tones,
                            contrast: Self.contrast(p.palette))
        }
    }

    static func hex(_ c: OKLCH) -> String { c.mapped(to: .sRGB).hex.lowercased() }

    static func lch(_ c: OKLCH) -> String {
        String(format: "L %.1f · C %.3f · H %.0f", c.L * 100, c.C, c.h)
    }

    /// The default roles' text and the seed, each against the default background (WCAG 2).
    static func contrast(_ palette: Palette) -> String {
        let roles = Roles.automatic(for: palette)
        let tones = palette.displayed.tones
        func colour(_ s: RoleSource) -> OKLCH? {
            switch s {
            case .tone(let id): tones.first { $0.id == id }?.color
            case .synthesised(let c): c
            }
        }
        guard let bg = colour(roles.background), let text = colour(roles.text), let seed = tones.first?.color else {
            return ""
        }
        return String(format: "text %.1f:1 · seed %.1f:1", WCAG.ratio(text, bg), WCAG.ratio(seed, bg))
    }
}

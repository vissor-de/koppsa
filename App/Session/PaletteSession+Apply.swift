import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import SwiftUI

// MARK: Models

/// The two previews on Apply (doc 07 6.4): Page (screen 17) and App (screen 62).
enum ApplyPreviewKind: String, CaseIterable, Hashable, Sendable {
    case page, app

    var title: String { self == .page ? "Page" : "App" }

    /// The colour slots each preview paints with: nothing in a preview has a colour of its own.
    var slots: [ApplySlot] {
        switch self {
        case .page: [.ground, .text, .surface, .onSurface, .accent, .onAccent, .accentText, .highlight, .onHighlight]
        case .app: [.ground, .text, .surface, .onSurface, .accent, .onAccent, .highlight, .onHighlight]
        }
    }
}

/// Where a preview colour comes from: a role of the palette, or a semantic token (its effective ref after
/// enforcement) in the mode shown.
enum ApplyPaint: Hashable, Sendable {
    case role(Role)
    case token(String)
}

/// The colours a preview paints with.
enum ApplySlot: String, CaseIterable, Hashable, Sendable {
    /// The page or app ground, and the text on it (lines and outlines are this text at lower opacity, as drawn).
    case ground, text
    /// Cards, and their text and icons.
    case surface, onSurface
    /// Buttons, the logo ring, the selected item, and the label on them.
    case accent, onAccent
    /// Accent-coloured text on the ground ("Read the journal").
    case accentText
    /// Pills, the "New" badge, the second stat card, and the label on them.
    case highlight, onHighlight
}

/// One preview's resolved colours: each slot's source and its colour.
struct ApplyColours: Hashable, Sendable {
    let dark: Bool
    let paints: [ApplySlot: ApplyPaint]
    let colours: [ApplySlot: OKLCH]

    // Safe: resolve sets all nine slots or returns nil, so every slot is present.
    func paint(_ slot: ApplySlot) -> ApplyPaint { paints[slot]! }
    func colour(_ slot: ApplySlot) -> OKLCH { colours[slot]! }
    func color(_ slot: ApplySlot) -> Color { KTrackGradient.colour(colour(slot)) }

    /// Light: the roles, as screens 17 and 62 draw them. Dark: the token system's dark refs (doc 05 section 4);
    /// Highlight has no token, so it keeps its tone, with whichever of the dark ground and text reads best on it.
    static func resolve(roles map: RoleMap, palette: Palette, tokens: TokenSystem, dark: Bool) -> ApplyColours? {
        func ratio(_ a: OKLCH, _ b: OKLCH) -> Double { WCAG.ratio(a.mapped(to: .sRGB), b.mapped(to: .sRGB)) }
        var paints: [ApplySlot: ApplyPaint] = [:], colours: [ApplySlot: OKLCH] = [:]
        func set(_ slot: ApplySlot, _ paint: ApplyPaint) throws {
            paints[slot] = paint
            switch paint {
            case .role(let r): colours[slot] = Roles.color(map[r], in: palette)
            case .token(let id): colours[slot] = try tokens.resolveEffective(tokenID: id, mode: dark ? .dark : .light)
            }
        }
        /// Ground or text, whichever has the higher contrast on the fill (Roles.onColor's rule).
        func on(_ fill: ApplySlot) throws {
            // Safe: every slot is present (see paint(_:)); "on" + a fill slot names an existing case.
            let f = colours[fill]!, g = colours[.ground]!, t = colours[.text]!
            let ground = ratio(g, f) >= ratio(t, f)
            try set(ApplySlot(rawValue: "on" + fill.rawValue.prefix(1).uppercased() + fill.rawValue.dropFirst())!,
                    ground ? paints[.ground]! : paints[.text]!)
        }
        do {
            if dark {
                try set(.ground, .token("bg"))
                try set(.text, .token("text.primary"))
                try set(.surface, .token("surface"))
                try on(.surface)
                try set(.accent, .token("accent"))
                try set(.onAccent, .token("text.on-accent"))
                try set(.accentText, .token("text.accent"))
                try set(.highlight, .role(.highlight))
                try on(.highlight)
            } else {
                try set(.ground, .role(.background))
                try set(.text, .role(.text))
                try set(.surface, .role(.surface))
                try on(.surface)
                try set(.accent, .role(.accent))
                try on(.accent)
                try set(.accentText, .role(.accent))
                try set(.highlight, .role(.highlight))
                try on(.highlight)
            }
        } catch {
            return nil
        }
        return ApplyColours(dark: dark, paints: paints, colours: colours)
    }
}

extension RoleMap {
    subscript(_ role: Role) -> RoleSource {
        get {
            switch role {
            case .background: background
            case .surface: surface
            case .text: text
            case .accent: accent
            case .highlight: highlight
            }
        }
        set {
            switch role {
            case .background: background = newValue
            case .surface: surface = newValue
            case .text: text = newValue
            case .accent: accent = newValue
            case .highlight: highlight = newValue
            }
        }
    }
}

extension Role {
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// The role bar's order (screen 17).
    static let barOrder: [Role] = [.background, .surface, .text, .accent, .highlight]
}

/// One role in the role bar (screen 17): its title, the tone it holds and that tone's colour.
struct RoleBarItem: Hashable, Sendable, Identifiable {
    let role: Role
    let title: String
    let toneName: String
    let colour: OKLCH
    /// Doc 06 4.7's states (E9): "Added for contrast" on a role a synthesised colour fills, "Accent is below 3:1 on
    /// the background" on the accent when the engine's fallback was used; nil otherwise.
    var marker: String? = nil
    var id: Role { role }
    /// Audit 4, A14: the card's tooltip, its whole text, for the 1200 and 1320 widths that cut the labels.
    var help: String { "\(title): \(toneName)" }

    nonisolated static let addedForContrast = "Added for contrast"
    nonisolated static let accentBelow = "Accent is below 3:1 on the background"
}

/// A tone in a role's menu; off when the engine's rules do not allow it there.
struct RoleChoice: Hashable, Sendable, Identifiable {
    let toneID: UUID
    let name: String
    let colour: OKLCH
    let selected: Bool
    let enabled: Bool
    var id: UUID { toneID }
}

/// The inspector on Apply (screens 17 and 62): the text pairs of the preview shown, their WCAG 2 ratios and grades.
struct ApplyContrastModel: Hashable, Sendable {
    struct Pair: Hashable, Sendable, Identifiable {
        let name: String
        let fill: OKLCH
        let ink: OKLCH
        /// "16.33".
        let ratio: String
        let value: Double
        let grade: ToneInspectorModel.Grade
        /// The token behind the pair's text, which "Fix in Systemize" selects (E16).
        var tokenID: String? = nil
        var id: String { name }
    }

    /// "Contrast on this page" or "Contrast in this app".
    let subtitle: String
    /// "5 pairs".
    let title: String
    let pairs: [Pair]
    let hint: String
    /// "Open Systemize" or "Fix in Systemize".
    let action: String
}

/// Screen 18: the current mapping, then the engine's other role mappings (doc 02 10.2).
struct RoleShuffleModel: Hashable, Sendable {
    struct Option: Hashable, Sendable, Identifiable {
        let index: Int
        let map: RoleMap
        /// "Current", "Night ground", or "Snow, Night accent" for a ground already shown.
        let label: String
        /// Text and accent against the ground, one decimal: "16.3", "7.4".
        let text: String
        let accent: String
        let textLow: Bool
        let accentLow: Bool
        /// Background, surface, text, accent, highlight.
        let swatches: [OKLCH]
        let current: Bool
        var id: Int { index }
    }

    let title: String
    /// "Same five tones, six ways to spread them".
    let subtitle: String
    let options: [Option]
}

/// The page and app content, copied from screens 17 and 62. No word in it names a real brand, company, product,
/// person or place, so nothing was replaced ("Oriel" is doc 07's invented studio).
enum ApplyCopy {
    struct Replacement: Hashable, Sendable {
        let original: String
        let replacement: String
    }

    static let replacedNames: [Replacement] = []

    struct Card: Hashable, Sendable {
        let icon: TablerIcon
        let title: String
        let body: String
        let badge: String?
    }

    struct Page: Sendable {
        let studio = "Oriel"
        let nav = ["Work", "Studio", "Journal", "Contact"]
        let cta = "Start a project"
        let pill = "Brand and product studio"
        let headline = ["Design systems", "that hold up."]
        let body = "We build identities and interfaces as one system, so the brand still looks like itself on screen number two hundred."
        let primary = "See the work"
        let secondary = "Read the journal"
        let cards = [
            Card(icon: .palette, title: "Brand", body: "Names, marks and the rules that keep them consistent.", badge: nil),
            Card(icon: .layoutDashboard, title: "Product", body: "Interfaces for teams that ship every week.", badge: "New"),
            Card(icon: .stack2, title: "Systems", body: "Tokens and components your developers can trust.", badge: nil),
        ]
    }

    struct Stat: Hashable, Sendable {
        let label: String
        let value: String
        let note: String
    }

    struct Row: Hashable, Sendable {
        let name: String
        let date: String
        let status: String
    }

    struct App: Sendable {
        let workspace = "Workspace"
        let nav = ["Overview", "Projects", "Reports", "Settings"]
        let title = "Overview"
        let share = "Share"
        let newProject = "New project"
        let stats = [
            Stat(label: "Active projects", value: "24", note: "+3 this week"),
            Stat(label: "Completion", value: "68%", note: "On track"),
            Stat(label: "Hours logged", value: "312", note: "−4% vs last week"),
        ]
        let rows = [
            Row(name: "Spring campaign", date: "Today", status: "In review"),
            Row(name: "Annual report", date: "Yesterday", status: "Draft"),
            Row(name: "Onboarding flow", date: "3 Dec", status: "Live"),
            Row(name: "Pricing page", date: "2 Dec", status: "Live"),
            Row(name: "Investor deck", date: "1 Dec", status: "Draft"),
            Row(name: "Help centre", date: "28 Nov", status: "In review"),
        ]
        let team = "Team"
        let initials = ["LM", "JS", "AK", "+4"]
        let storage = "Storage"
        let storageValue = "68% of 50 GB"
        /// The storage bar's fill, as drawn.
        let storageFill = 0.68
    }

    static let page = Page()
    static let app = App()

    static var all: [String] {
        let p = page, a = app
        return [p.studio] + p.nav + [p.cta, p.pill] + p.headline + [p.body, p.primary, p.secondary]
            + p.cards.flatMap { [$0.title, $0.body] + ($0.badge.map { [$0] } ?? []) }
            + [a.workspace] + a.nav + [a.title, a.share, a.newProject]
            + a.stats.flatMap { [$0.label, $0.value, $0.note] } + a.rows.flatMap { [$0.name, $0.date, $0.status] }
            + [a.team] + a.initials + [a.storage, a.storageValue]
    }
}

/// The single keys of Apply (doc 07 7.3). They work only when no text field has focus.
enum ApplyKey {
    enum Action: Sendable, Hashable {
        /// D: light or dark preview.
        case toggleMode
        /// ⇧R: role shuffle.
        case roleShuffle
    }

    static func command(_ action: Action) -> CommandID {
        switch action {
        case .toggleMode: .lightPreview
        case .roleShuffle: .roleShuffle
        }
    }

    /// The table's keys for Apply. D is on the menu bar (View > Light preview); the view handles ⇧R.
    static func action(characters: String, modifiers: NSEvent.ModifierFlags) -> Action? {
        [Action.roleShuffle, .toggleMode].first {
            Shortcuts.keys(command($0))?.matches(characters: characters, modifiers: modifiers) == true
        }
    }
}

// MARK: Session

extension PaletteSession {
    /// The preview's colours in the mode shown.
    var applyColours: ApplyColours? { applyColours(dark: applyDark) }

    func applyColours(dark: Bool) -> ApplyColours? {
        guard let doc = document else { return nil }
        return ApplyColours.resolve(roles: doc.roles, palette: doc.palette, tokens: doc.tokens, dark: dark)
    }

    /// D (doc 07 7.3).
    func toggleApplyMode() { applyDark.toggle() }

    func perform(_ action: ApplyKey.Action) {
        switch action {
        case .toggleMode: toggleApplyMode()
        case .roleShuffle: roleShuffle()
        }
    }

    /// The name a role source shows: its tone's name, or the hex of a made colour.
    func roleName(_ source: RoleSource) -> String {
        switch source {
        case .tone(let id):
            guard let t = (palette?.tones ?? []).first(where: { $0.id == id }) else { return "" }
            return toneName(t)
        case .synthesised(let c):
            return displayHex(c)
        }
    }

    // MARK: Role bar

    var roleBar: [RoleBarItem] {
        guard let doc = document else { return [] }
        return Role.barOrder.map { r in
            var marker: String?
            if case .synthesised = doc.roles[r] { marker = RoleBarItem.addedForContrast }
            if r == .accent, doc.roles.lowContrastAccent { marker = RoleBarItem.accentBelow }
            return RoleBarItem(role: r, title: r.title, toneName: roleName(doc.roles[r]),
                               colour: Roles.color(doc.roles[r], in: doc.palette), marker: marker)
        }
    }

    // MARK: Reset roles and dropping a swatch (doc 06 4.7)

    /// The engine's own roles for the palette (doc 02 10.1): what Reset roles restores.
    var automaticRoles: RoleMap? { document.map { Roles.automatic(for: $0.palette) } }

    /// Why Reset roles is off, for its tooltip; nil when it can run.
    var resetRolesUnavailableReason: String? {
        guard let doc = document, let auto = automaticRoles else { return "Open a palette to reset its roles" }
        return doc.roles == auto ? "The roles are already the palette’s own" : nil
    }

    /// Reset roles (E10): back to the engine's roles, as one change.
    @discardableResult func resetRoles() -> Bool {
        guard resetRolesUnavailableReason == nil, let auto = automaticRoles else { return false }
        return applyRoles(auto)
    }

    /// The palette tone a dropped swatch names (E8): a role card's own drag, or a hex in any format Koppsa copies
    /// (the first #rrggbb in the text), matched to a tone of the displayed palette.
    func droppedTone(_ text: String) -> UUID? {
        guard let doc = document else { return nil }
        if let id = UUID(uuidString: text.trimmingCharacters(in: .whitespacesAndNewlines)),
           doc.palette.tones.contains(where: { $0.id == id }) { return id }
        guard let range = text.range(of: "#[0-9a-fA-F]{6}", options: .regularExpression) else { return nil }
        let hex = text[range].lowercased()
        return doc.palette.displayed.tones.first { $0.hex.lowercased() == hex }?.id
    }

    nonisolated static let dropNotATone = "Drop a tone of this palette onto a role"

    /// A swatch dropped onto a role (E8): that role takes the tone, as its menu would; a colour that is not one of
    /// the palette's tones is refused with the info toast.
    @discardableResult func dropOnRole(_ role: Role, text: String) -> Bool {
        guard let id = droppedTone(text) else {
            toastCenter.push(.message(Self.dropNotATone), kind: .info)
            return false
        }
        return setRole(role, to: id)
    }

    /// The text a role card drags: its tone's id, read back by `droppedTone`; a made colour drags its hex.
    func roleDragText(_ role: Role) -> String {
        guard let doc = document else { return "" }
        switch doc.roles[role] {
        case .tone(let id): return id.uuidString
        case .synthesised(let c): return NumberFormat.hex(c)
        }
    }

    /// A role's menu: every tone, the held one ticked. Highlight offers only tones at least 60° from the accent's
    /// hue, and the accent itself (doc 02 10.1).
    func roleChoices(for role: Role) -> [RoleChoice] {
        guard let doc = document else { return [] }
        let accent = Roles.color(doc.roles.accent, in: doc.palette)
        return doc.palette.displayed.tones.map { t in
            var enabled = true
            if role == .highlight, doc.roles.accent != .tone(t.id), accent.hasHue, t.color.hasHue {
                enabled = abs(Hue.difference(from: accent.h, to: t.color.h)) >= Self.highlightHueGap
            }
            return RoleChoice(toneID: t.id, name: toneName(t), colour: t.color.mapped(to: .sRGB),
                              selected: doc.roles[role] == .tone(t.id), enabled: enabled)
        }
    }

    static let highlightHueGap = 60.0

    /// The role map with `role` set to a tone. A tone another role holds is swapped: that role takes the changed
    /// role's old source, except where the engine lets roles share (Surface with Text, Highlight with Accent).
    /// Surface never equals the background (it falls back to the text, as in doc 02 10.1 rule 4); a highlight that
    /// ends up nearer than 60° to the accent is chosen again by rule 5.
    func roles(setting role: Role, to toneID: UUID, in map: RoleMap, palette: Palette) -> RoleMap {
        var m = map
        let old = m[role], new = RoleSource.tone(toneID)
        guard old != new else { return m }
        m[role] = new
        let shares: Set<Set<Role>> = [[.surface, .text], [.highlight, .accent]]
        for r in Role.barOrder where r != role && m[r] == new && !shares.contains([r, role]) {
            m[r] = old
        }
        if m.surface == m.background { m.surface = m.text }
        let tones = palette.displayed.tones
        let accent = Roles.color(m.accent, in: palette)
        func far(_ c: OKLCH) -> Bool {
            !(accent.hasHue && c.hasHue) || abs(Hue.difference(from: accent.h, to: c.h)) >= Self.highlightHueGap
        }
        if role != .highlight, m.highlight != m.accent, !far(Roles.color(m.highlight, in: palette)) {
            let held = Set([m.background, m.text, m.surface, m.accent])
            let free = tones.filter { !held.contains(.tone($0.id)) }
            let pick = free.filter { far($0.color) }.max { $0.color.C < $1.color.C }
                ?? free.max { $0.color.C < $1.color.C }
            m.highlight = pick.map { .tone($0.id) } ?? m.accent
        }
        let a = Roles.color(m.accent, in: palette), g = Roles.color(m.background, in: palette)
        m.lowContrastAccent = !(a.C >= 0.08 && WCAG.ratio(a.mapped(to: .sRGB), g.mapped(to: .sRGB)) >= 3.0)
        return m
    }

    /// Picking a tone in a role's menu: one roles change.
    @discardableResult func setRole(_ role: Role, to toneID: UUID) -> Bool {
        guard let doc = document, doc.palette.tones.contains(where: { $0.id == toneID }) else { return false }
        return applyRoles(roles(setting: role, to: toneID, in: doc.roles, palette: doc.palette))
    }

    /// A new role map as one change (HistoryChange.roles): tokens rebuilt (doc 05 4.2), document updated, history
    /// and autosave handed the change. False when nothing changes.
    @discardableResult func applyRoles(_ map: RoleMap) -> Bool {
        guard var doc = document, let env = environment, map != doc.roles else { return false }
        // X2: while an earlier state is previewed, nothing changes until it is restored (D114).
        if refusesEditWhilePreviewingHistory() { return false }
        previewPalette = nil
        historyPreviewID = nil
        doc.roles = map
        doc.tokens = TokenSystem.rebuild(from: doc.tokens, palette: doc.palette, roles: map, naming: env.naming)
        document = doc
        changeCount += 1
        saveState = .unsaved
        pendingRecords = true
        cursorMovePending = false
        note(doc, [HistoryChangeInput(change: .roles(map), parent: nextParent)])
        nextParent = nil
        return true
    }

    // MARK: Contrast (inspector)

    var applyContrast: ApplyContrastModel? {
        guard let c = applyColours, let doc = document else { return nil }
        func name(_ slot: ApplySlot) -> String {
            switch c.paint(slot) {
            case .role(let r): roleName(doc.roles[r])
            case .token(let id): id
            }
        }
        func pair(_ label: String?, ink: ApplySlot, on fill: ApplySlot) -> ApplyContrastModel.Pair {
            let r = WCAG.ratio(c.colour(ink).mapped(to: .sRGB), c.colour(fill).mapped(to: .sRGB))
            return .init(name: label ?? "\(name(ink)) on \(name(fill))", fill: c.colour(fill), ink: c.colour(ink),
                         ratio: String(format: "%.2f", r), value: r, grade: ToneInspectorModel.Grade(r),
                         tokenID: Self.token(for: ink, in: c))
        }
        switch applyPreview {
        case .page:
            let pairs = [pair(nil, ink: .text, on: .ground), pair(nil, ink: .onSurface, on: .surface),
                         pair(nil, ink: .onHighlight, on: .highlight), pair(nil, ink: .onAccent, on: .accent),
                         pair(nil, ink: .accentText, on: .ground)]
            return ApplyContrastModel(subtitle: "Contrast on this page", title: "\(pairs.count) pairs", pairs: pairs,
                                      hint: Self.pageHint(pairs), action: "Open Systemize")
        case .app:
            let pairs = [pair("Text on background", ink: .text, on: .ground),
                         pair("Text on cards", ink: .onSurface, on: .surface),
                         pair("Label on accent", ink: .onAccent, on: .accent),
                         pair("Label on highlight", ink: .onHighlight, on: .highlight)]
            return ApplyContrastModel(
                subtitle: "Contrast in this app", title: "\(pairs.count) pairs", pairs: pairs,
                hint: "Interfaces lean on small text: table rows, tags, nav labels. Pairs that pass on a website headline can fail here, so App view checks everything at 13 px.",
                action: "Fix in Systemize")
        }
    }

    /// The semantic token a preview slot's text comes from (doc 05 4.2's role tokens), for E16.
    nonisolated static func token(for slot: ApplySlot, in c: ApplyColours) -> String? {
        switch slot {
        case .onAccent: return "text.on-accent"
        case .accentText: return "text.accent"
        default: break
        }
        switch c.paint(slot) {
        case .token(let id): return id
        case .role(let r):
            switch r {
            case .background: return "bg"
            case .surface: return "surface"
            case .text: return "text.primary"
            case .accent: return "accent"
            case .highlight: return nil
            }
        }
    }

    /// The inspector's way to Systemize (E16, doc 07 6.4): Systemize in the preview's mode, with the weakest failing
    /// pair's token selected; with no failing pair on the preview, the first failing token of that mode; with none,
    /// Systemize as it was.
    @discardableResult func openSystemizeFromApply() -> Bool {
        let mode: TokenMode = applyDark ? .dark : .light
        let failing = applyContrast?.pairs.filter { $0.grade != .aa }.min { $0.value < $1.value }
        guard show(.systemize) else { return false }
        setSystemizeDark(applyDark)
        let tokens = shownTokens?.semantic ?? []
        if let id = failing?.tokenID, tokens.contains(where: { $0.id == id }) {
            selectToken(id, mode: mode)
        } else if let f = systemizeFailures.first(where: { $0.mode == mode }) {
            selectToken(f.tokenID, mode: mode)
        }
        return true
    }

    /// Screen 17's hint, which names the weakest pair. A failing pair (not drawn) is named with its ratio and the
    /// way to Systemize.
    static func pageHint(_ pairs: [ApplyContrastModel.Pair]) -> String {
        guard let weakest = pairs.min(by: { $0.value < $1.value }) else { return "" }
        let failing = pairs.filter { $0.value < 4.5 }
        if failing.isEmpty {
            return "All \(numberWord(pairs.count)) pairs pass 4.5:1 for small text. The weakest is \(weakest.name) at \(weakest.ratio):1."
        }
        let count = failing.count == 1 ? "One pair is" : "\(numberWord(failing.count).capitalized) pairs are"
        return "\(count) below 4.5:1 for small text. The weakest is \(weakest.name) at \(weakest.ratio):1; Systemize can move it to a passing step."
    }

    static func numberWord(_ n: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }

    // MARK: Role shuffle (screen 18)

    /// The engine's mappings (doc 02 10.2) other than the current one, in the engine's order.
    var roleAlternatives: [RoleMap] {
        guard let doc = document else { return [] }
        return Roles.shuffled(for: doc.palette).filter { $0 != doc.roles }
    }

    /// Opening the grid changes nothing (E5): the roles stay as they are until a card is chosen.
    func openRoleShuffle() {
        guard document != nil else { return }
        // The engine's order first (screen 18); Shuffle again draws a new one.
        roleShuffleSeed = 0
        roleShuffleSelected = 0
        roleShuffleOpen = true
    }

    /// Audit 2, I62 (decided): the arrows choose a card in the grid (rows of `columns`), as on Topic.
    func moveRoleSelection(by offset: Int) {
        guard let count = roleShuffleModel?.options.count, count > 0 else { return }
        roleShuffleSelected = min(max(0, roleShuffleSelected + offset), count - 1)
    }

    /// Return: the chosen card, as a click on it.
    @discardableResult func pickSelectedRoleOption() -> Bool { pickRoleOption(roleShuffleSelected) }

    /// Esc, a click outside the cards, or leaving Apply: the grid closes with no change.
    func closeRoleShuffle() { roleShuffleOpen = false }

    /// ⇧R and the Role shuffle button open the grid; in the grid, ⇧R and Shuffle again show the other mappings in
    /// a fresh order. Neither changes the roles. False when there is no palette.
    @discardableResult func roleShuffle() -> Bool {
        guard document != nil else { return false }
        if roleShuffleOpen { roleShuffleSeed = max(1, seedSource()); roleShuffleSelected = 0 } else { openRoleShuffle() }
        return true
    }

    /// Clicking a card: "Current" closes the grid and keeps the roles (E19); another card applies its mapping as
    /// one change (one ⌘Z) and closes the grid.
    @discardableResult func pickRoleOption(_ index: Int) -> Bool {
        guard let model = roleShuffleModel, model.options.indices.contains(index) else { return false }
        let option = model.options[index]
        roleShuffleOpen = false
        if option.current { return true }
        return applyRoles(option.map)
    }

    var roleShuffleModel: RoleShuffleModel? {
        guard roleShuffleOpen, let doc = document else { return nil }
        var rng = SplitMix64(seed: roleShuffleSeed)
        let others = roleShuffleSeed == 0 ? roleAlternatives : roleAlternatives.shuffled(using: &rng)
        let maps = Array(([doc.roles] + others).prefix(6))
        let p = doc.palette
        var grounds = Set<RoleSource>()
        let options = maps.enumerated().map { i, m -> RoleShuffleModel.Option in
            let g = Roles.color(m.background, in: p)
            func r(_ s: RoleSource) -> Double { WCAG.ratio(Roles.color(s, in: p).mapped(to: .sRGB), g.mapped(to: .sRGB)) }
            let label: String
            if i == 0 {
                label = "Current"
            } else if grounds.contains(m.background) {
                label = "\(roleName(m.background)), \(roleName(m.accent)) accent"
            } else {
                label = "\(roleName(m.background)) ground"
            }
            grounds.insert(m.background)
            let text = r(m.text), accent = r(m.accent)
            return .init(index: i, map: m, label: label, text: String(format: "%.1f", text),
                         accent: String(format: "%.1f", accent), textLow: text < 4.5, accentLow: accent < 3.0,
                         swatches: Role.barOrder.map { Roles.color(m[$0], in: p) }, current: i == 0)
        }
        return RoleShuffleModel(title: "Role shuffle",
                                subtitle: "Same \(Self.numberWord(p.tones.count)) tones, \(Self.numberWord(options.count)) ways to spread them",
                                options: options)
    }

    /// A card's page preview as an image (doc 08 6.4), drawn for the size it is shown at (`size`, in points) and the
    /// display's `scale`, never a bitmap scaled up afterwards; cached for this palette state and mode.
    ///
    /// As the card draws it: the page at screen 18's scale covers the card at full height (cropped about its
    /// centre) and is shown whole, centred, when the card is shorter.
    func roleThumbnail(_ map: RoleMap, size: CGSize? = nil, scale: CGFloat = 2) -> NSImage? {
        typealias M = KMetrics.Apply
        let drawn = CGSize(width: M.referenceWidth * M.thumbnailScale, height: M.thumbnailHeight)
        let size = size ?? drawn
        guard let doc = document, size.width >= 1, size.height >= 1, scale > 0 else { return nil }
        let state = RoleThumbnailState(palette: doc.palette, tokens: doc.tokens, dark: applyDark)
        if roleThumbnailCache.state != state { roleThumbnailCache = (state, [:]) }
        let key = RoleThumbnailKey(map: map, width: Int(size.width.rounded()), height: Int(size.height.rounded()),
                                   scale: scale)
        if let image = roleThumbnailCache.images[key] { return image }
        guard let colours = ApplyColours.resolve(roles: map, palette: doc.palette, tokens: doc.tokens, dark: applyDark)
        else { return nil }
        let cover = size.height >= M.thumbnailHeight
        let fit = cover ? max(size.width / drawn.width, size.height / drawn.height)
                        : min(size.width / drawn.width, size.height / drawn.height)
        let k = fit * M.thumbnailScale
        let view = PagePreview(colours: colours)
            .environment(\.previewScale, k)
            .frame(width: M.referenceWidth * k, height: M.thumbnailReferenceHeight * k)
            .frame(width: size.width, height: size.height)
            .clipped()
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        // A bitmap of exactly size x scale pixels, shown at `size` points: one pixel per screen pixel.
        guard let cgImage = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = size
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        roleThumbnailRenders += 1
        // A window being resized asks for many sizes: keep the latest few.
        if roleThumbnailCache.images.count >= Self.roleThumbnailCacheLimit { roleThumbnailCache.images = [:] }
        roleThumbnailCache.images[key] = image
        return image
    }

    static let roleThumbnailCacheLimit = 32
}

/// A role thumbnail's cache key: the mapping and the size and scale it is drawn for.
struct RoleThumbnailKey: Hashable {
    let map: RoleMap
    let width: Int
    let height: Int
    let scale: CGFloat
}

/// What a role thumbnail depends on besides its mapping.
struct RoleThumbnailState: Hashable {
    let palette: Palette
    let tokens: TokenSystem
    let dark: Bool
}

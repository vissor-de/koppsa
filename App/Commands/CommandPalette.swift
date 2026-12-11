import AppKit
import KoppsaColor
import KoppsaLibrary
import KoppsaWallpaper
import SwiftUI

/// What a command palette row does.
enum CommandPaletteAction: Hashable, Sendable {
    case command(CommandID)
    case useAsSeed(OKLCH)
    case findInLibrary(String)
    case addAsTone(OKLCH)
    /// A palette: a UUID string for Your library, a library id otherwise.
    case openPalette(String)
    case openCollection(String)
    case searchTopic(String)
    /// K5a: "Open <name>": a saved wallpaper; "Switch to <form>" in the open wallpaper.
    case openWallpaper(UUID)
    case switchForm(WallpaperForm)
}

/// Everything the command palette searches, gathered when it opens.
struct CommandPaletteSources: Sendable {
    struct Action: Hashable, Sendable {
        let command: CommandID
        var detail: String? = nil
    }

    struct Palette: Hashable, Sendable {
        let id: String
        let title: String
        let detail: String
        let hex: [String]
    }

    struct Collection: Hashable, Sendable {
        let id: String
        let title: String
        let detail: String
    }

    /// K5a: a saved wallpaper, offered as "Open <name>".
    struct Wallpaper: Hashable, Sendable {
        let id: UUID
        let name: String
        /// "Mesh wallpaper".
        let detail: String
    }

    /// The menu actions that can run now, in menu order.
    var actions: [Action] = []
    var yourPalettes: [Palette] = []
    var libraryPalettes: [Palette] = []
    var collections: [Collection] = []
    /// A palette is open (Add as tone needs one).
    var hasPalette = false
    /// K5a: every saved wallpaper, newest first; the forms to switch to while a wallpaper is open (none otherwise)
    /// and its current one.
    var wallpapers: [Wallpaper] = []
    var forms: [WallpaperForm] = []
    var currentForm: WallpaperForm?
}

extension CommandPaletteSources {
    /// The window's own part: whether a palette is open and the menu actions that can run now. With no palette
    /// open the palette's commands are left out (CommandState.paletteCommands).
    @MainActor init(session: PaletteSession) {
        hasPalette = session.document != nil
        let state = CommandState(session: session, ignoresModal: true)
        let unlocked = (session.palette?.tones ?? []).filter { !$0.locked }.count
        actions = CommandPaletteModel.actionOrder.filter(state.isEnabled).map { id in
            .init(command: id, detail: id == .shuffleUnlocked ? "\(unlocked) unlocked" : nil)
        }
        if let editor = session.wallpaperEditor, editor.formPalette != nil {
            forms = WallpaperForm.allCases
            currentForm = editor.recipe.form
        }
    }
}

/// The command palette (screen 24; doc 07 8.1): a field, then the matches in groups, the selected one filled.
@Observable @MainActor final class CommandPaletteModel {
    enum Group: Int, CaseIterable, Hashable, Sendable {
        case actions, palettes, collections, topic

        var title: String { CommandPaletteModel.groupTitles[rawValue] }
    }

    struct Item: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let group: Group
        var detail: String?
        var keys: KeyCombo?
        /// The matched letters, as character offsets into the title, drawn at 600.
        var highlight: Range<Int>?
        let action: CommandPaletteAction
        var icon: TablerIcon?
        /// A palette's tones, for its strip.
        var hex: [String] = []
    }

    nonisolated static let groupTitles = ["Actions", "Palettes", "Collections", "Topic"]
    static let placeholder = "Search or run a command"

    let sources: CommandPaletteSources
    var query = "" {
        didSet {
            guard query != oldValue else { return }
            items = Self.items(for: query, sources: sources)
            selection = 0
        }
    }
    private(set) var items: [Item]
    private(set) var selection = 0
    var isOpen = false
    /// Runs a row's action (the window sets it).
    @ObservationIgnored var perform: (CommandPaletteAction) -> Void = { _ in }

    init(sources: CommandPaletteSources) {
        self.sources = sources
        items = Self.items(for: "", sources: sources)
    }

    /// "7 results".
    var resultLine: String { items.count == 1 ? "1 result" : "\(items.count) results" }

    var selectedItem: Item? { items.indices.contains(selection) ? items[selection] : nil }

    /// ↑ and ↓: within the list, no wrap.
    func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        let before = selection
        selection = min(max(selection + delta, 0), items.count - 1)
        // Audit 4, A21: the field keeps focus, so the row Return will run is spoken.
        if selection != before, let item = selectedItem { KAnnounce.post(Self.spoken(item)) }
    }

    /// "Export, ⌘E" as VoiceOver hears the row: its title and its detail.
    nonisolated static func spoken(_ item: Item) -> String { ([item.title] + [item.detail].compactMap { $0 }).joined(separator: ", ") }

    func select(_ index: Int) {
        guard items.indices.contains(index) else { return }
        selection = index
    }

    /// Audit 2, I39: where the pointer was last seen over the rows, in the window.
    @ObservationIgnored private(set) var lastPointer: CGPoint?

    /// A hover over row `index` at `point` (window coordinates) selects it only when the pointer really moved: a
    /// row scrolled (by the arrow keys) under a still pointer, or the palette opening under it, never takes the
    /// selection.
    func hover(_ index: Int, at point: CGPoint) {
        let moved = Self.moved(from: lastPointer, to: point)
        lastPointer = point
        if moved { select(index) }
    }

    nonisolated static func moved(from last: CGPoint?, to point: CGPoint) -> Bool {
        guard let last else { return false }
        return abs(point.x - last.x) > 0.5 || abs(point.y - last.y) > 0.5
    }

    /// ↵ runs the selected row and closes; ⌘↵ runs it and keeps the palette open.
    func run(keepOpen: Bool = false) {
        guard let item = selectedItem else { return }
        if !keepOpen { close() }
        perform(item.action)
    }

    /// esc: closed, the field cleared.
    func close() {
        isOpen = false
        query = ""
    }

    // MARK: Matching

    /// Case- and accent-insensitive form.
    nonisolated static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
    }

    /// Where the query matches the title: 0 at the start, 1 at the start of a word, 2 anywhere, nil not at all.
    nonisolated static func rank(_ title: String, _ query: String) -> Int? {
        match(title, query)?.rank
    }

    nonisolated static func match(_ title: String, _ query: String) -> (rank: Int, range: Range<Int>)? {
        let t = Array(fold(title)), q = Array(fold(query.trimmingCharacters(in: .whitespaces)))
        guard !q.isEmpty, q.count <= t.count else { return nil }
        var contains: Int?
        var word: Int?
        for i in 0...(t.count - q.count) where Array(t[i..<(i + q.count)]) == q {
            if i == 0 { return (0, 0..<q.count) }
            let startsWord = !(t[i - 1].isLetter || t[i - 1].isNumber)
            if startsWord, word == nil { word = i }
            if contains == nil { contains = i }
        }
        if let w = word { return (1, w..<(w + q.count)) }
        if let c = contains { return (2, c..<(c + q.count)) }
        return nil
    }

    /// The rows for a query. A colour offers its three actions; other text the matching actions, palettes and
    /// collections, best first (start, then word, then anywhere; ties keep their order), then Search topic.
    static func items(for query: String, sources: CommandPaletteSources) -> [Item] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return sources.actions.map { actionItem($0, range: nil) }
        }
        if case .colour(let colour) = LibraryCatalog.detect(text) {
            var rows = [
                Item(id: "seed", title: "Use as seed", group: .actions, action: .useAsSeed(colour), icon: .droplet),
                Item(id: "find", title: "Find in library", group: .actions, action: .findInLibrary(text), icon: .books),
            ]
            if sources.hasPalette {
                rows.append(Item(id: "add", title: "Add as tone", group: .actions, action: .addAsTone(colour), icon: .plus))
            }
            return rows
        }
        func ranked<T>(_ list: [T], _ title: (T) -> String) -> [(T, Range<Int>)] {
            var hits: [(order: Int, rank: Int, item: T, range: Range<Int>)] = []
            for (n, x) in list.enumerated() {
                if let m = match(title(x), text) { hits.append((n, m.rank, x, m.range)) }
            }
            hits.sort { a, b in a.rank != b.rank ? a.rank < b.rank : a.order < b.order }
            return hits.map { ($0.item, $0.range) }
        }
        var rows = ranked(sources.actions) { title(of: $0.command) }.map { actionItem($0.0, range: $0.1) }
        // K5a: the open wallpaper's forms, then every saved wallpaper, with the actions (typed, not listed empty).
        rows += ranked(sources.forms) { switchTitle($0) }.map { f, r in
            Item(id: "form:\(f.rawValue)", title: switchTitle(f), group: .actions,
                 detail: f == sources.currentForm ? "current" : nil, highlight: r, action: .switchForm(f),
                 icon: .layoutDashboard)
        }
        rows += ranked(sources.wallpapers) { openTitle($0) }.map { w, r in
            Item(id: "wallpaper:\(w.id.uuidString)", title: openTitle(w), group: .actions, detail: w.detail,
                 highlight: r, action: .openWallpaper(w.id), icon: .wallpaper)
        }
        rows += ranked(sources.yourPalettes + sources.libraryPalettes, \.title).map { p, r in
            Item(id: "palette:\(p.id)", title: p.title, group: .palettes, detail: p.detail, highlight: r,
                 action: .openPalette(p.id), hex: p.hex)
        }
        rows += ranked(sources.collections, \.title).map { c, r in
            Item(id: "collection:\(c.id)", title: c.title, group: .collections, detail: c.detail, highlight: r,
                 action: .openCollection(c.id), icon: .books)
        }
        rows.append(Item(id: "topic", title: "Search topic “\(text)”", group: .topic, action: .searchTopic(text),
                         icon: .message))
        return rows
    }

    static func switchTitle(_ f: WallpaperForm) -> String { "Switch to \(f.title)" }
    static func openTitle(_ w: CommandPaletteSources.Wallpaper) -> String { "Open \(w.name)" }

    private static func actionItem(_ a: CommandPaletteSources.Action, range: Range<Int>?) -> Item {
        Item(id: "action:\(a.command.rawValue)", title: title(of: a.command), group: .actions, detail: a.detail,
             keys: Shortcuts.keys(a.command), highlight: range, action: .command(a.command), icon: icon(of: a.command))
    }

    /// An action's title: as screen 24 writes it, else its menu item's.
    static func title(of id: CommandID) -> String {
        switch id {
        case .shuffleWithinMood: "Shuffle within this mood"
        case .roleShuffle: "Shuffle roles in Apply"
        case .toneByTone: "Open tone by tone"
        // A51: the screens' actions, as the keyboard sheet names them.
        case .newSet: "New set"
        case .moreLike: "More like the selected"
        case .explain: "Explain"
        case .copyHex: "Copy hex"
        case .copyLCH: "Copy as LCH"
        case .pin: "Pin token to its step"
        case .nextFailure: "Next failing token"
        case .downloadUpdate: "Download update"
        case .wallpapers: "Open Wallpapers"
        // K5a: the wallpaper rows (doc 10 2).
        case .shuffleWallpaper: "Shuffle"
        case .shuffleWallpaperTones: "Shuffle tones"
        case .freezeColours: "Freeze colours"
        case .followPalette: "Follow palette"
        case .changePalette: "Change palette…"
        case .setAsDesktop: "Set as desktop"
        case .nextForm: "Next form"
        case .previousForm: "Previous form"
        case .exportWallpaper: "Export wallpaper"
        case .toggleHandles: "Show or hide handles"
        case .assignTone: "Assign tone"
        case .openTonePicker: "Change tone"
        default: KoppsaMenus.title(of: id) ?? id.rawValue
        }
    }

    /// The menu actions the palette offers, in menu order, with Role shuffle after Shuffle one tone (as drawn).
    static let actionOrder: [CommandID] = {
        // Palette > Make a wallpaper is File's "New wallpaper from this palette" row here, not a second row.
        var ids = KoppsaMenus.menus.flatMap(\.items).compactMap(\.command).filter { $0 != .openRecent && $0 != .makeWallpaper }
        if let i = ids.firstIndex(of: .shuffleOne) { ids.insert(.roleShuffle, at: i + 1) }
        // A51 (doc 06 4.13, every action in the app): the screens' own actions after the menus', Tone by tone
        // among them now that View does not list it (A63).
        return ids + screenActions
    }()

    /// A51: actions the screens run with their keys, not on the menu bar; the command palette offers them when
    /// they can run.
    static let screenActions: [CommandID] = [.toneByTone, .copyHex, .copyLCH, .newSet, .moreLike, .explain, .pin,
                                             .nextFailure, .downloadUpdate,
                                             // K5a: the wallpaper editor's own (doc 10 2).
                                             .shuffleWallpaper, .shuffleWallpaperTones, .freezeColours, .followPalette,
                                             .changePalette]

    /// The icons: screen 24 draws the shuffles; the others are the icons the app already shows for the same thing.
    static func icon(of id: CommandID) -> TablerIcon? {
        switch id {
        case .shuffleUnlocked, .shuffleOne, .shuffleWithinMood, .roleShuffle: .arrowsShuffle
        case .about, .koppsaGuide: .smartHome
        case .checkForUpdates: .refresh
        case .downloadUpdate: .download
        case .newToken: .plus
        case .settings: .settings
        case .topic, .explain: .message
        case .newSet: .refresh
        case .moreLike: .sparkles
        case .image: .photo
        case .seed: .droplet
        case .harmony: .circles
        case .library, .findSimilar: .books
        case .wallpapers, .newWallpaperFromPalette, .newWallpaper: .wallpaper
        case .shuffleWallpaper: .arrowsShuffle
        case .shuffleWallpaperTones: .arrowsSort
        case .freezeColours: .lock
        case .followPalette, .changePalette: .palette
        case .renameWallpaper: .pencil
        case .duplicateWallpaper: .copy
        case .deleteWallpaper: .trash
        case .setAsDesktop: .deviceDesktop
        case .toggleHandles: .handStop
        case .describeWallpaper: .sparkles
        case .nextForm, .previousForm: .layoutDashboard
        case .duplicate, .copyHex, .copyLCH: .copy
        case .exportAgain, .export, .exportStage, .exportWallpaper, .exportWallpaperAgain: .download
        case .lockTone: .lock
        case .splitTone: .arrowsSplit2
        case .addTone: .plus
        case .removeTone: .trash
        case .whatsMissing: .sparkles
        case .toneByTone: .layoutDashboard
        case .newBranch: .gitBranch
        case .compareBranches: .arrowsSplit2
        case .pickFromScreen: .colorPicker
        case .lightPreview: .contrast
        case .showSidebar: .layoutSidebar
        case .showInspector: .layoutSidebarRight
        case .showHistory: .history
        case .shortcuts: .command
        case .sendFeedback: .message
        case .search: .search
        default: nil
        }
    }
}

/// The command palette over the window (screen 24): the dialog scrim, the panel 120 from the top.
struct CommandPaletteView: View {
    typealias M = KMetrics.CommandPalette
    @Bindable var model: CommandPaletteModel
    @FocusState private var fieldFocused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                KColor.dialogScrim
                    .contentShape(Rectangle())
                    .onTapGesture { model.close() }
                    .accessibilityHidden(true)
                panel(maxList: Self.maxList(windowHeight: geo.size.height))
                    .padding(.top, M.top)
            }
        }
        .ignoresSafeArea()
        .onAppear { fieldFocused = true }
    }

    /// A53: the list's height: what the window leaves under the field, less room for the footer, so the panel
    /// never runs past the window (at 760 high too); at least one row.
    static func maxList(windowHeight: CGFloat) -> CGFloat {
        max(windowHeight - M.top - KMetrics.Shell.gap - 2 * M.padding - M.fieldHeight - M.fieldBottom - 2 * M.rowHeight,
            M.rowHeight)
    }

    private func panel(maxList: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: M.gap) {
            field
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: M.gap) { list }
                }
                .scrollIndicators(.never)
                .frame(maxHeight: maxList)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: model.selection) { _, s in
                    if let id = model.items[safe: s]?.id { proxy.scrollTo(id) }
                }
            }
            footer
        }
        .padding(M.padding)
        .frame(width: M.width)
        .kPanel(radius: M.radius, wash: .none)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Command palette")
        .accessibilityAddTraits(.isModal)
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: M.fieldRadius, style: .continuous)
        return HStack(spacing: M.fieldGap) {
            Icon(.search, size: M.icon).foregroundStyle(KColor.textSecondary)
            TextField("", text: $model.query, prompt: Text(CommandPaletteModel.placeholder).foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.paletteInput)
                .foregroundStyle(KColor.textPrimary)
                .focused($fieldFocused)
                .onKeyPress(phases: [.down, .repeat]) { key($0) }
                .accessibilityLabel(CommandPaletteModel.placeholder)
            Keycap(modifiers: [], key: Shortcuts.keys(.closeSheet)?.keyText ?? "esc")
        }
        .padding(.horizontal, M.fieldPaddingX)
        .frame(height: M.fieldHeight)
        .background(KColor.well, in: shape)
        .overlay(shape.strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline))
        .padding(.bottom, M.fieldBottom)
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .upArrow: model.move(-1)
        case .downArrow: model.move(1)
        case .return:
            guard press.phase == .down else { return .ignored }
            model.run(keepOpen: press.modifiers.contains(.command))
        case .escape:
            guard press.phase == .down else { return .ignored }
            model.close()
        default: return .ignored
        }
        return .handled
    }

    @ViewBuilder private var list: some View {
        let items = model.items
        ForEach(Array(items.enumerated()), id: \.element.id) { n, item in
            // The topic row is a group of its own; the design draws no heading for it.
            if item.group != .topic, n == 0 || items[n - 1].group != item.group {
                Text(item.group.title).textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    .padding(EdgeInsets(top: M.headingTop, leading: M.headingX, bottom: M.headingBottom,
                                        trailing: M.headingX))
                    .accessibilityAddTraits(.isHeader)
            }
            row(item, selected: n == model.selection)
                .id(item.id)
                .onTapGesture { model.select(n); model.run() }
                .onContinuousHover(coordinateSpace: .global) { phase in
                    if case .active(let point) = phase { model.hover(n, at: point) }
                }
        }
    }

    private func row(_ item: CommandPaletteModel.Item, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous)
        return HStack(spacing: M.rowGap) {
            if !item.hex.isEmpty {
                KSwatchStrip(colours: item.hex.map { OKLCH(hex: $0).map(KTrackGradient.colour) ?? .clear },
                             radius: M.stripRadius)
                .frame(width: M.stripWidth, height: M.stripHeight)
                .accessibilityHidden(true)
            } else if let icon = item.icon {
                Icon(icon, size: M.icon).foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: M.detailGap) {
                title(item)
                if let detail = item.detail {
                    Text(detail).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let keys = item.keys {
                Keycap(modifiers: keys.icons, key: keys.keyText, prefix: keys.glyphs.joined())
            }
        }
        .padding(.horizontal, M.rowPaddingX)
        .frame(height: M.rowHeight)
        .background { if selected { shape.fill(KColor.settingsTabFill) } }
        .overlay { if selected { shape.strokeBorder(KColor.settingsTabRing, lineWidth: KMetrics.Stroke.hairline) } }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    /// The title with the matched letters at 600.
    private func title(_ item: CommandPaletteModel.Item) -> Text {
        let chars = Array(item.title)
        guard let r = item.highlight, r.upperBound <= chars.count else {
            return Text(item.title).font(KType.body.font).foregroundColor(KColor.textPrimary)
        }
        let before = String(chars[..<r.lowerBound]), match = String(chars[r]), after = String(chars[r.upperBound...])
        return Text(before).font(KType.body.font).foregroundColor(KColor.textPrimary)
            + Text(match).font(KType.bodyStrong.font).foregroundColor(KColor.textPrimary)
            + Text(after).font(KType.body.font).foregroundColor(KColor.textPrimary)
    }

    private var footer: some View {
        HStack(spacing: M.footerGap) {
            Text("↑↓ move")
            Text("↵ run")
            HStack(spacing: 0) {
                ShortcutGlyphs(modifiers: [.command], key: "↵", style: KType.caption)
                Text(" run and keep open")
            }
            Spacer(minLength: 0)
            Text(model.resultLine)
        }
        .textStyle(KType.caption)
        .foregroundStyle(KColor.textSecondary)
        .padding(EdgeInsets(top: M.headingTop, leading: M.headingX, bottom: M.headingBottom, trailing: M.headingX))
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension CommandPaletteSources {
    /// A collection's id in the palette: "editorial:<id>" or "facet:<facet>:<id>".
    static func collectionID(_ ref: CollectionRef) -> String {
        switch ref {
        case .all: "all"
        case .editorial(let id): "editorial:\(id)"
        case let .facet(facet, id): "facet:\(facet.rawValue):\(id)"
        }
    }

    static func collectionRef(_ id: String) -> CollectionRef? {
        let parts = id.split(separator: ":", maxSplits: 2).map(String.init)
        switch parts.first {
        case "all": return .all
        case "editorial" where parts.count == 2: return .editorial(id: parts[1])
        case "facet" where parts.count == 3: return Facet(rawValue: parts[1]).map { .facet($0, id: parts[2]) }
        default: return nil
        }
    }

    /// The collection each library palette is shown under: its first editorial collection, else its first facet
    /// collection.
    @MainActor static func libraryCollections(_ library: LibraryModel) -> [String: String] {
        var names = [String: String]()
        for c in library.catalog.editorialCollections() {
            for id in c.palettes where names[id] == nil { names[id] = c.title }
        }
        for f in library.catalog.facetCollections() {
            for c in f.collections {
                for id in library.catalog.ids(in: c.ref) where names[id] == nil { names[id] = LibraryModel.display(c.title) }
            }
        }
        return names
    }
}

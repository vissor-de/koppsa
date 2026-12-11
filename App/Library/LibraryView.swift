import AppKit
import KoppsaLibrary
import KoppsaTokens
import SwiftUI

/// Where each filter button sits, for its menu.
private struct FilterAnchorKey: PreferenceKey {
    static let defaultValue: [LibraryFilter: Anchor<CGRect>] = [:]
    static func reduce(value: inout [LibraryFilter: Anchor<CGRect>], nextValue: () -> [LibraryFilter: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The Library door (screens 07, 08, 68, 69): header with the collection, count and search field; the filter bar
/// with its menus; the grid, the no-results state, or the similar results. Single keys work when the search field
/// has no focus: arrows move, Return opens, Space shuffles (doc 06 6.4), esc closes a menu or the similar results.
struct LibraryView: View {
    typealias L = KMetrics.Library
    @Bindable var session: PaletteSession
    let model: LibraryModel
    /// Below 1320 wide: the rail has no collections, so the page shows them as chips (Group 7A).
    var showsCollectionChips = false

    @Environment(AppServices.self) private var services
    /// B68, B69: the page's scroll view, so the selected card is brought into view.
    @State private var draft = ""
    @State private var openFilter: LibraryFilter?
    /// Audit 2, I7: the filter menu's row the arrows are on (the chosen one when it opens).
    @State private var menuRow: Int?
    @State private var opening = false
    @FocusState private var searchFocused: Bool
    @FocusState private var gridFocused: Bool

    var body: some View {
        Group {
            if let similar = model.similar {
                similarView(similar)
            } else {
                browse
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($gridFocused)
        .onKeyPress(phases: .down) { key($0) }
        .overlayPreferenceValue(FilterAnchorKey.self) { anchors in filterMenu(anchors) }
        .background {
            Button("Search the library") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        }
        .onAppear {
            draft = model.query; gridFocused = true; takePendingQuery(); takePendingSimilar(); takePendingReveal()
        }
        .onChange(of: session.pendingLibraryQuery) { takePendingQuery() }
        .onChange(of: session.pendingLibraryReveal) { takePendingReveal() }
        // B68, B69: arrows, Space and a reveal bring the selected card into view (the least scroll that shows it).
        // Its own view reads the selection, so a click does not update the whole page.
        // B68, B69: the selected card is brought into view as the selection moves.
        .followsSelection({ model.selectedID }, scrollID: { Self.scrollID($0) })
        .onChange(of: openFilter) { _, open in
            menuRow = open.flatMap { f in model.options(for: f).firstIndex(where: \.selected) }
            if open == nil { gridFocused = true }
        }
        .onChange(of: session.pendingSimilar) { takePendingSimilar() }
        .onChange(of: draft) { _, text in
            guard text != model.query else { return }
            Task { await model.setQuery(text) }
        }
        .onChange(of: model.query) { _, q in if q != draft { draft = q } }
        // Esc closes an open filter popover first, then leaves the search field for the grid.
        .escapeLayer(.popover, active: openFilter != nil) { openFilter = nil; return true }
        .escapeLayer(.field, active: searchFocused) { searchFocused = false; gridFocused = true; return true }
    }

    /// The command palette's Find in library: the text becomes the search.
    /// Find similar in library from the Palette menu or the command palette (H16): the open palette's similar view.
    private func takePendingSimilar() {
        guard let request = session.pendingSimilar else { return }
        session.pendingSimilar = nil
        Task { await model.findSimilar(to: request) }
    }

    /// B103: the Curator's Open: that library palette, selected and shown.
    private func takePendingReveal() {
        guard let id = session.pendingLibraryReveal else { return }
        session.pendingLibraryReveal = nil
        Task {
            await model.reveal(id)
            draft = model.query
            gridFocused = true
        }
    }

    /// B68: the id a card answers scrollTo with.
    nonisolated static func scrollID(_ id: String) -> String { "library-card-" + id }

    private func takePendingQuery() {
        guard let text = session.pendingLibraryQuery else { return }
        session.pendingLibraryQuery = nil
        draft = text
        Task { await model.setQuery(text) }
    }

    // MARK: Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        // Esc is the window's (EscapeRouter): the filter popover and the search field register their layers.
        guard !searchFocused, press.modifiers.isEmpty else { return .ignored }
        // Audit 2, I7: while a filter's menu is open the keys are the menu's, never the grid's behind it.
        if let filter = openFilter {
            let options = model.options(for: filter)
            switch LibraryMenuKeys.route(press.key, row: menuRow, count: options.count) {
            case .highlight(let row):
                menuRow = row
                KAnnounce.post(LibraryMenuKeys.spoken(options[row]))
            case .pick(let row):
                Task { await model.setFilters(options[row].filters) }
                openFilter = nil
            case .swallow: break
            case .ignore: return .ignored
            }
            return .handled
        }
        switch press.key {
        case .leftArrow: model.move(by: -1)
        case .rightArrow: model.move(by: 1)
        case .upArrow: model.move(by: -model.gridColumns)
        case .downArrow: model.move(by: model.gridColumns)
        case .return: openSelected()
        case .space: Task { await model.shuffle(in: session) }
        default: return .ignored
        }
        return .handled
    }

    // MARK: Browse (07, 08, 69)

    private var browse: some View {
        VStack(alignment: .leading, spacing: L.gap) {
            header
            if showsCollectionChips { LibraryCollectionChips(model: model) }
            filterBar
            if model.showsNoResults {
                noResults
            } else {
                grid(model.items, detail: { "\($0.toneCount) tones" })
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(alignment: .firstTextBaseline, spacing: L.headerGap) {
                if let prefix = model.prefix(of: model.collection) {
                    Text(prefix).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                }
                Text(model.title(of: model.collection)).textStyle(KType.title2).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(Self.count(model.items.count)).textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            .lineLimit(1)
            Spacer(minLength: L.headerGap)
            searchField
        }
    }

    static func count(_ n: Int) -> String { n == 1 ? "1 palette" : "\(n) palettes" }

    private var searchField: some View {
        let shape = Capsule(style: .continuous)
        return HStack(spacing: L.searchGap) {
            Icon(.search, size: L.searchIcon).foregroundStyle(KColor.textSecondary)
            HStack(spacing: L.searchInnerGap) {
                if let c = model.queryColour {
                    RoundedRectangle(cornerRadius: L.searchSwatchRadius, style: .continuous)
                        .fill(PaletteStrip.colour(c.hex))
                        .frame(width: L.searchSwatch, height: L.searchSwatch)
                        .accessibilityHidden(true)
                }
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .textStyle(KType.body)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($searchFocused)
                    .onSubmit { searchFocused = false; gridFocused = true }
                    .accessibilityLabel("Search the library: words or a colour")
                    .background(alignment: .leading) {
                        if draft.isEmpty {
                            HStack(spacing: L.searchInnerGap) {
                                Text("Words, a colour, or")
                                ShortcutGlyphs(modifiers: [.command], key: "F", style: KType.body)
                            }
                            .textStyle(KType.body)
                            .foregroundStyle(KColor.textSecondary)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
            }
        }
        .padding(.horizontal, L.searchPaddingX)
        .frame(width: L.searchWidth, height: L.searchHeight)
        .background(KColor.well, in: shape)
        // No system focus ring, keyboard-only outline: a text field wears none, its caret says it has the keys.
        .overlay { shape.strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline) }
        .contentShape(shape)
        .onTapGesture { searchFocused = true }
    }

    /// One row as drawn (screen 07); where the column is too narrow (1200 to about 1420 wide with the inspector)
    /// the buttons wrap onto a second row instead of being squeezed or truncated.
    private var filterBar: some View {
        ViewThatFits(in: .horizontal) {
            LibraryFilterBar(model: model, openFilter: $openFilter, wrapped: false) { gridFocused = true }
            LibraryFilterBar(model: model, openFilter: $openFilter, wrapped: true) { gridFocused = true }
        }
    }

    // MARK: Grid

    private func grid(_ items: [LibraryItem], detail: @escaping (LibraryItem) -> String) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: L.gridGap), count: model.gridColumns),
                  spacing: L.gridGap) {
            ForEach(items) { item in
                KSelected(is: { model.selected.isSelected(item.id) }) { selected in
                    LibraryCard(item: item, detail: detail(item), selected: selected)
                }
                .id(Self.scrollID(item.id))
                .kCardHover()
                // One click selects at once; the second click of a double-click opens.
                .onClick { n in
                    model.selectedID = item.id
                    gridFocused = true
                    if KClick.isDouble(n) { openSelected() }
                }
                // K5a (doc 10 2): the palette's menu.
                .contextMenu {
                    Button { session.makeWallpaper(from: .library(item.id)) } label: {
                        Label { Text("Make a wallpaper") } icon: { Icon(.wallpaper, size: KMetrics.Iterate.menuIcon) }
                    }
                    .disabled(session.wallpapersModel == nil)
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { model.selectedID = item.id; openSelected() }
                .accessibilityAction(named: "Make a wallpaper") { session.makeWallpaper(from: .library(item.id)) }
            }
        }
        // Audit 4, A17: more columns at the drawn card width on a large display.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            let c = ShellLayout.gridColumns(width: width, drawn: L.columns, gap: L.gridGap, inspector: model.similar == nil)
            if c != model.gridColumns { model.gridColumns = c }
        }
    }

    private func openSelected() {
        guard !opening, let id = model.selectedID else { return }
        opening = true
        Task {
            defer { opening = false }
            if await model.openOrReport(id, factory: services.factory, session: session) { services.storeChanged() }
        }
    }

    // MARK: No results (08)

    private var noResults: some View {
        VStack(spacing: L.emptyGap) {
            Icon(.search, size: L.emptyIcon)
                .foregroundStyle(KColor.textSecondary)
                .frame(width: L.emptyRing, height: L.emptyRing)
                .background(KColor.panelTop, in: Circle())
                .overlay(KGlowBorder(shape: Circle()))
                .accessibilityHidden(true)
            Text("No palettes match").textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
            Text(model.emptyExplanation).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                .frame(maxWidth: L.emptyTextWidth)
            HStack(spacing: L.actionsGap) {
                Button("Clear filters") { Task { await model.resetFilters() } }
                    .buttonStyle(KButtonStyle(kind: .primary))
                    .disabled(model.activeFilterCount == 0)
                Button("Search all collections") { Task { await model.searchAllCollections() } }
                    .buttonStyle(KButtonStyle(kind: .ghost))
                    .disabled(model.collection == .all)
            }
            .focusEffectDisabled()
            HStack(alignment: .top, spacing: L.nearGap) {
                ForEach(model.nearest) { item in
                    // Audit 3, D18 (screen 08): the name centred under its strip.
                    VStack(alignment: .center, spacing: L.nearNameGap) {
                        PaletteStrip(hex: item.hex, radius: L.nearStripRadius).frame(height: L.nearStrip)
                        Text(item.name).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary).lineLimit(1)
                    }
                    .frame(width: L.nearWidth)
                    .help(item.name)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, L.nearTop)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Similar (68)

    private func similarView(_ similar: SimilarState) -> some View {
        VStack(alignment: .leading, spacing: L.gap) {
            HStack(alignment: .firstTextBaseline, spacing: L.headerGap) {
                Text("Similar palettes").textStyle(KType.title2).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("from all \(model.catalog.bundle.entries.count), closest first")
                    .textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            if let source = model.similarReference {
                HStack(spacing: L.referenceGap) {
                    PaletteStrip(hex: source.hex, radius: L.referenceStripRadius)
                        .frame(width: L.referenceStripWidth, height: L.referenceStripHeight)
                    VStack(alignment: .leading, spacing: L.referenceTitleGap) {
                        Text("Similar to").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                        Text(source.name).textStyle(KType.sectionTitle).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    KSegmented("Similar by", selection: Binding(get: { similar.mode }, set: { (mode: SimilarMode) in
                        Task { @MainActor in await model.setSimilarMode(mode) }
                    }), options: SimilarMode.allCases.map { ($0, $0.title) }, size: .compact)
                    KIconButton(icon: .x, label: "Clear", kind: .ghost) { model.clearSimilar() }
                }
                .padding(.vertical, L.referencePadding)
                .padding(.trailing, L.referencePadding)
                .padding(.leading, L.referenceLeading)
                .kCard(radius: L.cardRadius)
            }
            grid(model.similarItems, detail: { item in
                item.distance.map { Self.distanceText($0, mode: similar.mode) } ?? ""
            })
        }
    }

    /// The card's distance: ΔE for the whole palette, a plain number for mood and hues.
    static func distanceText(_ d: Double, mode: SimilarMode) -> String {
        mode == .wholePalette ? "ΔE \(String(format: "%.3f", d))" : String(format: "%.3f", d)
    }

    // MARK: Filter menu (69)

    /// Audit 2, I37: the menu opens in the panel host, as the wallpaper popovers do: one at a time, placed once
    /// under its button and always fully on the screen, never moved by the page's scroll; a click outside or Esc
    /// closes it, and its keys are its own (the panel is key). One anchor, at the open button's frame.
    @ViewBuilder private func filterMenu(_ anchors: [LibraryFilter: Anchor<CGRect>]) -> some View {
        GeometryReader { geo in
            let filter = openFilter
            let rect = filter.flatMap { anchors[$0] }.map { geo[$0] } ?? .zero
            Color.clear
                .frame(width: rect.width, height: rect.height)
                .wallpaperPanel(isPresented: filter != nil && rect != .zero, spec: Self.filterMenuSpec,
                                design: .libraryFilter, onClose: { openFilter = nil }) {
                    if let filter {
                        LibraryFilterMenu(filter: filter, model: model, highlighted: $menuRow) { openFilter = nil }
                    }
                }
                .padding(.leading, rect.minX)
                .padding(.top, rect.minY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .allowsHitTesting(false)
        }
    }

    /// A6: as every menu, under its button, 6 below, right edges aligned.
    static let filterMenuSpec = WallpaperPopoverPlacement.menu
}

/// A palette card (screens 07, 68): the strip, the name and the detail; the selected one has a 2 px outline.
struct LibraryCard: View {
    typealias L = KMetrics.Library
    let item: LibraryItem
    let detail: String
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: L.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: L.cardGap) {
            PaletteStrip(hex: item.hex, radius: KMetrics.innerRadius(outer: L.cardRadius, inset: L.cardPadding))
                .frame(height: L.stripHeight)
            HStack(alignment: .firstTextBaseline, spacing: L.labelGap) {
                Text(item.name).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                    .lineLimit(1).truncationMode(.tail)
                    .help(item.name)
                Spacer(minLength: 0)
                Text(detail).textStyle(item.distance == nil ? KType.caption : KType.monoKey)
                    .foregroundStyle(KColor.textSecondary).lineLimit(1)
            }
            .padding(.horizontal, L.labelPaddingX)
            .padding(.bottom, L.labelPaddingBottom)
        }
        .padding(L.cardPadding)
        .kCard(radius: L.cardRadius)
        .overlay { if selected { shape.strokeBorder(KColor.proposalSelected, lineWidth: L.selectedOutline) } }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A filter's menu (screen 69): Any and each option with its count, the chosen one checked; temperature adds its
/// range on the cool-to-warm track, where a click picks the band under it.
private struct LibraryFilterMenu: View {
    typealias L = KMetrics.Library
    let filter: LibraryFilter
    let model: LibraryModel
    /// The row the arrow keys are on, ringed.
    @Binding var highlighted: Int?
    let close: () -> Void
    /// B63: the range being dragged, shown before it is set.
    @State private var dragRange: ClosedRange<Double>?
    /// Audit 2, I37: the panel is key while the menu is open, so its keys are read here (I7's routing).
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: L.menuRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.options(for: filter).enumerated()), id: \.offset) { i, option in
                Button {
                    Task { await model.setFilters(option.filters) }
                    close()
                } label: { row(option) }
                .buttonStyle(KMenuRowStyle(selected: option.selected, radius: L.menuRowRadius))
                .overlay {
                    if i == highlighted {
                        // Audit 2, I68: 1 in from the top and bottom, as the row's fill.
                        FocusBorder(shape: RoundedRectangle(cornerRadius: L.menuRowRadius, style: .continuous))
                            .padding(.vertical, KMetrics.Shell.rowFillInsetY)
                    }
                }
                .accessibilityLabel("\(option.title), \(option.count)")
                .accessibilityAddTraits(option.selected ? .isSelected : [])
            }
            if filter == .temperature {
                Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
                    .padding(L.menuDividerInset)
                range
            }
        }
        .padding(L.menuPadding)
        .frame(width: L.menuWidth)
        .background(KColor.menuFill, in: shape)
        .overlay(shape.strokeBorder(KColor.menuStroke, lineWidth: KMetrics.Stroke.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(filter.title) filter")
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            let options = model.options(for: filter)
            switch LibraryMenuKeys.route(press.key, row: highlighted, count: options.count) {
            case .highlight(let row):
                highlighted = row
                KKeyboardNavigation.shared.began()
                KAnnounce.post(LibraryMenuKeys.spoken(options[row]))
            case .pick(let row):
                Task { await model.setFilters(options[row].filters) }
                close()
            case .swallow: break
            case .ignore: return .ignored
            }
            return .handled
        }
    }

    private func row(_ option: LibraryFilterOption) -> some View {
        HStack(spacing: L.menuRowPadding) {
            Group {
                if option.selected { Icon(.check, size: L.menuCheck) } else { Color.clear }
            }
            .frame(width: L.menuCheck, height: L.menuCheck)
            Text(option.title).textStyle(KType.callout).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(option.count)").textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
        }
        .foregroundStyle(KColor.textPrimary)
        .padding(.horizontal, L.menuRowPadding)
        .frame(height: L.menuRowHeight)
        .contentShape(Rectangle())
    }

    private var range: some View {
        let band = model.filters.temperature
        let r = dragRange ?? model.shownTemperatureRange
        let shows = dragRange != nil || band != nil || model.filters.temperatureRange != nil
        let scale = LibraryModel.temperatureScale
        let span = scale.upperBound - scale.lowerBound
        return VStack(alignment: .leading, spacing: L.rangeGap) {
            Text("Or pick a range").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [KColor.temperatureCool, KColor.temperatureNeutral,
                                                           KColor.temperatureWarm], startPoint: .leading, endPoint: .trailing))
                    if shows {
                        Capsule().strokeBorder(KColor.handleRing, lineWidth: L.rangeRing)
                            .frame(width: w * (r.upperBound - r.lowerBound) / span,
                                   height: L.rangeTrack + 2 * L.rangeOverhang)
                            .offset(x: w * (r.lowerBound - scale.lowerBound) / span)
                    }
                }
                .contentShape(Rectangle())
                // A click picks the band under it; a drag along the track picks a free range (B63).
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { g in
                        guard abs(g.translation.width) >= L.rangeDragMinimum else { return }
                        dragRange = LibraryModel.freeRange(from: LibraryModel.trackValue(g.startLocation.x, w),
                                                           to: LibraryModel.trackValue(g.location.x, w))
                    }
                    .onEnded { g in
                        dragRange = nil
                        if abs(g.translation.width) < L.rangeDragMinimum {
                            var f = model.filters
                            f.temperature = FilterFlags.temperature(LibraryModel.trackValue(g.location.x, w))
                            f.temperatureRange = nil
                            Task { await model.setFilters(f) }
                            close()
                        } else {
                            let r = LibraryModel.freeRange(from: LibraryModel.trackValue(g.startLocation.x, w),
                                                           to: LibraryModel.trackValue(g.location.x, w))
                            Task { await model.setTemperatureRange(r) }
                        }
                    })
            }
            .frame(height: L.rangeTrack)
            .accessibilityHidden(true)
            HStack {
                Text("cool")
                Spacer()
                Text(LibraryModel.rangeText(r))
                Spacer()
                Text("warm")
            }
            .textStyle(KType.monoKey)
            .foregroundStyle(KColor.textSecondary)
            // Audit 4, A30: the range without a drag: its two ends, each adjustable a step at a time.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Temperature range")
            .accessibilityValue(LibraryModel.rangeText(r))
            .accessibilityChildren {
                VStack {
                    ForEach([false, true], id: \.self) { upper in
                        Rectangle()
                            .accessibilityLabel(upper ? "Warm end" : "Cool end")
                            .accessibilityValue(NumberFormat.fixed(upper ? r.upperBound : r.lowerBound, 1))
                            .accessibilityAdjustableAction { direction in
                                let next = LibraryModel.adjustedRange(r, upperEnd: upper, up: direction == .increment)
                                Task { await model.setTemperatureRange(next) }
                            }
                    }
                }
            }
        }
        .padding(.top, L.rangeTop)
        .padding(.horizontal, L.menuRowPadding)
        .padding(.bottom, L.rangeBottom)
    }
}

/// The collections as chips over the filters when the sidebar is the rail (Group 7A): the filter chips' style, the
/// selected one as the primary button; wrapping onto more rows rather than truncating.
struct LibraryCollectionChips: View {
    typealias L = KMetrics.Library
    let model: LibraryModel

    var body: some View {
        KFlowLayout(spacing: L.filterGap, leading: true) {
            ForEach(model.collectionChips) { chip in
                Button { Task { await model.perform(chip) } } label: {
                    Text(chip.title)
                    Text("\(chip.count)").foregroundStyle(KColor.textSecondary)
                }
                .buttonStyle(KButtonStyle(kind: chip.selected ? .primary : .ghost, size: .filter))
                .fixedSize()
                .focusEffectDisabled()
                .accessibilityLabel("\(chip.title), \(chip.count)")
                .accessibilityAddTraits(chip.selected ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Collections")
    }
}

/// The Library's filter buttons and the UI ready toggle: one row, or (`wrapped`) the buttons flowing onto more rows
/// beside the toggle.
struct LibraryFilterBar: View {
    typealias L = KMetrics.Library
    let model: LibraryModel
    @Binding var openFilter: LibraryFilter?
    let wrapped: Bool
    /// B69: keys go back to the grid after the toggle changes, so Space shuffles again.
    var returnFocus: () -> Void = {}

    var body: some View {
        if wrapped {
            HStack(alignment: .top, spacing: L.filterGap) {
                KFlowLayout(spacing: L.filterGap, leading: true) { filterButtons }
                    .frame(maxWidth: .infinity, alignment: .leading)
                uiReadyToggle.frame(height: L.filterHeight)
            }
        } else {
            HStack {
                HStack(spacing: L.filterGap) { filterButtons }
                Spacer(minLength: L.filterGap)
                uiReadyToggle
            }
        }
    }

    @ViewBuilder private var filterButtons: some View {
        ForEach(LibraryFilter.allCases, id: \.self) { filter in
            Button { openFilter = openFilter == filter ? nil : filter } label: {
                Text(filter.title).foregroundStyle(KColor.textSecondary)
                Text(model.valueTitle(for: filter))
                Icon(.chevronDown, size: L.filterChevron).foregroundStyle(KColor.textHint)
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .filter))
            .fixedSize()
            .focusEffectDisabled()
            .accessibilityLabel("\(filter.title), \(model.valueTitle(for: filter))")
            .anchorPreference(key: FilterAnchorKey.self, value: .bounds) { [filter: $0] }
        }
    }

    private var uiReadyToggle: some View {
        Toggle(isOn: Binding(get: { model.filters.uiReadyOnly }, set: { on in
            var f = model.filters
            f.uiReadyOnly = on
            Task { await model.setFilters(f) }
            returnFocus()
        })) {
            Text("UI ready").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
        }
        .toggleStyle(KToggleStyle())
        .fixedSize()
    }
}

/// Audit 2, I7: what a key does while a Library filter menu is open. Up and down move the ringed row (from the chosen
/// one, or the first), Return picks it, and every other grid key is taken so nothing acts behind the menu.
enum LibraryMenuKeys {
    enum Result: Equatable { case highlight(Int), pick(Int), swallow, ignore }

    /// Audit 4, A21: the ringed row as VoiceOver hears it, "Warm, 23 palettes".
    static func spoken(_ option: LibraryFilterOption) -> String {
        "\(option.title), \(option.count == 1 ? "1 palette" : "\(option.count) palettes")"
    }

    static func route(_ key: KeyEquivalent, row: Int?, count: Int) -> Result {
        guard count > 0 else { return key == .return || key == .space ? .swallow : .ignore }
        switch key {
        case .upArrow: return .highlight(max(0, (row ?? 0) - 1))
        case .downArrow: return .highlight(row.map { min(count - 1, $0 + 1) } ?? 0)
        case .return: return row.map { .pick(min($0, count - 1)) } ?? .swallow
        case .space, .leftArrow, .rightArrow: return .swallow
        default: return .ignore
        }
    }
}

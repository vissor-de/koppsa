import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Observation

/// A palette card in the Library grid (screens 07, 68).
struct LibraryItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let hex: [String]
    let toneCount: Int
    /// Similar results: the distance shown on the card (paletteDistance for the whole palette, signatureDistance
    /// for the mood).
    let distance: Double?
}

/// One button of the filter bar (doc 04 6.1, screen 07), in the drawn order.
enum LibraryFilter: String, CaseIterable, Hashable, Sendable {
    case tones, base, intensity, temperature, contrast

    var title: String {
        switch self {
        case .tones: "Tones"
        case .base: "Base"
        case .intensity: "Intensity"
        case .temperature: "Temperature"
        case .contrast: "Contrast"
        }
    }
}

/// One row of a filter menu (screen 69): its title, the filters it sets, whether it is the current one, and how many
/// palettes of the collection pass with it.
struct LibraryFilterOption: Hashable, Sendable {
    let title: String
    let filters: LibraryFilters
    let selected: Bool
    let count: Int
}

/// The similar search's basis (screen 68).
enum SimilarMode: String, CaseIterable, Hashable, Sendable {
    case wholePalette, mood, hues

    var title: String {
        switch self {
        case .wholePalette: "Whole palette"
        case .mood: "Mood only"
        case .hues: "Hues only"
        }
    }

    /// The catalog's similarity mode.
    var catalogMode: SimilarityMode {
        switch self {
        case .wholePalette: .whole
        case .mood: .mood
        case .hues: .hues
        }
    }
}

/// A palette outside the library to find similar to (H16): the open palette's name, strip and engine palette.
struct SimilarRequest: Hashable, Sendable {
    let name: String
    let hex: [String]
    let palette: Palette
}

/// What the similar view compares against: a library palette, or the open palette.
enum SimilarSource: Hashable, Sendable {
    case library(String)
    case palette(SimilarRequest)
}

/// The similar view's reference card (screen 68): the source's name and strip.
struct SimilarReference: Hashable, Sendable {
    let name: String
    let hex: [String]
}

struct SimilarState: Hashable, Sendable {
    let source: SimilarSource
    var mode: SimilarMode
}

/// The shuffle bag of one window (doc 04 7.3), with the collection and filters it was made for.
struct LibraryShuffle: Sendable {
    let collection: CollectionRef
    let filters: LibraryFilters
    var bag: ShuffleBag
}

/// One chip of the narrow Library page's collection row (Group 7A).
struct LibraryCollectionChip: Identifiable, Hashable, Sendable {
    enum Action: Hashable, Sendable {
        case select(CollectionRef)
        case toggle(Facet)
    }

    let id: String
    let title: String
    let count: Int
    let action: Action
    let selected: Bool
}

/// A collection group in the sidebar (screen 07): an editorial collection (a row of its own), or a facet with its
/// collections.
struct LibraryGroup: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case editorial(String)
        case facet(Facet)
    }

    let kind: Kind
    let title: String
    let count: Int
    let collections: [FacetCollection]

    var id: String {
        switch kind {
        case .editorial(let id): "editorial:\(id)"
        case .facet(let f): "facet:\(f.rawValue)"
        }
    }
}

/// The selected palette in the inspector (screen 07).
struct LibraryDetail: Hashable, Sendable {
    struct ToneRow: Hashable, Sendable {
        let hex: String
        let name: String
    }

    let id: String
    let name: String
    /// "Lakes · kp-0117": the collection and the palette's id.
    let subtitle: String
    let hex: [String]
    let tones: [ToneRow]
    let tags: [String]
    /// WCAG ratio of the default text role on the default background role.
    let textContrast: Double
    let uiReady: Bool
}

/// The Library door's state for one window (screens 07, 08, 68, 69): collection, filters, search text, results,
/// selection and the similar search. Every name, tag, count and number comes from the catalog or the engines.
@Observable @MainActor final class LibraryModel {
    let catalog: LibraryCatalog
    let naming: Naming
    /// The library's licence ("CC BY 4.0"), from LICENSE-LIBRARY.md.
    let licence: String?

    private(set) var collection: CollectionRef = .all
    /// Audit 4, A17: the grid's live column count (more on a large display), which the arrow keys follow.
    var gridColumns = KMetrics.Library.columns
    /// The inspector's content by palette and collection (the subtitle names the collection). The catalog never
    /// changes while the app runs, so nothing is ever stale.
    struct DetailKey: Hashable { let id: String; let collection: CollectionRef }
    @ObservationIgnored private var detailCache: [DetailKey: LibraryDetail] = [:]
    /// How many details were built (not taken from the cache), for the tests.
    @ObservationIgnored private(set) var detailBuilds = 0
    /// The facet whose collections show in the sidebar.
    var expanded: Facet?
    private(set) var filters = LibraryFilters()
    private(set) var query = ""
    /// The grid: the collection with the filters, or the search results while there is text.
    private(set) var items: [LibraryItem] = []
    var selectedID: String? { didSet { selected.move(from: oldValue, to: selectedID) } }
    /// Per card: whether it is selected; the grid's cards read these, so a click updates two cards.
    @ObservationIgnored let selected = KSelectionFlags<String>()
    private(set) var similar: SimilarState?
    private(set) var similarItems: [LibraryItem] = []
    /// No results (08): the explanation and the nearest palettes.
    private(set) var emptyExplanation = ""
    private(set) var nearest: [LibraryItem] = []
    /// B71: the library ids Your library already holds a copy of (its palettes' libraryOrigin), for the heart.
    private(set) var savedOrigins: Set<String> = []

    private var generation = 0
    private let tagTitles: [String: String]

    init(catalog: LibraryCatalog, naming: Naming, licence: String?) {
        self.catalog = catalog
        self.naming = naming
        self.licence = licence
        var titles = [String: String]()
        for v in catalog.data.vocabulary { titles[v.id] = v.forms.first ?? v.id }
        for i in catalog.data.industries { titles[i.id] = i.forms.first ?? i.id }
        tagTitles = titles
        items = catalog.ids(in: .all).compactMap { item($0) }
        selectedID = items.first?.id
    }

    /// The short licence name in LICENSE-LIBRARY.md: the bracketed name after "licensed under".
    static func licence(fromLicenceFile text: String) -> String? {
        guard let m = text.firstMatch(of: /licensed under [^(]*\(([^)]+)\)/) else { return nil }
        return String(m.1)
    }

    // MARK: Collections

    var groups: [LibraryGroup] {
        let editorial = catalog.editorialCollections().map { c in
            LibraryGroup(kind: .editorial(c.id), title: c.title, count: catalog.ids(in: .editorial(id: c.id)).count,
                         collections: [])
        }
        let facets = catalog.facetCollections().map { f in
            LibraryGroup(kind: .facet(f.facet), title: Self.title(f.facet), count: f.collections.map(\.count).reduce(0, +),
                         collections: f.collections)
        }
        return editorial + facets
    }

    static func title(_ facet: Facet) -> String { facet.rawValue.capitalized }

    /// Below 1320 wide the sidebar is the icon rail, which has no collections: the Library page then shows them as
    /// a row of chips over the filters (Group 7A, A10/B55). From 1320 up the sidebar lists them and the row hides.
    static func showsCollectionChips(windowWidth: CGFloat) -> Bool {
        ShellLayout.sidebarStyle(windowWidth: windowWidth) == .rail
    }

    /// The chip row, in the sidebar's order: All (the whole library), each editorial collection, each facet; an
    /// open facet's collections follow its chip, as they follow its row in the sidebar.
    var collectionChips: [LibraryCollectionChip] {
        var chips = [LibraryCollectionChip(id: "all", title: "All", count: catalog.ids(in: .all).count,
                                           action: .select(.all), selected: collection == .all)]
        for g in groups {
            switch g.kind {
            case .editorial(let id):
                chips.append(LibraryCollectionChip(id: g.id, title: g.title, count: g.count,
                                                   action: .select(.editorial(id: id)),
                                                   selected: collection == .editorial(id: id)))
            case .facet(let facet):
                chips.append(LibraryCollectionChip(id: g.id, title: g.title, count: g.count, action: .toggle(facet),
                                                   selected: expanded == facet))
                guard expanded == facet else { continue }
                for c in g.collections {
                    chips.append(LibraryCollectionChip(id: "\(g.id)/\(c.title)", title: Self.display(c.title), count: c.count,
                                                       action: .select(c.ref), selected: collection == c.ref))
                }
            }
        }
        return chips
    }

    /// A chip's click: a collection is selected as its sidebar row would select it; a facet opens or closes.
    func perform(_ chip: LibraryCollectionChip) async {
        switch chip.action {
        case .select(let ref): await select(ref)
        case .toggle(let facet): expanded = expanded == facet ? nil : facet
        }
    }

    /// First letter upper case, as the sidebar and header draw collection names.
    static func display(_ title: String) -> String { title.prefix(1).uppercased() + title.dropFirst() }

    /// The header and sidebar name of a collection.
    func title(of ref: CollectionRef) -> String {
        switch ref {
        case .all: return "Library"
        case .editorial(let id): return catalog.editorialCollections().first { $0.id == id }?.title ?? id
        case let .facet(facet, id):
            let c = catalog.facetCollections().first { $0.facet == facet }?.collections.first { $0.ref == ref }
            return Self.display(c?.title ?? tagTitles[id] ?? id)
        }
    }

    /// "Place /" before a facet collection's title.
    func prefix(of ref: CollectionRef) -> String? {
        if case let .facet(facet, _) = ref { return "\(Self.title(facet)) /" }
        return nil
    }

    func select(_ ref: CollectionRef) async {
        collection = ref
        if case let .facet(facet, _) = ref { expanded = facet }
        similar = nil
        await refresh()
    }

    // MARK: Filters

    func setFilters(_ f: LibraryFilters) async {
        filters = f
        await refresh()
    }

    func resetFilters() async { await setFilters(LibraryFilters()) }

    var activeFilterCount: Int {
        [filters.toneCount != nil, filters.base != nil, filters.intensity != nil, filters.temperature != nil,
         filters.contrast != nil, filters.uiReadyOnly, filters.temperatureRange != nil].filter { $0 }.count
    }

    /// The rows of a filter's menu, "Any" first, each with the count it would show.
    func options(for filter: LibraryFilter) -> [LibraryFilterOption] {
        Self.choices(for: filter).map { choice in
            var f = filters
            Self.apply(choice.value, to: filter, in: &f)
            return LibraryFilterOption(title: choice.title, filters: f, selected: f == filters,
                                       count: catalog.ids(in: collection, filters: f).count)
        }
    }

    /// The value the filter's button shows; a free temperature range shows as "−1.0 to −0.2".
    func valueTitle(for filter: LibraryFilter) -> String {
        if filter == .temperature, let r = filters.temperatureRange { return Self.rangeText(r) }
        return Self.choices(for: filter).first { Self.value(of: filter, in: filters) == $0.value }?.title ?? "Any"
    }

    /// A filter's choice: nil is Any; otherwise the band's raw value or the tone count.
    typealias Choice = (value: String?, title: String)

    /// Doc 04 6.1's options; temperature in the drawn order (screen 69); muted is drawn as "Soft" (screen 07).
    static func choices(for filter: LibraryFilter) -> [Choice] {
        switch filter {
        case .tones: [(nil, "Any")] + (3...8).map { ("\($0)", "\($0)") }
        case .base: [(nil, "Any"), (FilterFlags.Base.light.rawValue, "Light"), (FilterFlags.Base.dark.rawValue, "Dark")]
        case .intensity: [(nil, "Any"), (FilterFlags.Intensity.muted.rawValue, "Soft"),
                          (FilterFlags.Intensity.balanced.rawValue, "Balanced"), (FilterFlags.Intensity.vivid.rawValue, "Vivid")]
        case .temperature: [(nil, "Any"), (FilterFlags.TemperatureBand.warm.rawValue, "Warm"),
                            (FilterFlags.TemperatureBand.neutral.rawValue, "Neutral"),
                            (FilterFlags.TemperatureBand.cool.rawValue, "Cool")]
        case .contrast: [(nil, "Any"), (FilterFlags.ContrastBand.low.rawValue, "Low"),
                         (FilterFlags.ContrastBand.medium.rawValue, "Medium"), (FilterFlags.ContrastBand.high.rawValue, "High")]
        }
    }

    static func value(of filter: LibraryFilter, in f: LibraryFilters) -> String? {
        switch filter {
        case .tones: f.toneCount.map(String.init)
        case .base: f.base?.rawValue
        case .intensity: f.intensity?.rawValue
        case .temperature: f.temperature?.rawValue
        case .contrast: f.contrast?.rawValue
        }
    }

    static func apply(_ value: String?, to filter: LibraryFilter, in f: inout LibraryFilters) {
        switch filter {
        case .tones: f.toneCount = value.flatMap { Int($0) }
        case .base: f.base = value.flatMap(FilterFlags.Base.init(rawValue:))
        case .intensity: f.intensity = value.flatMap(FilterFlags.Intensity.init(rawValue:))
        case .temperature:
            f.temperature = value.flatMap(FilterFlags.TemperatureBand.init(rawValue:))
            f.temperatureRange = nil
        case .contrast: f.contrast = value.flatMap(FilterFlags.ContrastBand.init(rawValue:))
        }
    }

    /// Doc 04 6.1: cool below -0.25, warm above 0.25, on the temperature scale -1 to 1.
    static let temperatureScale: ClosedRange<Double> = -1...1
    static let temperatureCoolBelow = -0.25
    static let temperatureWarmAbove = 0.25

    /// The temperature range of the current choice, shown under the menu's rows (screen 69).
    static func temperatureRange(_ band: FilterFlags.TemperatureBand?) -> ClosedRange<Double> {
        switch band {
        case .cool: temperatureScale.lowerBound...temperatureCoolBelow
        case .neutral: temperatureCoolBelow...temperatureWarmAbove
        case .warm: temperatureWarmAbove...temperatureScale.upperBound
        case nil: temperatureScale
        }
    }

    /// The range the menu's track shows: the free range, else the band's.
    var shownTemperatureRange: ClosedRange<Double> {
        filters.temperatureRange ?? Self.temperatureRange(filters.temperature)
    }

    /// B63: the scale value at `x` on the menu's track, `width` wide.
    static func trackValue(_ x: CGFloat, _ width: CGFloat) -> Double {
        let scale = temperatureScale
        return scale.lowerBound + (scale.upperBound - scale.lowerBound) * min(max(Double(x / max(width, 1)), 0), 1)
    }

    /// B63: the step a dragged range snaps to, as screen 69 writes it ("−1.0 to −0.2").
    static let temperatureStep = 0.1

    /// B63: the free range between two points of the track (either order), snapped to the step and kept on the
    /// scale; at least one step wide.
    /// Audit 4, A30: the range with one end moved a step (0.1) by VoiceOver or the keyboard; the ends never cross.
    static func adjustedRange(_ r: ClosedRange<Double>, upperEnd: Bool, up: Bool) -> ClosedRange<Double> {
        let d = up ? temperatureStep : -temperatureStep
        let lo = upperEnd ? r.lowerBound : min(r.lowerBound + d, r.upperBound - temperatureStep)
        let hi = upperEnd ? max(r.upperBound + d, r.lowerBound + temperatureStep) : r.upperBound
        return freeRange(from: lo, to: hi)
    }

    static func freeRange(from a: Double, to b: Double) -> ClosedRange<Double> {
        func snap(_ v: Double) -> Double {
            // Divided, not multiplied, so 0.3 is the literal 0.3 (3 * 0.1 is not).
            let s = (v / temperatureStep).rounded() / (1 / temperatureStep).rounded()
            return min(max(s, temperatureScale.lowerBound), temperatureScale.upperBound)
        }
        var lo = snap(min(a, b)), hi = snap(max(a, b))
        if hi - lo < temperatureStep - 1e-9 {
            if hi + temperatureStep <= temperatureScale.upperBound + 1e-9 { hi = snap(lo + temperatureStep) } else { lo = snap(hi - temperatureStep) }
        }
        return lo...hi
    }

    /// B63: "Or pick a range": a free range in place of the band.
    func setTemperatureRange(_ r: ClosedRange<Double>) async {
        var f = filters
        f.temperature = nil
        f.temperatureRange = r
        await setFilters(f)
    }

    static func rangeText(_ r: ClosedRange<Double>) -> String { "\(number(r.lowerBound)) to \(number(r.upperBound))" }

    /// At least one decimal, at most two; a real minus sign.
    static func number(_ v: Double) -> String {
        var s = String(format: "%.2f", abs(v))
        if s.hasSuffix("0") { s.removeLast() }
        return (v < 0 ? "−" : "") + s
    }

    // MARK: Search

    func setQuery(_ text: String) async {
        query = text
        similar = nil
        await refresh()
    }

    var searchInput: SearchInput? {
        let t = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : LibraryCatalog.detect(t)
    }

    /// The colour the search field holds, for its swatch (screen 08).
    var queryColour: OKLCH? {
        if case .colour(let c) = searchInput { return c }
        return nil
    }

    /// Runs the collection, filters and search again; a newer call wins.
    func refresh() async {
        generation += 1
        let g = generation
        var ids: [String]
        if let input = searchInput {
            ids = await catalog.search(input, in: collection, filters: filters, limit: catalog.bundle.entries.count).map(\.id)
        } else {
            ids = catalog.ids(in: collection, filters: filters)
        }
        guard g == generation else { return }
        items = ids.compactMap { item($0) }
        if let s = selectedID, items.contains(where: { $0.id == s }) {} else { selectedID = items.first?.id }
        if items.isEmpty {
            let near = await nearestItems()
            guard g == generation else { return }
            nearest = near
            emptyExplanation = explanation(near: near)
        } else {
            nearest = []
            emptyExplanation = ""
        }
        if similar != nil { await refreshSimilar() }
    }

    var showsNoResults: Bool { similar == nil && items.isEmpty }

    /// "Search all collections": the same text and filters over the whole library.
    func searchAllCollections() async { await select(.all) }

    // MARK: No results (08)

    /// Every palette by how many of the active conditions it misses (the collection, each filter, the search),
    /// then by its closest tone to a searched colour, then id; the first three.
    func nearestItems() async -> [LibraryItem] {
        let inCollection = Set(catalog.ids(in: collection))
        var matchesQuery: Set<String>?
        var colourLab: OKLab?
        switch searchInput {
        case .words(let text)?:
            matchesQuery = Set(await catalog.search(.words(text), limit: catalog.bundle.entries.count).map(\.id))
        case .colour(let c)?:
            matchesQuery = Set(await catalog.search(.colour(c), limit: catalog.bundle.entries.count).map(\.id))
            colourLab = c.mapped(to: .sRGB).lab
        default: break
        }
        let ranked = catalog.ids(in: .all).compactMap { id -> (id: String, misses: Int, distance: Double)? in
            guard let entry = catalog.entry(id: id), let palette = catalog.palette(id: id) else { return nil }
            var misses = inCollection.contains(id) ? 0 : 1
            misses += Self.failedFilters(filters, entry.flags, temperature: entry.signature.temperature)
            if let matchesQuery, !matchesQuery.contains(id) { misses += 1 }
            let d = colourLab.map { lab in Proposals.distanceLabs(palette).map { lab.distance(to: $0) }.min() ?? .infinity } ?? 0
            return (id, misses, d)
        }.sorted { a, b in
            if a.misses != b.misses { return a.misses < b.misses }
            if a.distance != b.distance { return a.distance < b.distance }
            return a.id < b.id
        }
        return ranked.prefix(KMetrics.Library.nearCount).compactMap { item($0.id) }
    }

    /// How many active filters a palette fails.
    static func failedFilters(_ f: LibraryFilters, _ flags: FilterFlags, temperature: Double? = nil) -> Int {
        var n = 0
        if let r = f.temperatureRange, let t = temperature, !r.contains(t) { n += 1 }
        if let t = f.toneCount, flags.toneCount != t { n += 1 }
        if let b = f.base, b == .mid || flags.base != b { n += 1 }
        if let i = f.intensity, flags.intensity != i { n += 1 }
        if let t = f.temperature, flags.temperature != t { n += 1 }
        if let c = f.contrast, flags.contrast != c { n += 1 }
        if f.uiReadyOnly, !flags.uiReady { n += 1 }
        return n
    }

    /// The active filters as words, in the filter bar's order.
    static func adjectives(_ f: LibraryFilters) -> [String] {
        var out = [String]()
        for filter in LibraryFilter.allCases {
            guard let v = value(of: filter, in: f),
                  let title = choices(for: filter).first(where: { $0.value == v })?.title.lowercased() else { continue }
            switch filter {
            case .tones: out.append("\(title)-tone")
            case .contrast: out.append("\(title)-contrast")
            default: out.append(title)
            }
        }
        if let r = f.temperatureRange { out.append("\(rangeText(r)) temperature") }
        if f.uiReadyOnly { out.append("UI-ready") }
        return out
    }

    /// "Lakes has no soft, cool palette with a tone near #e8a23a. The nearest ones sit in Light and in Season."
    func explanation(near: [LibraryItem]) -> String {
        let subject = collection == .all ? "The library" : title(of: collection)
        let adjectives = Self.adjectives(filters)
        var sentence = "\(subject) has no " + (adjectives.isEmpty ? "" : adjectives.joined(separator: ", ") + " ") + "palette"
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        switch searchInput {
        case .colour?: sentence += " with a tone near \(text)"
        case .words?: sentence += " matching “\(text)”"
        default: break
        }
        sentence += "."
        let places = nearGroups(near)
        if !places.isEmpty {
            sentence += " The nearest ones sit in " + Self.list(places.map { $0 }, joiner: "in ") + "."
        }
        return sentence
    }

    /// For each near palette, the first sidebar group with a collection that holds it; each group once.
    func nearGroups(_ near: [LibraryItem]) -> [String] {
        var out = [String]()
        for item in near {
            let group = groups.first { g in
                switch g.kind {
                case .editorial(let id): catalog.ids(in: .editorial(id: id)).contains(item.id)
                case .facet: g.collections.contains { catalog.ids(in: $0.ref).contains(item.id) }
                }
            }
            if let title = group?.title, !out.contains(title) { out.append(title) }
        }
        return out
    }

    /// "A", "A and in B", "A, in B and in C".
    static func list(_ items: [String], joiner: String) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        let rest = items.dropFirst().map { joiner + $0 }
        // Safe: reached only when items.count > 1, so rest is not empty.
        return ([items[0]] + rest.dropLast()).joined(separator: ", ") + " and " + rest.last!
    }

    // MARK: Similar (68)

    func findSimilar(_ id: String) async {
        similar = SimilarState(source: .library(id), mode: .wholePalette)
        await refreshSimilar()
    }

    /// Find similar in library for the open palette (H16): every library palette, closest first.
    func findSimilar(to request: SimilarRequest) async {
        similar = SimilarState(source: .palette(request), mode: .wholePalette)
        await refreshSimilar()
    }

    /// The reference card: the library palette's name and strip, or the open palette's.
    var similarReference: SimilarReference? {
        switch similar?.source {
        case .library(let id): item(id).map { SimilarReference(name: $0.name, hex: $0.hex) }
        case .palette(let r): SimilarReference(name: r.name, hex: r.hex)
        case nil: nil
        }
    }

    func setSimilarMode(_ mode: SimilarMode) async {
        guard similar != nil else { return }
        similar?.mode = mode
        await refreshSimilar()
    }

    func clearSimilar() {
        similar = nil
        similarItems = []
        if let s = selectedID, items.contains(where: { $0.id == s }) {} else { selectedID = items.first?.id }
    }

    /// From the whole library, closest first: paletteDistance without near-duplicates (doc 04 7.2), the mood
    /// signature's distance or the hue distance; for the open palette nothing is left out.
    func refreshSimilar() async {
        guard let similar else { similarItems = []; return }
        let hits: [SearchHit]
        switch similar.source {
        case .library(let id):
            hits = await catalog.search(.similar(id: id, mode: similar.mode.catalogMode), limit: catalog.bundle.entries.count)
        case .palette(let r):
            hits = catalog.similar(to: r.palette, mode: similar.mode.catalogMode)
        }
        similarItems = hits.compactMap { item($0.id, distance: $0.detail) }
        if let s = selectedID, similarItems.contains(where: { $0.id == s }) {} else { selectedID = similarItems.first?.id }
    }

    // MARK: Selection, shuffle, open

    /// What the arrow keys and Return act on: the similar results while they show, else the grid.
    var visibleItems: [LibraryItem] { similar == nil ? items : similarItems }

    func move(by delta: Int) {
        let list = visibleItems
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == selectedID } ?? 0
        let next = list[min(max(0, i + delta), list.count - 1)]
        // Audit 4, A21: the card an arrow lands on is spoken.
        if next.id != selectedID { KAnnounce.post(next.name) }
        selectedID = next.id
    }

    /// The next palette of the collection with the filters, from the window's bag; a new bag when the collection
    /// or the filters changed. The search text is cleared so the palette shows in the grid.
    @discardableResult func shuffle(in session: PaletteSession, seed: UInt64 = .random(in: .min ... .max)) async -> String? {
        if session.libraryShuffle?.collection != collection || session.libraryShuffle?.filters != filters {
            session.libraryShuffle = LibraryShuffle(collection: collection, filters: filters,
                                                    bag: ShuffleBag(ids: catalog.ids(in: collection, filters: filters),
                                                                    seed: seed))
        }
        guard let id = session.libraryShuffle?.bag.next() else { return nil }
        if !query.isEmpty || similar != nil {
            query = ""
            similar = nil
            await refresh()
        }
        selectedID = id
        return id
    }

    // MARK: Heart (B71)

    /// Reads which library palettes Your library already holds.
    func refreshSaved(_ store: PaletteStore?) async {
        guard let store else { savedOrigins = []; return }
        savedOrigins = Set(await store.list().summaries.compactMap(\.libraryOrigin))
    }

    func isSaved(_ id: String) -> Bool { savedOrigins.contains(id) }

    /// B71: the heart adds a copy once; a palette already in Your library gets no second copy.
    enum HeartResult: Equatable { case added(String), alreadySaved(String) }

    /// The heart's click: a copy into Your library unless one is there; the toast's sentence either way.
    func heart(_ id: String, factory: PaletteFactory) async throws -> HeartResult {
        let name = catalog.entry(id: id)?.file.name ?? id
        if isSaved(id) { return .alreadySaved(name) }
        let copy = try await factory.fromLibrary(id: id)
        savedOrigins.insert(id)
        heartUndo.append(HeartStep(libraryID: id, copy: copy, factory: factory))
        heartRedo = []
        return .added(name)
    }

    // MARK: Undo (audit 1, S11)

    /// A heart: the library palette and the copy it added to Your library.
    struct HeartStep: Sendable {
        let libraryID: String
        let copy: UUID
        let factory: PaletteFactory
    }

    private(set) var heartUndo: [HeartStep] = []
    private(set) var heartRedo: [HeartStep] = []
    var undoActionName: String? { heartUndo.isEmpty ? nil : "Add to Your library" }
    var redoActionName: String? { heartRedo.isEmpty ? nil : "Add to Your library" }
    /// Store changes (Your library's list, the sidebar counts) after an undo or redo.
    @ObservationIgnored var onStoreChange: @MainActor () -> Void = {}

    /// ⌘Z in the Library: the copy a heart added goes (it was only just made, so it does not wait in Recently
    /// deleted). A copy edited or opened since is left alone: then the step is dropped.
    @discardableResult func undoHeart() async -> Bool {
        guard let step = heartUndo.popLast() else { return false }
        let store = step.factory.store
        do {
            if OpenSessions.shared.sessions.contains(where: { $0.document?.id == step.copy }) { return false }
            try await store.delete(step.copy)
            try await store.deletePermanently(step.copy)
        } catch {
            heartUndo.append(step)
            return false
        }
        await refreshSaved(store)
        heartRedo.append(step)
        onStoreChange()
        return true
    }

    /// ⇧⌘Z in the Library: added again.
    @discardableResult func redoHeart() async -> Bool {
        guard let step = heartRedo.popLast() else { return false }
        do {
            let copy = try await step.factory.fromLibrary(id: step.libraryID)
            savedOrigins.insert(step.libraryID)
            heartUndo.append(HeartStep(libraryID: step.libraryID, copy: copy, factory: step.factory))
        } catch {
            heartRedo.append(step)
            return false
        }
        onStoreChange()
        return true
    }

    nonisolated static func heartText(_ r: HeartResult) -> String {
        switch r {
        case .added(let name): "Added \(name) to Your library"
        case .alreadySaved(let name): "\(name) is already in Your library"
        }
    }

    // MARK: Reveal (B103)

    /// B103: the Curator's "Open kp-0117": the library palette selected in the grid. When the collection, filters
    /// or search hide it, the whole library without filters or search shows instead.
    func reveal(_ id: String) async {
        guard catalog.entry(id: id) != nil else { return }
        if similar != nil { clearSimilar() }
        if !items.contains(where: { $0.id == id }) {
            query = ""
            filters = LibraryFilters()
            await select(.all)
        }
        selectedID = id
    }

    /// Copies the library palette into the store (the library is never changed) and opens it.
    /// Audit 2, I11: every Open of a library palette (the grid, the inspector, the command palette) says so in the
    /// window's toast when it fails, as Start and the doors do, instead of doing nothing.
    @discardableResult func openOrReport(_ id: String, factory: PaletteFactory?, session: PaletteSession) async -> Bool {
        // One at a time; the spinner (Wallpapers' busy pattern) only once the copy has run past the delay.
        let opened = await opening.run(id) { () async -> Bool in
            do {
                guard let factory else { throw LibraryOpenUnavailable() }
                try await open(id, factory: factory, session: session)
                return true
            } catch {
                AppServices.log.error("Cannot open a library palette: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.open, in: session)
                return false
            }
        }
        return opened ?? false
    }

    private struct LibraryOpenUnavailable: Error {}

    /// Audit 2, I11: the palette being opened (copied into Your library), and the spinner past the delay.
    let opening = DelayedBusy<String>(delay: KMetrics.Library.openingDelay)
    /// The palette whose Open shows the spinner.
    var busyID: String? { opening.shown }

    @discardableResult func open(_ id: String, factory: PaletteFactory, session: PaletteSession) async throws -> UUID {
        let newID = try await factory.fromLibrary(id: id)
        session.destination = .palette(newID)
        return newID
    }

    // MARK: Data

    func item(_ id: String, distance: Double? = nil) -> LibraryItem? {
        guard let entry = catalog.entry(id: id) else { return nil }
        return LibraryItem(id: id, name: entry.file.name, hex: entry.srgbHex, toneCount: entry.srgbHex.count,
                           distance: distance)
    }

    func detail(_ id: String) -> LibraryDetail? {
        guard let entry = catalog.entry(id: id), let palette = catalog.palette(id: id) else { return nil }
        let text = Roles.color(entry.roles.text, in: palette)
        let background = Roles.color(entry.roles.background, in: palette)
        var tones = [LibraryDetail.ToneRow]()
        let names = PaletteLabel.toneNames(palette.tones.map(\.color), naming: naming)
        for (k, (hex, _)) in zip(entry.srgbHex, palette.tones).enumerated() {
            tones.append(LibraryDetail.ToneRow(hex: hex, name: Self.display(names[k])))
        }
        var tags = [String]()
        for facet in entry.file.tags.facets {
            for tag in facet.values { tags.append(tagTitles[tag] ?? tag) }
        }
        let subtitle = "\(title(of: collection)) · \(id)"
        return LibraryDetail(id: id, name: entry.file.name, subtitle: subtitle, hex: entry.srgbHex, tones: tones,
                             tags: tags, textContrast: WCAG.ratio(text, background), uiReady: entry.uiReady)
    }

    /// The selected palette's inspector content, built from the catalog in memory (no file is read) once per
    /// palette and collection: selecting it again takes it from the cache.
    var selectedDetail: LibraryDetail? {
        guard let id = selectedID else { return nil }
        let key = DetailKey(id: id, collection: collection)
        if let d = detailCache[key] { return d }
        guard let d = detail(id) else { return nil }
        detailCache[key] = d
        detailBuilds += 1
        return d
    }
}

/// Wallpapers' busy pattern (doc 10 5.2), for any one-at-a-time action: `running` from the start, `shown` (the
/// spinner) only once it has run past `delay`, so a quick action shows nothing. A second run while one is going
/// does not start (nil).
@Observable @MainActor final class DelayedBusy<ID: Equatable & Sendable> {
    private(set) var running: ID?
    private(set) var shown: ID?
    @ObservationIgnored let delay: Duration
    @ObservationIgnored var sleep: @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }

    init(delay: Duration) { self.delay = delay }

    func run<T>(_ id: ID, _ body: () async -> T) async -> T? {
        guard running == nil else { return nil }
        running = id
        let sleep = sleep, delay = delay
        let timer = Task { [weak self] in
            await sleep(delay)
            guard !Task.isCancelled, let self, self.running == id else { return }
            self.shown = id
        }
        let result = await body()
        timer.cancel()
        running = nil
        shown = nil
        return result
    }
}

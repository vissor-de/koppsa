import KoppsaLibrary
import SwiftUI

/// The selected library palette in the inspector (screens 07, 69): the collection and id, the name and the heart,
/// the strip, the tones with hex and name, the tags, the text contrast and the licence, then Similar and
/// Open in Iterate.
struct LibraryInspector: View {
    typealias L = KMetrics.Library
    @Bindable var session: PaletteSession
    let model: LibraryModel
    @Environment(AppServices.self) private var services
    @State private var busy = false

    var body: some View {
        if let d = model.selectedDetail {
            VStack(alignment: .leading, spacing: L.inspectorGap) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: L.titleGap) {
                        Text(d.subtitle).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        Text(d.name).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    let saved = model.isSaved(d.id)
                    Button { heart(d.id) } label: {
                        Icon(.heart, size: KMetrics.Button.iconOnlyGlyph)
                            .foregroundStyle(saved ? KColor.textPrimary : KColor.textSecondary)
                            .frame(width: L.heartButton, height: L.heartButton)
                            .background(KGhostFill().clipShape(Circle().inset(by: 1)))
                            .overlay(Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
                            .contentShape(Circle())
                    }
                    .buttonStyle(KStateButtonStyle())
                    .accessibilityLabel(saved ? Self.savedLabel : Self.addLabel)
                    .accessibilityAddTraits(saved ? .isSelected : [])
                    .help(saved ? Self.savedLabel : Self.addLabel)
                }
                PaletteStrip(hex: d.hex, radius: L.inspectorStripRadius).frame(height: L.inspectorStrip)
                VStack(spacing: L.toneRowGap) {
                    ForEach(Array(d.tones.enumerated()), id: \.offset) { _, tone in toneRow(tone) }
                }
                KFlowLayout(spacing: L.tagGap, leading: true) {
                    ForEach(Array(d.tags.enumerated()), id: \.offset) { _, tag in
                        Text(tag).textStyle(KType.caption).foregroundStyle(KColor.textPrimary)
                            .padding(.horizontal, L.tagPaddingX)
                            .frame(height: L.tagHeight)
                            .background(KColor.well, in: Capsule(style: .continuous))
                            .overlay(Capsule(style: .continuous).strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    Text("Text on ground \(String(format: "%.1f", d.textContrast)):1")
                        .accessibilityLabel("Text on ground \(String(format: "%.1f", d.textContrast)) to 1, "
                                            + (d.uiReady ? "UI ready" : "not UI ready"))
                    Spacer(minLength: 0)
                    if let licence = model.licence { Text(licence) }
                }
                .textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
                Spacer(minLength: 0)
                // Never truncated: side by side when they fit, else Make a wallpaper on its own line, else one above
                // the other.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: L.actionsGap) {
                        similarButton(d.id)
                        openButton(d.id)
                        wallpaperButton(d.id, name: d.name)
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: L.actionsGap) {
                        HStack(spacing: L.actionsGap) {
                            similarButton(d.id)
                            openButton(d.id)
                        }
                        wallpaperButton(d.id, name: d.name)
                    }
                    VStack(alignment: .leading, spacing: L.actionsGap) {
                        similarButton(d.id)
                        openButton(d.id)
                        wallpaperButton(d.id, name: d.name)
                    }
                }
                .focusEffectDisabled()
            }
            // B71: which library palettes Your library holds, read again after every store change.
            .task(id: services.storeRevision) { await model.refreshSaved(services.store) }
        } else if model.showsNoResults {
            LibraryNoResultsInspector(collection: model.title(of: model.collection))
        }
    }

    /// Audit 4, A43: Your library is a name, capitalised as in the sidebar.
    static let savedLabel = "In Your library"
    static let addLabel = "Add to Your library"
    /// Audit 4, A44: one failure, one wording, as on Wallpapers.
    static let addFailed = "Couldn’t add the palette to Your library"

    /// B71: the heart adds one copy and says so in the info toast; a palette already there gets no second copy.
    private func heart(_ id: String) {
        guard !busy else { return }
        guard let factory = services.factory else {
            AppServices.log.error("Cannot copy a library palette: store or library unavailable")
            return
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await model.heart(id, factory: factory)
                if case .added = result { services.storeChanged() }
                session.toastCenter.push(.message(LibraryModel.heartText(result)), kind: .info)
            } catch {
                session.toastCenter.push(.message(Self.addFailed), kind: .error)
                AppServices.log.error("Cannot copy a library palette: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func similarButton(_ id: String) -> some View {
        Button { Task { await model.findSimilar(id) } } label: {
            Text("Similar").lineLimit(1).fixedSize()
                .frame(minWidth: L.similarButtonWidth - 2 * KMetrics.Button.paddingX)
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .large))
        .fixedSize()
        .accessibilityLabel("Find similar in library")
    }

    private func openButton(_ id: String) -> some View {
        Button { copy(id, open: true) } label: {
            // Audit 2, I11: the busy spinner in place of nothing, after the delay (KMetrics.Library.openingDelay).
            if model.busyID == id {
                ProgressView().controlSize(.small)
                    .frame(width: KMetrics.Button.iconSize, height: KMetrics.Button.iconSize)
                    .accessibilityLabel("Opening")
            }
            Text("Open in Iterate").lineLimit(1).fixedSize()
        }
            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
            .fixedSize()
            .accessibilityHint(KShortcutHint.text("Return"))
    }

    /// Doc 10 2: a wallpaper from a copy of this palette; the library palette never changes.
    private func wallpaperButton(_ id: String, name: String) -> some View {
        MakeWallpaperButton(paletteName: name) { session.makeWallpaper(from: .library(id)) }
    }

    private func toneRow(_ tone: LibraryDetail.ToneRow) -> some View {
        let shape = RoundedRectangle(cornerRadius: L.toneRowRadius, style: .continuous)
        return HStack(spacing: L.toneRowPadding) {
            RoundedRectangle(cornerRadius: L.toneSwatchRadius, style: .continuous)
                .fill(PaletteStrip.colour(tone.hex))
                .frame(width: L.toneSwatch, height: L.toneSwatch)
            Text(tone.hex).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: 0)
            Text(tone.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
        .padding(.horizontal, L.toneRowPadding)
        .frame(height: L.toneRowHeight)
        .background(KColor.well, in: shape)
        .overlay(shape.strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    /// Copies the palette into the store and opens it in Iterate.
    private func copy(_ id: String, open: Bool) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            if open {
                if await model.openOrReport(id, factory: services.factory, session: session) { services.storeChanged() }
                return
            }
            do {
                guard let factory = services.factory else { throw CocoaError(.fileNoSuchFile) }
                _ = try await factory.fromLibrary(id: id)
                services.storeChanged()
            } catch {
                session.toastCenter.push(.message(Self.addFailed), kind: .error)
                AppServices.log.error("Cannot copy a library palette: \(String(describing: error), privacy: .public)")
            }
        }
    }
}

/// The library's collections in the sidebar (screen 07): editorial collections, then each facet with its count;
/// the expanded facet lists its collections, 24 in.
struct LibraryCollectionsList: View {
    typealias L = KMetrics.Library
    typealias S = KMetrics.Shell
    let model: LibraryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Collections").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                .padding(.horizontal, S.itemPaddingX)
                .padding(.bottom, L.collectionsHeaderBottom)
                .accessibilityAddTraits(.isHeader)
            // A19: no scroll box of its own: the sidebar scrolls as one when the list is longer than the window.
            VStack(spacing: 0) {
                ForEach(model.groups) { group in
                    groupRow(group)
                    if case .facet(let facet) = group.kind, model.expanded == facet {
                        ForEach(group.collections, id: \.ref) { c in collectionRow(c) }
                    }
                }
            }
        }
    }

    private func groupRow(_ group: LibraryGroup) -> some View {
        var selected = false
        if case .editorial(let id) = group.kind { selected = model.collection == .editorial(id: id) }
        return Button {
            switch group.kind {
            case .editorial(let id): Task { await model.select(.editorial(id: id)) }
            case .facet(let facet): model.expanded = model.expanded == facet ? nil : facet
            }
        } label: {
            row(group.title, count: group.count, selected: selected, height: L.groupRowHeight, leading: S.itemPaddingX)
        }
        .buttonStyle(KRowButtonStyle(selected: selected))
        .accessibilityLabel("\(group.title), \(group.count)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func collectionRow(_ c: FacetCollection) -> some View {
        let selected = model.collection == c.ref
        let title = LibraryModel.display(c.title)
        return Button { Task { await model.select(c.ref) } } label: {
            row(title, count: c.count, selected: selected, height: L.collectionRowHeight, leading: L.collectionIndent)
        }
        .buttonStyle(KRowButtonStyle(selected: selected))
        .accessibilityLabel("\(title), \(c.count)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ title: String, count: Int, selected: Bool, height: CGFloat, leading: CGFloat) -> some View {
        HStack(spacing: KMetrics.Space.x8) {
            Text(title).textStyle(selected ? KType.segmentSelected : KType.callout)
                .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text("\(count)").textStyle(KType.monoKey).foregroundStyle(KColor.textTertiary)
        }
        .padding(.leading, leading)
        .padding(.trailing, S.itemPaddingX)
        .frame(height: height)
        .background {
            if selected { RoundedRectangle(cornerRadius: S.itemRadius, style: .continuous).fill(KColor.collectionSelected) }
        }
        .contentShape(Rectangle())
    }
}

/// Audit 2, I28 (decided): the inspector on a search with no results, in the inspectors' empty style (caption,
/// heading, a line of help; as Wallpapers' empty inspector). The page's own empty state carries the actions.
struct LibraryNoResultsInspector: View {
    typealias L = KMetrics.Library
    let collection: String

    static let heading = "No palette selected"
    static let help = "Nothing matches the search or filters. Change them, and the palette you select shows here."

    var body: some View {
        VStack(alignment: .leading, spacing: L.inspectorGap) {
            VStack(alignment: .leading, spacing: L.titleGap) {
                Text(collection).textStyle(KType.caption).foregroundStyle(KColor.textHint)
                Text(Self.heading).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(Self.help).textStyle(KType.body).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

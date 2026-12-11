import KoppsaColor
import KoppsaTokens
import SwiftUI

// MARK: History panel (screen 26)

/// An in-place rename (D110): double-click begins it with the name, return or a click away saves what was typed,
/// esc keeps the name. As the branch name in Compare does.
struct InlineRename: Hashable, Sendable {
    private(set) var editing: UUID?
    var draft = ""

    mutating func begin(_ id: UUID, name: String) {
        editing = id
        draft = name
    }

    /// Ends the edit; returns what to save (nil when cancelled or not editing).
    mutating func end(save: Bool) -> (id: UUID, name: String)? {
        guard let id = editing else { return nil }
        editing = nil
        return save ? (id, draft) : nil
    }
}

/// The inspector while History is open: today's count, the filter, and the line of changes, newest first. Clicking
/// an entry previews it; the entry the palette shows carries "now".
struct HistoryInspectorView: View {
    typealias M = KMetrics.Inspector
    @Bindable var session: PaletteSession
    let model: HistoryPanelModel
    @State private var rename = InlineRename()
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: M.titleGap) {
                    Text(model.subtitle).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Text("History").textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: KMetrics.Space.x8)
                CloseCircle(size: M.historyClose, label: "Close history") { session.closeHistory() }
            }
            KSegmented("Show", selection: $session.historyFilter,
                       options: HistoryFilter.allCases.map { ($0, $0.title) }, size: .compact)
                .fixedSize()
            VStack(alignment: .leading, spacing: M.historyRowGap) {
                ForEach(model.entries) { row($0) }
            }
            if !model.versions.isEmpty {
                VStack(alignment: .leading, spacing: M.versionGroupGap) {
                    Text("Saved versions").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(model.versions) { versionRow($0) }
                }
            }
            // Audit 3, D46 (screen 26): Save this version sits at the panel's bottom.
            Spacer(minLength: 0)
            Button { CommandRouter.perform(.saveVersion, session: session) } label: {
                Icon(.star, size: M.saveVersionIcon)
                Text("Save this version")
                ShortcutGlyphs(modifiers: [.command], key: "S").foregroundStyle(KColor.textHint).accessibilityHidden(true)
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
            .frame(width: M.saveVersionWidth)
            .focusEffectDisabled()
            // Group 7A (D91): the branch the palette is on can be made the main line from here too.
            if let branch = session.branchList.first(where: { $0.isCurrent && !$0.isMain }) {
                Button { session.makeMain(branch.head) } label: {
                    Icon(.gitBranch, size: M.saveVersionIcon)
                    Text("Make main")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                .frame(width: M.saveVersionWidth)
                .focusEffectDisabled()
                .help("Make \(branch.name) the main line")
            }
        }
    }

    private func endRename(save: Bool) {
        if let done = rename.end(save: save) { session.renameVersion(done.id, to: done.name) }
    }

    /// A saved version (screen 26): the star, the name and the time on the well. Click previews it; a double-click on
    /// the name renames it in place (return saves, esc keeps the name).
    private func versionRow(_ v: SavedVersionEntry) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.versionRowRadius, style: .continuous)
        return HStack(spacing: M.versionRowInner) {
            Icon(.star, size: M.versionStar).foregroundStyle(KColor.glowFrom)
            if rename.editing == v.id {
                TextField("", text: $rename.draft)
                    .textFieldStyle(.plain)
                    .textStyle(KType.callout)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($nameFocused)
                    // Audit 2, I80: focus once the field is there, as Your library's rename field does.
                    .onAppear { nameFocused = true }
                    .onSubmit { endRename(save: true) }
                    // A click away saves what was typed (D110), as the branch name in Compare does.
                    .onChange(of: nameFocused) { _, focused in if !focused { endRename(save: true) } }
                    .escapeLayer(.field, active: true) { endRename(save: false); return true }
                    .accessibilityLabel("Version name")
            } else {
                Text(v.name).textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The name takes the row's click too: the first click previews at once, the second of a
                    // double-click renames.
                    .onClick { n in
                        if KClick.isDouble(n) {
                            rename.begin(v.id, name: v.name)
                        } else if rename.editing != v.id {
                            session.previewVersion(v.id)
                        }
                    }
            }
            Text(v.time).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
        }
        .padding(.horizontal, M.versionRowPaddingX)
        .frame(height: M.versionRowHeight)
        // Audit 2, I57: the row steps on hover as the history rows do (KRowButtonStyle); the preview keeps its fill.
        .kRowHover(selected: v.isPreviewed, radius: M.versionRowRadius, surface: KColor.wellToken)
        .background(shape.fill(v.isPreviewed ? KColor.historyRowSelected : KColor.well))
        .overlay(shape.strokeBorder(v.isPreviewed ? KColor.historyRowRing : KColor.wellLine,
                                    lineWidth: KMetrics.Stroke.hairline))
        .contentShape(shape)
        .onTapGesture { if rename.editing != v.id { session.previewVersion(v.id) } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(v.name), saved \(v.time)")
        .accessibilityAddTraits(v.isPreviewed ? [.isButton, .isSelected] : .isButton)
    }

    private func row(_ e: HistoryEntry) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.historyRowRadius, style: .continuous)
        return Button {
            session.previewHistory(e.id)
        } label: {
            HStack(alignment: .top, spacing: M.historyRowInner) {
                Icon(e.icon, size: M.historyGlyph)
                    .foregroundStyle(e.isPreviewed ? KColor.textPrimary : KColor.textSecondary)
                    .frame(width: M.historyIcon, height: M.historyIcon)
                    .background {
                        if e.isPreviewed {
                            Circle().fill(KGradient.primaryFill)
                        } else {
                            Circle().fill(KColor.historyIconFill)
                                .overlay(Circle().strokeBorder(KColor.historyIconBorder, lineWidth: KMetrics.Stroke.hairline))
                        }
                    }
                VStack(alignment: .leading, spacing: M.historyTextGap) {
                    HStack(spacing: KMetrics.Space.x8) {
                        Text(e.title).textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                            .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                        if e.isCurrent {
                            Text("now").textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                                .padding(M.historyBadgePadding)
                                .background(Capsule().fill(KColor.iterateTagFill))
                                .overlay(Capsule().strokeBorder(KColor.iterateTagBorder, lineWidth: KMetrics.Stroke.hairline))
                        }
                    }
                    HStack(spacing: M.historyStripGap) {
                        KSwatchStrip(colours: e.strip.map(KTrackGradient.colour), radius: M.historyStripRadius)
                            .frame(width: M.historyStripWidth, height: M.historyStripHeight)
                        .accessibilityHidden(true)
                        Text(e.time).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                    }
                }
            }
            .padding(M.historyRowPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if e.isPreviewed {
                    shape.fill(KColor.historyRowSelected)
                        .overlay(shape.strokeBorder(KColor.historyRowRing, lineWidth: KMetrics.Stroke.hairline))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(KRowButtonStyle(selected: e.isPreviewed, radius: M.historyRowRadius))
        .focusEffectDisabled()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(e.title), \(e.time)\(e.isCurrent ? ", now" : "")")
        .accessibilityAddTraits(e.isPreviewed ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: Previewing a past state (screen 26)

/// Over the main area while a past state shows: what it is, Back to now (esc) and Restore this (↵).
struct HistoryPreviewBanner: View {
    typealias M = KMetrics.Iterate
    let session: PaletteSession
    let model: HistoryPreviewModel

    var body: some View {
        HStack(spacing: M.bannerGap) {
            Icon(.history, size: M.bannerIcon).foregroundStyle(KColor.glowFrom)
            VStack(alignment: .leading, spacing: M.bannerTextGap) {
                Text(model.title).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                Text(HistoryPreviewModel.note).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { session.cancelHistoryPreview() } label: {
                Text("Back to now")
                ButtonShortcut(text: "esc")
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
            Button { Task { await session.restoreHistoryPreview() } } label: {
                Icon(.refresh, size: KMetrics.Button.iconSize)
                Text("Restore this")
                ButtonShortcut(text: "↵")
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .medium))
        }
        .focusEffectDisabled()
        .padding(M.bannerPadding)
        .kCard(radius: M.bannerRadius)
    }
}

/// "From 20:47 to now": every tone then and now, and the ΔE between them.
struct HistoryDeltaCard: View {
    typealias M = KMetrics.Iterate
    let model: HistoryPreviewModel
    /// A99: Settings, Colour's hex case.
    var uppercaseHex = false

    var body: some View {
        VStack(alignment: .leading, spacing: M.deltaGap) {
            HStack {
                Text(model.since).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                Spacer(minLength: KMetrics.Space.x8)
                Text(HistoryPreviewModel.deltaNote).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
            .padding(.horizontal, M.deltaHeaderInset)
            VStack(spacing: 0) {
                ForEach(model.rows) { r in
                    HStack(spacing: M.deltaRowGap) {
                        Text(r.name).textStyle(KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(1)
                            .frame(width: M.deltaNameWidth, alignment: .leading)
                        swatch(r.then)
                        Icon(.arrowRight, size: M.deltaArrow).foregroundStyle(KColor.textHint)
                        swatch(r.now)
                        Spacer(minLength: 0)
                        Text(r.deltaE).textStyle(KType.mono12)
                            .foregroundStyle(r.visible ? KColor.textPrimary : KColor.textSecondary)
                    }
                    .padding(.horizontal, M.deltaRowPaddingX)
                    .frame(height: M.deltaRowHeight)
                    // Audit 3, D45 (screen 26): a hairline under every row but the last.
                    .overlay(alignment: .bottom) {
                        if HistoryPreviewModel.dividesBelow(r, in: model.rows) {
                            Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(M.deltaPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .kCard(radius: M.deltaRadius)
    }

    private func swatch(_ c: OKLCH) -> some View {
        HStack(spacing: M.deltaRowGap) {
            RoundedRectangle(cornerRadius: M.deltaSwatchRadius, style: .continuous).fill(KTrackGradient.colour(c))
                .frame(width: M.deltaSwatch, height: M.deltaSwatch)
            Text(uppercaseHex ? NumberFormat.hex(c).uppercased() : NumberFormat.hex(c))
                .textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
                .frame(width: M.deltaHexWidth, alignment: .leading)
        }
    }
}

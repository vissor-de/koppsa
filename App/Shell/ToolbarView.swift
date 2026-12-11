import SwiftUI

/// The toolbar row (screens 02, 13, 49 to 51): 56 high, under a hidden title bar. Left: room for the traffic
/// lights, the sidebar toggle, the symbol and name. Centre: the stage switcher, for an open palette only. Right:
/// undo, redo, history, the search pill and the inspector toggle.
struct ToolbarView: View {
    typealias S = KMetrics.Shell
    @Bindable var session: PaletteSession
    /// I1: the update pill sits here while the full sidebar (which has it in its Settings row) is not shown.
    var showsUpdatePill = false

    var body: some View {
        ToolbarRowLayout {
            HStack(spacing: S.toolbarLeftGap) {
                // The real traffic lights sit here (WindowChrome places them).
                Color.clear.frame(width: 3 * S.trafficLight + 2 * S.trafficLightGap, height: S.trafficLight)
                    .accessibilityHidden(true)
                KIconButton(icon: .layoutSidebar, label: "Toggle sidebar") { session.toggleSidebar() }
                HStack(spacing: S.symbolGap) {
                    Image("koppsa-symbol")
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: S.symbol, height: S.symbol)
                        .foregroundStyle(KColor.textPrimary)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                    if session.document != nil {
                        // Screen 13: the palette's name, its strip and the saved state.
                        ToolbarPaletteName(session: session)
                        KSwatchStrip(colours: (session.palette?.tones ?? []).map { KTrackGradient.colour($0.color) },
                                     radius: S.paletteStripRadius)
                        .frame(width: S.paletteStripWidth, height: S.paletteStripHeight)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                        if session.saveState == .saved { savedDot }
                    } else if let editor = session.wallpaperEditor {
                        // K3 (screen 73): the wallpaper's name, its palette's strip and the saved state.
                        if let wallpapers = session.wallpapersModel {
                            // K5: a click renames (screen 61's field).
                            WallpaperNameField(id: editor.recipe.id, name: editor.recipe.name, style: KType.buttonPrimary,
                                               model: wallpapers, place: .toolbar, fieldWidth: S.nameFieldWidth)
                        }
                        KSwatchStrip(colours: editor.tones.map { KTrackGradient.colour($0.color) },
                                     radius: S.paletteStripRadius)
                        .frame(width: S.paletteStripWidth, height: S.paletteStripHeight)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                        if editor.saved { savedDot }
                    } else {
                        Text("Koppsa").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                            .allowsHitTesting(false)
                    }
                }
            }

            // Always exactly one view, so the row always has its three parts: an `if` with no else gave the layout
            // no centre subview on every page without an open palette, and it placed nothing (the toolbar piled up
            // in the middle of the row until a palette was opened again).
            if session.showsStageSwitcher {
                KStageSwitcher(stage: $session.stage).padding(.horizontal, S.switcherPadding)
            } else {
                Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            }

            HStack(spacing: S.toolbarRightGap) {
                if showsUpdatePill, let text = session.updatePillText {
                    UpdatePill(text: text) { session.updateSheetOpen = true }
                }
                // Audit 1, S11: the place's one history, named as the Edit menu names it.
                let place = session.undoPlace
                KIconButton(icon: .arrowBackUp, label: place?.undoTitle ?? "Undo") {
                    if let place, place.canUndo { place.startUndo() }
                }
                    .disabled(place?.canUndo != true)
                KIconButton(icon: .arrowForwardUp, label: place?.redoTitle ?? "Redo") {
                    if let place, place.canRedo { place.startRedo() }
                }
                    .disabled(place?.canRedo != true)
                KIconButton(icon: .history, label: "History", isOn: session.historyOpen) { session.toggleHistory() }
                    .disabled(session.document == nil)
                    .accessibilityAddTraits(session.historyOpen ? .isSelected : [])
                // ⌘K: the command palette (screen 24).
                // F55: through the router, so it opens only when nothing else is over the window.
                KSearchPill { CommandRouter.perform(.search, session: session, forwardKeys: false) }
                    .keyboardShortcut(CommandID.search)
                    .padding(.horizontal, S.searchPillMargin)
                KIconButton(icon: .layoutSidebarRight, label: "Toggle inspector") { session.toggleInspector() }
            }
        }
        .padding(.leading, S.toolbarLeading)
        .padding(.trailing, S.toolbarTrailing)
        .frame(height: S.toolbarHeight)
        .background(WindowDragArea())
    }

    private var savedDot: some View {
        HStack(spacing: S.savedGap) {
            Circle().fill(KColor.statusOk).frame(width: S.savedDot, height: S.savedDot)
            Text("Saved").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}

/// The toolbar's three parts (A33): the switcher centred in the row as screen 13 draws it, while the left part
/// fits beside it; when it does not (the minimum window), the switcher moves right, never past what the right part
/// needs, so the palette's name keeps its room instead of truncating. The left part is placed at the leading edge
/// with the room up to the switcher, the right part at the trailing edge.
struct ToolbarRowLayout: Layout {
    /// Where the switcher starts, for a row `width` wide and the parts' own widths.
    static func centreX(width: CGFloat, left: CGFloat, centre: CGFloat, right: CGFloat) -> CGFloat {
        let centred = (width - centre) / 2
        guard left > centred else { return centred }
        return max(centred, min(left, width - right - centre))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? sizes.reduce(0) { $0 + $1.width }
        return CGSize(width: width, height: proposal.height ?? sizes.map(\.height).max() ?? 0)
    }

    /// Every part is placed whatever the count, by role: the first is the left part, the last the right part and a
    /// middle one the centre. A subview the layout does not place is drawn at the row's centre, which is how the
    /// toolbar once piled up there; with no centre the switcher's room is simply 0.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let last = subviews.count > 1 ? subviews[subviews.count - 1] : nil
        let middle = subviews.count > 2 ? subviews[1] : nil
        let left = first.sizeThatFits(.unspecified).width
        let centre = middle?.sizeThatFits(.unspecified).width ?? 0
        let right = last?.sizeThatFits(.unspecified).width ?? 0
        let x = Self.centreX(width: bounds.width, left: left, centre: centre, right: right)
        first.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                    proposal: ProposedViewSize(width: x, height: bounds.height))
        middle?.place(at: CGPoint(x: bounds.minX + x, y: bounds.midY), anchor: .leading,
                      proposal: ProposedViewSize(width: centre, height: bounds.height))
        let rightWidth = max(0, bounds.width - x - centre)
        last?.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing,
                    proposal: ProposedViewSize(width: min(right, rightWidth), height: bounds.height))
    }
}

/// A24 (doc 06 2): the palette's name in the toolbar; a click renames it in place, as the palette inspector's
/// Rename (D34) and Your library's (screen 61): Return or a click away saves, esc leaves it. A refused name says why
/// in the info toast; Return keeps the field open to fix it, a click away leaves the old name.
struct ToolbarPaletteName: View {
    typealias S = KMetrics.Shell
    let session: PaletteSession
    @State private var draft = ""

    private var renaming: Bool {
        get { session.toolbarRenaming }
        nonmutating set {
            session.toolbarRenaming = newValue
            session.toolbarRenameError = nil
        }
    }

    var body: some View {
        if renaming {
            YourLibraryRenameField(text: $draft, style: KType.buttonPrimary, commit: { commit(closing: false) },
                                   cancel: { renaming = false }, end: { commit(closing: true) })
                .frame(width: S.nameFieldWidth)
                .onChange(of: draft) { session.toolbarRenameError = nil }
        } else {
            Button {
                draft = session.document?.name ?? ""
                renaming = true
            } label: {
                Text(session.document?.name ?? "").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, S.nameHoverPadding)
                    .padding(.vertical, S.nameHoverPadding)
            }
            // Audit 2, I57: the name steps on hover as the toolbar's plain buttons do (the row rule over the window);
            // the padding the fill needs is taken back outside, so the toolbar lays out as before.
            .buttonStyle(KRowButtonStyle(radius: S.itemRadius, surface: KColor.bgWindowToken))
            .padding(.horizontal, -S.nameHoverPadding)
            .padding(.vertical, -S.nameHoverPadding)
            // Audit 4, A15: the tooltip names it, as the From pill does (I45), for a name cut by the update pill.
            .help(Self.renameHelp(session.document?.name))
            .accessibilityHint("Rename")
        }
    }

    /// "Rename Fuji dawn"; "Rename" with no name.
    nonisolated static func renameHelp(_ name: String?) -> String {
        guard let name, !name.isEmpty else { return "Rename" }
        return "Rename \(name)"
    }

    private func commit(closing: Bool) {
        guard renaming else { return }
        let name = draft
        if closing { renaming = false }
        Task {
            if let error = await Self.rename(session, to: name) {
                // Audit 2, I65: with the field open, the refusal is in the hint pill, as in Your library; a field
                // already closed by a click away says it in a toast.
                if session.toolbarRenaming {
                    session.toolbarRenameError = error
                } else {
                    session.toastCenter.push(.message(error), kind: .error)
                }
            } else {
                renaming = false
            }
        }
    }

    /// The session's rename when the name changed; nil when saved (or unchanged), else the store's sentence.
    static func rename(_ session: PaletteSession, to name: String) async -> String? {
        guard name != session.document?.name else { return nil }
        return await session.renamePalette(to: name)
    }
}

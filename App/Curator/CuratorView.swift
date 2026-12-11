import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import SwiftUI
import UniformTypeIdentifiers

/// Curator mode's main screen (screen 29): the header (Curator, the library pill, Import drafts, Publish batch), the
/// intake queue and the editor card for the selected draft. ↑ ↓ move through the queue, Return accepts, Delete
/// rejects, Tab and Space work the suggestions.
struct CuratorView: View {
    typealias M = KMetrics.Curator
    let session: PaletteSession
    @Bindable var service: CuratorService
    @FocusState private var focused: Bool
    @State private var renaming = false

    var body: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            header
            HStack(alignment: .top, spacing: M.columnGap) {
                CuratorQueueView(service: service)
                if service.needsRepo {
                    // B86: a cancelled folder panel leaves this way to choose again.
                    CuratorRepoPrompt(service: service)
                } else if let editor = service.editor {
                    CuratorEditorCard(service: service, editor: editor, renaming: $renaming) { focused = true }
                        .id(editor.draftID)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { key($0) }
        // B97: Tab and Space reach the suggestions before AppKit's key-view loop can take Tab for focus.
        .background { CuratorKeyMonitor { action in run(action) } }
        // Audit 2, I23: another draft ends the rename (what was typed stays, as a click away keeps it).
        .onChange(of: service.selectedID) { if renaming { renaming = false; focused = true } }
        .onAppear {
            focused = true
            session.curatorService = service
            service.onNotice = { [session] text in session.toastCenter.push(.message(text), kind: .info) }
            service.onError = { [session] text in session.toastCenter.push(.message(text), kind: .error) }
            service.openPage()
        }
        // Audit 2, I87: Publish batch, Palette id changed and Merge are drawn dialogs over the window (ShellView,
        // CuratorNoticeDialog), as Export's are, not system alerts.
    }

    private var header: some View {
        HStack {
            HStack(spacing: M.headerGap) {
                Text("Curator").textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if service.libraryVersion != nil {
                    Text(service.pillTitle).textStyle(KType.footnote).foregroundStyle(KColor.textPrimary)
                        .padding(.horizontal, M.pillPaddingX)
                        .frame(height: M.pillHeight)
                        .background(Capsule().fill(KColor.panelTop))
                        .overlay(KGlowBorder(shape: Capsule()))
                }
            }
            Spacer(minLength: M.headerButtonGap)
            HStack(spacing: M.headerButtonGap) {
                Button { service.chooseAndImport() } label: {
                    Icon(.download, size: KMetrics.Button.iconSize)
                    Text("Import drafts")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                .disabled(service.importing)
                Button("Publish batch") {
                    do { try service.publishBatch() } catch { service.report(CuratorService.publishFailed, error) }
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .action))
                .disabled(service.repo == nil)
            }
        }
    }

    static func accept(_ service: CuratorService) {
        do {
            try service.accept()
        } catch {
            service.report(CuratorService.acceptFailed, error)
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard let action = CuratorKey.action(key: press.key, modifiers: press.modifiers) else { return .ignored }
        return run(action) ? .handled : .ignored
    }

    /// One curator key's action; false while the name is being edited (the field keeps its keys).
    @discardableResult private func run(_ action: CuratorKey.Action) -> Bool {
        let editor = service.editor
        guard CuratorKey.takes(action, renaming: renaming, hasEditor: editor != nil,
                               hasSuggestions: !(editor?.suggestions.isEmpty ?? true),
                               overlayOpen: session.commandPaletteOpen || session.shortcutsSheetOpen
                                   || session.updateSheetOpen || service.publishResult != nil
                                   || service.idNotice != nil || service.mergeNotice != nil) else { return false }
        switch action {
        case .accept: Self.accept(service)
        case .reject: service.reject()
        case .nextSuggestion: editor?.nextSuggestion()
        case .toggleSuggestion: editor?.toggleFocusedSuggestion()
        case .next: service.moveSelection(by: 1)
        case .previous: service.moveSelection(by: -1)
        }
        return true
    }
}

/// The queue column (screen 29): the heading with the ready count, then a row per draft with its name, the id it
/// would get, its strip and its state dot. Images or a folder dropped here are imported.
struct CuratorQueueView: View {
    /// Audit 2, I55: the queue's rows, in order, and whether a filter line shows.
    struct MotionKey: Equatable {
        let rows: [UUID]
        let filtered: Bool
    }

    static func motionKey(_ service: CuratorService) -> MotionKey {
        MotionKey(rows: service.visibleDrafts.map(\.id), filtered: service.filter != nil)
    }

    typealias M = KMetrics.Curator

    nonisolated static func scrollID(_ id: UUID) -> String { "curator-draft-" + id.uuidString }
    @Bindable var service: CuratorService
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: M.queueRowGap) {
            HStack {
                Text("Queue").textStyle(KType.segmentSelected).foregroundStyle(KColor.textPrimary)
                Spacer(minLength: M.rowInner)
                Text(service.queueTitle).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
            .padding(M.queueHeading)
            // Audit 2, I49: a filter from the dashboard says so, with a way out.
            if let filter = service.filter { filterLine(filter).transition(KMotion.transition) }
            ForEach(service.visibleDrafts) { draft in row(draft).id(Self.scrollID(draft.id)).transition(KMotion.transition) }
        }
        // Audit 2, I55: drafts accepted, rejected or filtered out leave with KMotion, the rest moving up.
        .kAppearMotion(value: CuratorQueueView.motionKey(service))
        .padding(M.queuePadding)
        // Audit 2, I59: the selected draft comes into view (Up and Down).
        .followsSelection({ service.selectedID }, scrollID: { Self.scrollID($0) })
        .frame(width: M.queueWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .kCard(radius: M.queueRadius)
        .overlay {
            if targeted {
                FocusBorder(shape: RoundedRectangle(cornerRadius: M.queueRadius, style: .continuous), keyboardOnly: false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            Task { @MainActor in
                var urls = [URL]()
                for p in providers {
                    if let url = try? await p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? URL { urls.append(url) }
                    else if let data = try? await p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                            let url = URL(dataRepresentation: data, relativeTo: nil) { urls.append(url) }
                }
                await service.importImages(urls)
            }
            return true
        }
        .accessibilityLabel("Intake queue")
    }

    private func filterLine(_ filter: CuratorFilter) -> some View {
        VStack(alignment: .leading, spacing: M.queueRowGap) {
            HStack(spacing: M.rowInner) {
                Text("Tagged \(filter.word)").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button { service.clearFilter() } label: {
                    Icon(.x, size: KMetrics.Button.iconSize).foregroundStyle(KColor.textSecondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(KRowButtonStyle(radius: KMetrics.Space.x4, surface: KColor.bgCardToken))
                .help("Clear filter")
                .accessibilityLabel("Clear filter")
            }
            if service.visibleDrafts.isEmpty {
                Text("No drafts tagged \(filter.word).").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
        }
        .padding(M.queueHeading)
    }

    private func row(_ draft: CuratorDraft) -> some View {
        let selected = draft.id == service.selectedID
        let shape = RoundedRectangle(cornerRadius: M.rowRadius, style: .continuous)
        return Button { service.select(draft.id) } label: {
            HStack(spacing: M.rowInner) {
                VStack(alignment: .leading, spacing: M.rowStack) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(draft.name).textStyle(KType.segmentSelected).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        Spacer(minLength: M.rowInner)
                        Text(service.queueID(of: draft)).textStyle(KType.mono10half).foregroundStyle(KColor.textSecondary)
                    }
                    PaletteStrip(hex: draft.palette.displayed.tones.map { CuratorEditorCard.hex($0.color) },
                                 radius: M.rowStripRadius)
                        .frame(height: M.rowStripHeight)
                }
                Circle().fill(Self.dot(service.state(of: draft))).frame(width: M.dot, height: M.dot)
            }
            .padding(M.rowPadding)
            .background { if selected { shape.fill(KColor.historyRowSelected) } }
            .overlay { if selected { shape.strokeBorder(KColor.historyRowRing, lineWidth: KMetrics.Stroke.hairline) } }
            .contentShape(shape)
        }
        .buttonStyle(KRowButtonStyle(selected: selected, radius: M.rowRadius, surface: KColor.bgCardToken))
        // Audit 2, I60: the draft's menu, the editor's Reject and Mark ready, on that draft.
        .contextMenu {
            Button {
                service.select(draft.id)
                CuratorView.accept(service)
            } label: {
                Label { Text("Mark ready") } icon: { Icon(.check, size: KMetrics.Iterate.menuIcon) }
            }
            .disabled(service.state(of: draft) == .notReady)
            Divider()
            Button(role: .destructive) {
                service.select(draft.id)
                service.reject()
            } label: {
                Label { Text("Reject") } icon: { Icon(.x, size: KMetrics.Iterate.menuIcon) }
            }
        }
        .accessibilityLabel(draft.name)
        .accessibilityValue(Self.stateName(service.state(of: draft)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func dot(_ state: CuratorService.QueueState) -> Color {
        switch state {
        case .ready: KColor.statusOk
        case .warnings: KColor.statusWarn
        case .notReady: KColor.textSecondary
        }
    }

    static func stateName(_ state: CuratorService.QueueState) -> String {
        switch state {
        case .ready: "Ready"
        case .warnings: "Ready with warnings"
        case .notReady: "Not ready"
        }
    }
}

/// Screen 29's inspector, the dashboard (doc 04 9): coverage after this batch for one facet, mood words as bars
/// with the thin one called out, and the near-duplicate card for the selected draft. A coverage row or mood bar
/// filters the queue to drafts with that word.
struct CuratorInspectorView: View {
    typealias M = KMetrics.Curator
    var session: PaletteSession?
    @Bindable var service: CuratorService

    /// B103: "Open kp-0117" shows the library palette in the Library door, selected, so it can be read beside the
    /// draft (doc 04 9: the curator sees both).
    static func openLibraryPalette(_ id: String, in session: PaletteSession) {
        session.pendingLibraryReveal = id
        session.destination = .library
    }

    var body: some View {
        if let d = service.dashboard {
            VStack(alignment: .leading, spacing: M.inspectorGap) {
                VStack(alignment: .leading, spacing: M.inspectorHeadingGap) {
                    Text("Coverage after this batch").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Text(CuratorTagRow(facet: d.focusFacet, chips: [], more: []).title)
                        .textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: M.coverageGap) {
                    ForEach(d.focusRows, id: \.word) { coverage($0) }
                }
                moods(d)
                if let near = d.nearDuplicate { nearCard(near) }
                Spacer(minLength: 0)
                // At the foot, as screen 29 draws: Open shows the library file in the Finder.
                if let near = d.nearDuplicate {
                    HStack(spacing: M.nearButtonGap) {
                        Button("Open \(near.id)") {
                            guard let session else { return }
                            Self.openLibraryPalette(near.id, in: session)
                        }
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .inspector))
                        // B104: the draft joins the library palette it nearly repeats.
                        Button("Merge") {
                            guard let id = service.selectedID else { return }
                            do { try service.merge(id) } catch { service.report(CuratorService.mergeFailed, error) }
                        }
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .inspector))
                    }
                }
            }
        }
    }

    private func active(_ c: CuratorDashboard.Coverage) -> Bool {
        service.filter == CuratorFilter(facet: c.facet, word: c.word)
    }

    private func coverage(_ c: CuratorDashboard.Coverage) -> some View {
        Button { service.toggleFilter(c.facet, c.word) } label: {
            VStack(alignment: .leading, spacing: M.coverageRowGap) {
                HStack {
                    Text(c.title).textStyle(KType.caption)
                        .foregroundStyle(active(c) ? KColor.textPrimary : KColor.textSecondary)
                    Spacer(minLength: 0)
                    Text(c.value).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(KColor.well)
                            .overlay(Capsule().strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
                        let size = CGSize(width: geo.size.width * c.fraction, height: geo.size.height)
                        Capsule().fill(KGradient.glow.linear(in: size)).frame(width: size.width)
                    }
                }
                .frame(height: M.coverageBar)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KRowButtonStyle(radius: M.rowRadius))
        .accessibilityLabel(c.title)
        .accessibilityValue(c.value)
    }

    private func moods(_ d: CuratorDashboard) -> some View {
        VStack(alignment: .leading, spacing: M.moodGap) {
            Text("Mood, palettes per word").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            HStack(spacing: M.moodBarGap) {
                ForEach(d.moodRows, id: \.word) { c in
                    Button { service.toggleFilter(c.facet, c.word) } label: {
                        VStack(spacing: M.moodLabelGap) {
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                UnevenRoundedRectangle(topLeadingRadius: M.moodBarTop, bottomLeadingRadius: M.moodBarBottom,
                                                       bottomTrailingRadius: M.moodBarBottom, topTrailingRadius: M.moodBarTop,
                                                       style: .continuous)
                                    .fill(c.thin ? KColor.statusWarn : KColor.textFaint)
                                    .frame(height: M.moodBarHeight * CGFloat(c.count) / CGFloat(d.moodScale))
                            }
                            .frame(height: M.moodBarHeight)
                            Text(c.word).textStyle(KType.footnote)
                                .foregroundStyle(active(c) ? KColor.textPrimary : KColor.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KRowButtonStyle(radius: M.moodBarTop))
                    .accessibilityLabel(c.word)
                    .accessibilityValue("\(c.count) palettes")
                }
            }
            if let text = d.thinMoodText {
                Text(text).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func nearCard(_ near: CuratorDashboard.NearDuplicate) -> some View {
        VStack(alignment: .leading, spacing: M.nearGap) {
            HStack(spacing: M.nearGap) {
                Icon(.alertTriangle, size: M.nearIcon).foregroundStyle(KColor.statusWarn)
                Text("Near duplicate").textStyle(KType.segmentSelected).foregroundStyle(KColor.textPrimary)
            }
            HStack(spacing: M.nearGap) {
                if let draft = service.selected {
                    PaletteStrip(hex: draft.palette.displayed.tones.map { CuratorEditorCard.hex($0.color) },
                                 radius: M.nearStripRadius)
                        .frame(width: M.nearStripWidth, height: M.nearStripHeight)
                }
                Icon(.arrowRight, size: M.nearArrowIcon).foregroundStyle(KColor.textHint)
                PaletteStrip(hex: near.hex, radius: M.nearStripRadius)
                    .frame(width: M.nearStripWidth, height: M.nearStripHeight)
            }
            Text(near.text).textStyle(KType.captionReason).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(M.nearPadding)
        .kCard(radius: M.nearRadius)
    }
}

/// B86, B110: without a repo library (the folder panel was cancelled, or the checkout cannot be read) the curator
/// and the collections editor show this card, with the way to choose the folder again.
struct CuratorRepoPrompt: View {
    typealias M = KMetrics.Curator
    let service: CuratorService
    var chosen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            Text("No repo folder").textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(service.repoPromptText).textStyle(KType.body).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if service.chooseRepo() { chosen() }
            } label: {
                Icon(.folder, size: KMetrics.Button.iconSize)
                Text("Choose folder")
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .action))
        }
        .padding(M.queuePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(radius: M.queueRadius)
    }
}

/// B97: the curator's Tab and Space, from a window key monitor, so they run before AppKit's key-view loop moves
/// focus on Tab. Only in this window, only with no modifiers, and never while a text field is being typed in.
struct CuratorKeyMonitor: NSViewRepresentable {
    let handler: @MainActor (CuratorKey.Action) -> Bool

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.handler = handler
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) { view.handler = handler }

    /// The action for a key-down: Tab (48) and Space (49) with no modifiers, while no text is being typed.
    static func action(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, typing: Bool) -> CuratorKey.Action? {
        guard !typing, modifiers.intersection([.command, .option, .control, .shift]).isEmpty else { return nil }
        switch keyCode {
        case 48: return .nextSuggestion
        case 49: return .toggleSuggestion
        default: return nil
        }
    }

    final class MonitorView: NSView {
        var handler: (@MainActor (CuratorKey.Action) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      let action = CuratorKeyMonitor.action(keyCode: event.keyCode, modifiers: event.modifierFlags,
                                                            typing: window.firstResponder is NSTextView)
                else { return event }
                return MainActor.assumeIsolated { self.handler?(action) == true } ? nil : event
            }
        }

        override func removeFromSuperview() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            super.removeFromSuperview()
        }
    }
}

/// Audit 2, I87: what the curator has to tell before going on (a batch published, an id changed, a merge), shown
/// until dismissed.
struct CuratorNotice: Hashable, Sendable {
    let title: String
    let message: String
}

extension CuratorService {
    /// The notice to show: the publish result first, then the id change, then the merge.
    var notice: CuratorNotice? {
        if let r = publishResult {
            return CuratorNotice(title: "Publish batch", message: ([r.message] + r.firstProblems).joined(separator: "\n"))
        }
        if let idNotice { return CuratorNotice(title: "Palette id changed", message: idNotice) }
        if let mergeNotice { return CuratorNotice(title: "Merge", message: mergeNotice) }
        return nil
    }

    func dismissNotice() {
        if publishResult != nil { publishResult = nil } else if idNotice != nil { idNotice = nil } else { mergeNotice = nil }
    }
}

/// Audit 2, I87: a curator notice drawn as the app's dialogs are (screen 35's frame: the scrim, a panel, the title
/// and its message, OK as the default button). Esc, Return or a click on the scrim dismisses it.
struct CuratorNoticeDialog: View {
    typealias M = KMetrics.Export
    let notice: CuratorNotice
    let dismiss: () -> Void

    var body: some View {
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture(perform: dismiss)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.dialogGap) {
                Text(notice.title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(notice.message).textStyle(KType.bodyLoose).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                HStack(spacing: M.buttonGap) {
                    Spacer(minLength: 0)
                    Button("Done", action: dismiss)
                        .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                        .keyboardShortcut(.defaultAction)
                }
                .focusEffectDisabled()
            }
            .padding(M.dialogPadding)
            .frame(width: M.folderErrorWidth)
            .kPanel(radius: M.dialogRadius)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(notice.title)
            .accessibilityAddTraits(.isModal)
        }
        .kDialogFocus()
        .onExitCommand(perform: dismiss)
    }
}

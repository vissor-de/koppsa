import AppKit
import KoppsaWallpaper
import SwiftUI

/// The wallpaper editor (screens 73 to 84; 87 at the minimum window): the name, "From <palette>" (the palette menu,
/// 90), Handles (H) and the display's size; the preview with its handles, as large as fits at the main display's
/// aspect, never clipped and never in a scroll; the stops bar where the form has one; the form strip; the action
/// row. The editor takes the single keys of doc 10 5.5 while no text field has focus.
struct WallpaperEditorView: View {
    typealias M = KMetrics.Wallpaper
    let session: PaletteSession
    let model: WallpapersModel
    let editor: WallpaperEditorModel
    @State private var paletteMenuOpen = false
    @State private var outputMenuOpen = false
    @FocusState private var focused: Bool
    @FocusState private var stripFocused: Bool
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The rows above and below the preview that come and go.
    struct EditorRows: Hashable {
        let describe: Bool
        let stopsBar: Bool
        /// Audit 2, I43: the crop legend beside the preview; the preview's frame narrows with it.
        var legend = false
    }

    var body: some View {
        VStack(spacing: M.editorGap) {
            // The header's palette menu (90) stays above Describe it's row (which also sits over the preview).
            header.zIndex(3)
            // K6: Describe it's row under the header (screens 92 and 93).
            if editor.describe.isOpen {
                WallpaperDescribeRow(describe: editor.describe).zIndex(2).transition(KMotion.transition)
            }
            WallpaperPreview(editor: editor) { focused = true }
            if editor.recipe.hasStopsBar {
                WallpaperStopsBar(editor: editor).transition(KMotion.transition)
            }
            formStrip
            actionRow
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Describe it and the stops bar come and go with the inspector's ease (instant with Reduce Motion); the
        // preview's frame moves with them, its render is never animated.
        .animation(KMotion.appear(reduceMotion: reduceMotion),
                   value: EditorRows(describe: editor.describe.isOpen, stopsBar: editor.recipe.hasStopsBar,
                                     legend: editor.output.showCrops && !editor.canvas.others.isEmpty))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat, .up]) { WallpaperEditorKeys.handle($0, editor) }
        .onAppear { focused = true }
        // The palette menu's lists, ready before it opens.
        .task(id: PaletteMenuListsKey(store: services?.storeRevision ?? 0, wallpapers: model.entries.count)) {
            await model.refreshPaletteMenuLists(session: session)
        }
        // K5a: Tab moves the keyboard between the elements, the stops bar and the form strip (doc 10 5.5).
        .onChange(of: editor.keyFocus) { _, f in
            focused = f == .elements
            stripFocused = f == .formStrip
        }
        .onChange(of: focused) { _, f in if f, editor.keyFocus != .elements { editor.keyFocus = .elements } }
        // Audit 2, I3: a change made with an inspector control (a click or a drag) hands the single keys back to the
        // elements, as Iterate's page does; a control's own key run keeps them, and so does an open popover.
        .onChange(of: editor.cursor) {
            if editor.keyFocus == .elements, !WallpaperPopoverCenter.shared.isOpen,
               PageKeys.reclaims(textHasFocus: CommandRouter.textHasFocus) { focused = true }
        }
        .onChange(of: stripFocused) { _, f in if f, editor.keyFocus != .formStrip { editor.keyFocus = .formStrip } }
        // Audit 2, I76: a rename that ended gives the keys back to the elements.
        .onChange(of: model.renameEnded) { if editor.keyFocus == .elements { focused = true } }
        // Esc closes an open popover first (its panel layer is higher), then clears the selection (doc 10 5.5;
        // Audit 2, I71).
        .escapeLayer(.selection, active: !editor.selection.isEmpty) { editor.clearSelection() }
        // Esc during a Flow stroke drops that stroke (K4a).
        .escapeLayer(.gesture, active: editor.stroke != nil) { editor.cancelStroke() }
        // K5: Change palette… in a wallpaper menu opens the palette menu here.
        .onChange(of: model.paletteMenuRequest) { _, _ in openRequestedPaletteMenu() }
        .onAppear { openRequestedPaletteMenu() }
    }

    private func openRequestedPaletteMenu() {
        guard model.paletteMenuRequest == editor.recipe.id else { return }
        model.paletteMenuRequest = nil
        model.openPaletteMenu(session: session) { paletteMenuOpen = true }
    }

    // MARK: Header

    /// At the minimum window (87) the Describe it pill shows only its sparkle.
    var header: some View {
        ViewThatFits(in: .horizontal) {
            header(compact: false)
            header(compact: true)
        }
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: M.headerGap) {
            HStack(spacing: M.headerLeftGap) {
                // K5: a click renames (screen 61's field).
                WallpaperNameField(id: editor.recipe.id, name: editor.recipe.name, style: KType.title1, model: model,
                                   place: .header)
                    .layoutPriority(1)
                fromButton(compact: compact)
                if !editor.describe.isOpen { WallpaperDescribePill(describe: editor.describe, iconOnly: compact) }
            }
            Spacer(minLength: 0)
            HStack(spacing: M.headerRightGap) {
                handles
                WallpaperOutputButton(editor: editor, isOpen: $outputMenuOpen)
            }
            .fixedSize()
        }
    }

    /// Audit 2, I45: compact, the pill is at most `fromCompactMaxWidth` and its name is cut, so a long palette name
    /// never pushes the header past the panel; the full header keeps the pill at its own width.
    private func fromButton(compact: Bool) -> some View {
        Button {
            // The click that just closed it (in the panel's outside-click) does not open it again.
            guard !WallpaperPopoverCenter.shared.isClosingClick() else { return }
            if paletteMenuOpen { paletteMenuOpen = false } else { model.openPaletteMenu(session: session) { paletteMenuOpen = true } }
        } label: {
            HStack(spacing: M.fromGap) {
                PaletteStrip(hex: editor.tones.map(\.hex), radius: M.stripRadius)
                    .frame(width: M.fromStripWidth, height: M.fromStripHeight)
                // Audit 3, D92 (screen 73): 13/400, as Describe it beside it.
                Text(editor.paletteName.isEmpty ? "From frozen colours" : "From \(editor.paletteName)")
                    .textStyle(KType.callout)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Icon(.chevronDown, size: M.fromChevron).foregroundStyle(KColor.textSecondary)
            }
            .foregroundStyle(KColor.textPrimary)
            .padding(.leading, M.fromLeading)
            .padding(.trailing, M.fromTrailing)
            .frame(height: M.fromHeight)
            .background { KGhostFill().clipShape(Capsule().inset(by: 1)) }
            .kGradientStroke(Capsule(), .card)
            .contentShape(Capsule())
        }
        .buttonStyle(KStateButtonStyle())
        .focusEffectDisabled()
        .frame(maxWidth: compact ? M.fromCompactMaxWidth : nil, alignment: .leading)
        .fixedSize(horizontal: !compact, vertical: true)
        .help(compact ? editor.paletteName : "")
        .accessibilityLabel("Palette, \(editor.paletteName)")
        // A6: the menu under the pill, 6 below, right edges aligned, in the popover panel.
        .overlay(alignment: .top) {
            Color.clear.frame(height: 0)
                .wallpaperPanel(isPresented: paletteMenuOpen, spec: WallpaperPaletteMenu.spec, design: .paletteMenu,
                                onClose: { paletteMenuOpen = false }) {
                    WallpaperPaletteMenu(session: session, model: model, mode: .change) { paletteMenuOpen = false }
                }
                .allowsHitTesting(false)
        }
    }

    /// Handles (H): shown or hidden. Forms whose handles come in K4 draw it at 40% with its tooltip.
    private var handles: some View {
        let available = editor.handles != nil
        return Button { editor.handlesVisible.toggle() } label: {
            HStack(spacing: M.handlesGap) {
                Icon(.handStop, size: M.handlesIcon)
                Text("Handles").textStyle(KType.caption)
                Text("H").textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
            }
            // Audit 3, D93 (screen 73): secondary in every state; the state is in the value and the help.
            .foregroundStyle(KColor.textSecondary)
            .padding(.horizontal, M.handlesPaddingX)
            .frame(height: M.handlesHeight)
            .contentShape(Capsule())
        }
        // Audit 2, I57: a pill with no fill of its own steps as a row does.
        .buttonStyle(KRowButtonStyle(radius: M.handlesHeight / 2))
        .focusEffectDisabled()
        .disabled(!available)
        .opacity(available ? 1 : KMetrics.Control.disabledOpacity)
        .help(available ? (editor.handlesVisible ? "Hide handles (H)" : "Show handles (H)")
              : "Handles for this form come in a later build")
        .accessibilityLabel("Handles")
        .accessibilityValue(editor.handlesVisible ? "Shown" : "Hidden")
    }

    // MARK: Form strip

    /// K5a: focusable (Tab after the stops bar): ← → move the cursor, Return switches; the cursor's thumbnail wears
    /// the app's focus ring.
    var formStrip: some View {
        HStack(spacing: M.formGap) {
            ForEach(WallpaperForm.allCases, id: \.self) { form in formButton(form) }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($stripFocused)
        .onKeyPress(phases: .down) { press in
            let shift = press.modifiers.contains(.shift)
            switch press.key {
            case .leftArrow: editor.moveStripCursor(-1); KKeyboardNavigation.shared.began()
            case .rightArrow: editor.moveStripCursor(1); KKeyboardNavigation.shared.began()
            case .return: editor.switchToStripCursor()
            case .tab: editor.tab(shift ? -1 : 1)
            default: return .ignored
            }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Forms")
    }

    private func formButton(_ form: WallpaperForm) -> some View {
        let current = editor.recipe.form == form
        let cursor = stripFocused && (editor.stripCursor ?? editor.recipe.form) == form
        let shape = RoundedRectangle(cornerRadius: M.formRadius, style: .continuous)
        return Button { if !current { editor.switchForm(form) } } label: {
            VStack(spacing: M.formLabelGap) {
                WallpaperStripThumbnail(form: form, editor: editor, radius: M.formRadius)
                    .frame(height: M.formThumbHeight)
                    .overlay { KHoverOutline(shape: shape) }
                    .overlay {
                        if current {
                            shape.inset(by: M.outlineInset(M.formOutlineOffset))
                                .stroke(KColor.textPrimary, lineWidth: M.selectedOutline)
                        }
                    }
                    .overlay {
                        if cursor {
                            FocusBorder(shape: shape.inset(by: -M.focusRingOffset(outside: M.formOutlineOffset)))
                                .allowsHitTesting(false)
                        }
                    }
                Text(form.title)
                    .textStyle(current ? KType.formLabelSelected : KType.formLabel)
                    .foregroundStyle(current ? KColor.textPrimary : KColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .kCardHover()
        .accessibilityLabel(form.title)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    // MARK: Action row

    var actionRow: some View {
        // At the minimum window (screen 87) the labels shorten: "Tones", "Set desktop".
        ViewThatFits(in: .horizontal) {
            actions(short: false)
            actions(short: true)
        }
    }

    /// Audit 3, D91 (screen 73): 44 high, 14 px labels (500, Export 600 with 18 at the sides).
    private func actions(short: Bool) -> some View {
        HStack(spacing: M.actionGroupGap) {
            HStack(spacing: M.actionGap) {
                Button { editor.shuffle() } label: {
                    Icon(.arrowsShuffle, size: M.actionIcon)
                    Text("Shuffle")
                    ButtonShortcut(text: "Space")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .large))
                Button { editor.shuffleTones() } label: {
                    Icon(.arrowsSort, size: M.actionIcon)
                    Text(short ? "Tones" : "Shuffle tones")
                    ButtonShortcut(text: "⇧Space")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .large))
                .accessibilityLabel("Shuffle tones")
            }
            Spacer(minLength: 0)
            HStack(spacing: M.actionGap) {
                // Set as desktop (86): every display; its menu also offers only the display this window is on.
                Menu {
                    Button("All displays") { setDesktop(only: nil) }
                    Button("Only this display") { setDesktop(only: thisDisplay()) }
                } label: {
                    progressIcon(.desktop, .deviceDesktop)
                    Text(short ? "Set desktop" : "Set as desktop")
                } primaryAction: {
                    setDesktop(only: nil)
                }
                .menuStyle(.button)
                .buttonStyle(KButtonStyle(kind: .ghost, size: .large))
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(model.running != nil)
                .accessibilityLabel("Set as desktop")
                Button { export() } label: {
                    progressIcon(.export, .download)
                    Text("Export")
                    ButtonShortcut(text: "⌘E")
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .large, paddingX: M.exportPaddingX))
                .disabled(model.running != nil)
            }
        }
    }

    /// The button's icon, or a spinner once it has run longer than 300 ms (doc 10 5.2).
    @ViewBuilder private func progressIcon(_ kind: WallpaperBusy, _ icon: TablerIcon) -> some View {
        if model.busy == kind {
            ProgressView().controlSize(.small).frame(width: M.actionIcon, height: M.actionIcon)
                .accessibilityLabel(kind == .export ? "Exporting" : "Setting the desktop picture")
        } else {
            Icon(icon, size: M.actionIcon)
        }
    }

    private func present(_ toast: WallpaperToast, _ action: (() -> Void)?) { editor.show(toast, action: action) }

    private func export() {
        let id = editor.recipe.id
        Task { await model.export(id, present: present) }
    }

    private func setDesktop(only: UInt32?) {
        let id = editor.recipe.id
        Task { await model.setDesktop(id, only: only, present: present) }
    }

    /// The display this window is on.
    private func thisDisplay() -> UInt32? {
        session.hostWindow()?.screen.flatMap(WallpaperScreens.displayID)
    }
}

/// The live preview: the main display's aspect, as large as the space allows, rendered off the main thread at its
/// pixel size; the image shown stays until the next is ready.
struct WallpaperPreview: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    var onPress: () -> Void = {}

    var body: some View {
        let canvas = editor.canvas
        let legend = editor.output.showCrops && !canvas.others.isEmpty
        GeometryReader { geo in
            let size = editor.previewSize(room: geo.size)
            let bright = canvas.isPlain ? nil : canvas.viewRect(canvas.target, in: size)
            HStack(spacing: M.legendGap) {
                image(size, bright: bright)
                    .overlay {
                        if !canvas.isPlain { WallpaperCropFrames(editor: editor, canvas: canvas, size: size) }
                    }
                    .overlay {
                        // Handles over the dimmed part work like any other (K5).
                        WallpaperHandlesOverlay(editor: editor, size: size, onPress: onPress)
                    }
                    // K5a: the preview as one element, then each handle for VoiceOver.
                    .overlay {
                        Color.clear
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityLabel(WallpaperAccessibility.previewLabel(editor))
                            .accessibilityAddTraits(.isImage)
                    }
                    .overlay { WallpaperAccessibilityLayer(editor: editor, size: size) }
                    .overlay(alignment: .topLeading) { picker(size) }
                    .overlay(alignment: .bottom) { WallpaperPreviewToast(editor: editor) }
                if legend { WallpaperCropLegend(editor: editor, canvas: canvas) }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                editor.requestPreview(points: size)
                editor.notePreviewRoom(geo.size)
            }
            .onChange(of: size) { _, s in editor.requestPreview(points: s) }
            .onChange(of: geo.size) { _, room in editor.notePreviewRoom(room) }
        }
        .accessibilityElement(children: .contain)
    }

    /// The render of the canvas: whole when it is the output, else dimmed to 32% around the output's crop (91).
    @ViewBuilder private func image(_ size: CGSize, bright: CGRect?) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.previewRadius, style: .continuous)
        let picture = ZStack {
            if let image = editor.preview {
                // Drawn at another size (a first frame at the remembered size): scaled to fit, centred, never
                // stretched, until the exact render replaces it.
                Image(decorative: image, scale: M.renderScale)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                KColor.well
            }
        }
        .frame(width: size.width, height: size.height)
        if let bright {
            ZStack(alignment: .topLeading) {
                picture.clipShape(shape).opacity(M.cropDimOpacity)
                picture.mask(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: M.previewRadius, style: .continuous)
                        .frame(width: bright.width, height: bright.height)
                        .offset(x: bright.minX, y: bright.minY)
                }
            }
            .frame(width: size.width, height: size.height)
            .accessibilityHidden(true)
        } else {
            picture.clipShape(shape).accessibilityHidden(true)
        }
    }

    /// The toast at the preview's bottom centre (86).
    /// The tone picker next to the selected element (screen 84: to its left, 40 above it), or to its right when
    /// there is no room; at the preview's top right for an element without a handle.
    /// In the popover panel, so it is never clipped by the window: it flips to the element's right, or above or
    /// below, when the screen has no room.
    private func picker(_ size: CGSize) -> some View {
        let ctx = editor.handleContext(size)
        let p = editor.tonePicker == .preview
            ? editor.primary.flatMap { e in ctx.flatMap { editor.handles?.position(of: e, $0) } } : nil
        let point = p ?? CGPoint(x: size.width - M.chipInset, y: M.chipInset)
        return Color.clear
            .frame(width: 0, height: 0)
            .wallpaperPanel(isPresented: editor.tonePicker == .preview, spec: Self.pickerSpec(onElement: p != nil), design: .tonePicker,
                            onClose: { editor.closeTonePicker() }) {
                WallpaperTonePickerPanelContent(editor: editor)
            }
            .position(point)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
    }

    /// Screen 84: left of the element by 24, its top 40 above the element; an element without a handle: inside the
    /// preview's top right corner, 8 in.
    static func pickerSpec(onElement: Bool) -> WallpaperPopoverPlacement.Spec {
        onElement
            ? .init(side: .leading, gap: KMetrics.Wallpaper.pickerGapToElement, cross: .top,
                    crossOffset: KMetrics.Wallpaper.pickerOffsetY)
            : .init(side: .leading, gap: 0, cross: .top)
    }

}

/// The editor's single keys (doc 10 5.5), while no text field has focus: Tab and ⇧Tab through the elements (then
/// the stops bar and the form strip), arrows nudge (⇧ 10 pt; a run is one step, ending on key up), Return the tone
/// picker, 1 to 9 assign tones; K5a: Space and ⇧Space shuffle and ⌫ removes here (the Palette menu's items are off
/// in Wallpapers and give up those keys). H comes through View > Show handles.
@MainActor enum WallpaperEditorKeys {
    static func handle(_ press: KeyPress, _ editor: WallpaperEditorModel) -> KeyPress.Result {
        if CommandRouter.textHasFocus { return .ignored }
        let mods = press.modifiers.intersection([.command, .option, .control])
        if press.phase == .up {
            if [.leftArrow, .rightArrow, .upArrow, .downArrow].contains(press.key) { editor.commit() }
            return .ignored
        }
        guard mods.isEmpty else { return .ignored }
        let shift = press.modifiers.contains(.shift)
        let step = shift ? KMetrics.Wallpaper.nudgeLarge : KMetrics.Wallpaper.nudge
        switch press.key {
        case .tab:
            editor.tab(shift ? -1 : 1)
            return .handled
        case .leftArrow, .rightArrow, .upArrow, .downArrow:
            guard !editor.selection.isEmpty, editor.handles != nil else { return .ignored }
            // Tiles never move: the arrows step the selection a tile, ⇧ extends the range (K4a).
            if editor.recipe.tiles != nil {
                let (dx, dy): (Int, Int) = switch press.key {
                case .leftArrow: (-1, 0)
                case .rightArrow: (1, 0)
                case .upArrow: (0, -1)
                default: (0, 1)
                }
                editor.stepTiles(dx: dx, dy: dy, extend: shift)
                return .handled
            }
            let d: (CGFloat, CGFloat) = switch press.key {
            case .leftArrow: (-step, 0)
            case .rightArrow: (step, 0)
            case .upArrow: (0, -step)
            default: (0, step)
            }
            editor.nudge(dx: d.0, dy: d.1)
            return .handled
        default: break
        }
        if press.phase == .down, !editor.selection.isEmpty,
           Shortcuts.command(in: .wallpaper, characters: press.characters, modifiers: []) == .openTonePicker {
            editor.openTonePickerFromKeyboard()
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        let flags = shift ? NSEvent.ModifierFlags.shift : []
        switch Shortcuts.command(in: .wallpaper, characters: press.characters, modifiers: flags) {
        case .shuffleWallpaper?:
            guard editor.formPalette != nil else { return .ignored }
            editor.shuffle()
            return .handled
        case .shuffleWallpaperTones?:
            guard editor.formPalette != nil else { return .ignored }
            editor.shuffleTones()
            return .handled
        case .removeElements?:
            guard editor.canRemoveSelection else { return .ignored }
            editor.removeSelection()
            return .handled
        case .assignTone?:
            guard let d = Int(press.characters), !editor.selection.isEmpty else { return .ignored }
            editor.assignTone(position: d)
            return .handled
        default:
            return .ignored
        }
    }
}

/// The toast at the preview's bottom centre (86), over the preview but not part of it (the render never moves).
/// Audit 2, I42: it fades in and out as the window's toasts do (KMotion; instant with Reduce Motion).
struct WallpaperPreviewToast: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let shown = editor.toast {
                WallpaperToastView(toast: shown.toast,
                                   close: shown.toast.kind == .problem ? { editor.closeToast() } : nil) {
                    editor.closeToast()
                    shown.action?()
                }
                .onHover { editor.hoverToast($0) }
                .padding(.bottom, M.toastBottom)
                .id(shown.id)
                .transition(KMotion.transition)
            }
        }
        .animation(KMotion.appear(reduceMotion: reduceMotion), value: editor.toast?.id)
    }
}

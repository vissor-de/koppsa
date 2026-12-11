import KoppsaStore
import KoppsaWallpaper
import SwiftUI

// K4b: the output's controls (screens 86 and 91): the header's size button and its menu, the inspector's Output
// card, the crops of other sizes over the preview with their legend, and the toast over the preview.

// MARK: Header button (86, 91)

/// The size in the header: the main display's size as plain mono text (86), any other output as a pill with its
/// name and size (91). Either opens the output menu.
struct WallpaperOutputButton: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    @Binding var isOpen: Bool

    /// The pill as the Handles pill beside it: its height, its sides and its type (caption), sized to its content,
    /// so no size up to 8192 × 8192 meets its edge.
    static var height: CGFloat { M.handlesHeight }
    static var paddingX: CGFloat { M.handlesPaddingX }
    static var textStyle: TextStyle { KType.caption }

    /// The pill's width for its text: the text as drawn plus the sides.
    static func width(text: String) -> CGFloat { textStyle.width(text).rounded(.up) + 2 * paddingX }

    private var plain: Bool {
        if case .display = editor.output.target {
            return WallpaperOutputs.screen(editor.output.target, editor.screens)?.isMain ?? true
        }
        return false
    }

    var body: some View {
        let label = editor.outputLabel
        Button {
            guard !WallpaperPopoverCenter.shared.isClosingClick() else { return }
            isOpen.toggle()
        } label: {
            HStack(spacing: M.handlesGap) {
                if !plain {
                    Text(label.name).textStyle(Self.textStyle).foregroundStyle(KColor.textPrimary).lineLimit(1)
                }
                Text(label.detail).textStyle(Self.textStyle).monospacedDigit().foregroundStyle(KColor.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                if !plain {
                    Icon(.chevronDown, size: M.outputChevron).foregroundStyle(KColor.textSecondary)
                }
            }
            .padding(.horizontal, Self.paddingX)
            .frame(height: Self.height)
            .contentShape(Capsule())
        }
        // As the Handles pill: a pill with no fill of its own steps as a row does.
        .buttonStyle(KRowButtonStyle(radius: Self.height / 2))
        .focusEffectDisabled()
        .fixedSize()
        .help("Output size")
        .accessibilityLabel("Output size, \(label.name), \(label.detail)")
        .accessibilityValue(isOpen ? "Open" : "Closed")
        // A6: the menu opens under its button, 6 below, right edges aligned (`WallpaperPopoverPlacement.menu`).
        .wallpaperPanel(isPresented: isOpen, spec: WallpaperPopoverPlacement.menu, design: .outputMenu,
                        onClose: { isOpen = false }) {
            WallpaperOutputMenu(editor: editor) { isOpen = false }
        }
    }
}

// MARK: Output menu (86)

/// This Mac's displays (the main first) and All displays, the common sizes, and Custom size… (16 to 8192 a side;
/// Return applies). A choice is not a history step; it autosaves.
struct WallpaperOutputMenu: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    let close: () -> Void
    @State private var custom = false
    @State private var width = ""
    @State private var height = ""
    @FocusState private var widthFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.menuRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            group("This Mac’s displays")
            ForEach(editor.screens) { s in
                row(s.name, WallpaperDisplay.label(s.pixels), checked: isChosen(s)) { choose(.display(id: s.id)) }
            }
            if editor.screens.isEmpty {
                row("Main display", WallpaperDisplay.label(editor.display), checked: isDisplayTarget) {
                    choose(.mainDisplay)
                }
            }
            let n = max(editor.screens.count, 1)
            row("All displays", "\(n) \(n == 1 ? "image" : "images")", checked: editor.output.target == .allDisplays) {
                choose(.allDisplays)
            }
            divider
            group("Common sizes")
            ForEach(WallpaperPreset.all) { p in
                row(p.name, WallpaperDisplay.label(p.size), checked: editor.output.target == .preset(name: p.id)) {
                    choose(.preset(name: p.id))
                }
            }
            divider
            if custom { customFields } else {
                row("Custom size…", "up to \(WallpaperOutputs.customRange.upperBound)", checked: isCustom) { startCustom() }
            }
        }
        .padding(M.menuPadding)
        .frame(width: M.outputMenuWidth)
        .background(KGradient.wallpaperMenuFill, in: shape)
        .kGradientStroke(shape, .wallpaperMenu)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Output size")
        .escapeLayer(.popover, active: true) {
            if custom { custom = false; return true }
            close()
            return true
        }
    }

    private var isDisplayTarget: Bool { if case .display = editor.output.target { true } else { false } }
    private var isCustom: Bool { if case .custom = editor.output.target { true } else { false } }

    private func isChosen(_ s: WallpaperScreen) -> Bool {
        guard isDisplayTarget else { return false }
        return WallpaperOutputs.screen(editor.output.target, editor.screens)?.id == s.id
    }

    private func choose(_ target: WallpaperTarget) {
        editor.output.target = target
        close()
    }

    private func startCustom() {
        let size = editor.outputSize
        width = "\(size.width)"
        height = "\(size.height)"
        custom = true
        widthFocused = true
    }

    private var customFields: some View {
        let valid = WallpaperOutputs.custom(width: width, height: height) != nil
        return HStack(spacing: M.menuRowGap) {
            Color.clear.frame(width: M.outputRowCheck, height: M.outputRowCheck)
            field("Width", $width).focused($widthFocused)
            Text("×").textStyle(KType.callout).foregroundStyle(KColor.textHint)
            field("Height", $height)
            Spacer(minLength: 0)
            Text("16 to \(WallpaperOutputs.customRange.upperBound)").textStyle(KType.monoKey)
                .foregroundStyle(valid ? KColor.textSecondary : KColor.statusWarn)
        }
        .padding(.horizontal, M.rowPaddingX)
        .frame(height: M.outputRowHeight)
    }

    private func field(_ name: String, _ text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(name).foregroundStyle(KColor.textSecondary))
            .textFieldStyle(.plain)
            .textStyle(KType.mono12)
            .foregroundStyle(KColor.textPrimary)
            .multilineTextAlignment(.center)
            .frame(width: M.outputFieldWidth, height: M.outputRowHeight - 8)
            .background(KColor.well, in: RoundedRectangle(cornerRadius: M.outputRowRadius - 2, style: .continuous))
            .onSubmit(apply)
            .accessibilityLabel("\(name) in pixels")
    }

    private func apply() {
        guard let target = WallpaperOutputs.custom(width: width, height: height) else { return }
        choose(target)
    }

    private func group(_ title: String) -> some View {
        Text(title)
            .textStyle(KType.footnote)
            .foregroundStyle(KColor.textHint)
            .padding(EdgeInsets(top: M.groupTop - 2, leading: M.groupLeading, bottom: M.groupBottom, trailing: M.groupTrailing))
            .accessibilityAddTraits(.isHeader)
    }

    private var divider: some View {
        Rectangle().fill(KColor.wallpaperMenuLine).frame(height: KMetrics.Stroke.hairline)
            .padding(.vertical, M.dividerMarginY)
            .padding(.horizontal, M.dividerMarginX)
            .accessibilityHidden(true)
    }

    private func row(_ name: String, _ detail: String, checked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: M.menuRowGap) {
                Group {
                    if checked { Icon(.check, size: M.outputRowCheck) } else { Color.clear }
                }
                .frame(width: M.outputRowCheck, height: M.outputRowCheck)
                Text(name).textStyle(KType.callout).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Text(detail).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary).lineLimit(1)
            }
            .foregroundStyle(KColor.textPrimary)
            .padding(.horizontal, M.rowPaddingX)
            .frame(height: M.outputRowHeight)
            .contentShape(Rectangle())
        }
        // A4: a plain list row, as the app's other menus (`KMenuRowStyle`).
        .buttonStyle(KMenuRowStyle(selected: checked, radius: M.outputRowRadius))
        .focusEffectDisabled()
        .accessibilityLabel("\(name), \(detail)")
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

// MARK: Inspector's Output card (91)

/// Size, Format (PNG, HEIC, JPEG), Colour (sRGB or Display P3, as the export will write it) and Show crop of other
/// sizes. None of it is a history step; it autosaves.
struct WallpaperOutputCard: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.selectionRadius, style: .continuous)
        VStack(alignment: .leading, spacing: M.outputCardGap) {
            Text("Output").textStyle(KType.caption).foregroundStyle(KColor.textHint).accessibilityAddTraits(.isHeader)
            WallpaperValueRow(label: "Size", value: WallpaperOutputs.sizeLine(editor.output.target, editor.screens,
                                                                             fallback: editor.display))
            HStack(spacing: M.inlineGap) {
                Text("Format").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    .frame(width: M.inlineLabelWidth, alignment: .leading)
                KSegmented("Format", selection: Binding(get: { editor.output.format }, set: { editor.output.format = $0 }),
                           options: WallpaperFormat.allCases.map { (value: $0, title: $0.title) }, size: .tight, fills: true)
            }
            WallpaperValueRow(label: "Colour", value: editor.exportColorSpace.title)
            // Audit 3, D107 (screens 86, 86b, 91): as the Hide tiles row, the switch at the card's right edge.
            HStack {
                Text("Show crop of other sizes").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                // A5: the row's label is the only text; the switch keeps it for VoiceOver.
                KToggle("Show crop of other sizes", isOn: Binding(get: { editor.output.showCrops },
                                                                  set: { editor.output.showCrops = $0 }),
                        showsTitle: false)
            }
        }
        .padding(M.selectionPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KColor.wallpaperSelectionFill, in: shape)
        .overlay { shape.strokeBorder(KColor.wallpaperSelectionStroke, lineWidth: KMetrics.Stroke.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Output")
    }
}

// MARK: Crops (91)

/// Over the preview's canvas: the output's crop outlined, the other displays' crops as dashed frames, and the chip
/// with the output's name and size at the crop's top left.
struct WallpaperCropFrames: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    let canvas: WallpaperCanvas
    let size: CGSize

    var body: some View {
        let target = canvas.viewRect(canvas.target, in: size)
        let label = editor.outputLabel
        ZStack(alignment: .topLeading) {
            Canvas { gc, _ in
                for (i, crop) in canvas.others.enumerated() {
                    let r = canvas.viewRect(crop.rect, in: size).insetBy(dx: M.cropFrameWidth / 2, dy: M.cropFrameWidth / 2)
                    let path = Path(roundedRect: r, cornerRadius: M.cropFrameRadius, style: .continuous)
                    gc.stroke(path, with: .color(KColor.wallpaperCropFrame),
                              style: StrokeStyle(lineWidth: M.cropFrameWidth, dash: M.cropDashes[i % M.cropDashes.count]))
                }
                let outline = target.insetBy(dx: M.cropOutline / 2, dy: M.cropOutline / 2)
                gc.stroke(Path(roundedRect: outline, cornerRadius: M.cropOutlineRadius, style: .continuous),
                          with: .color(KColor.wallpaperHandleRing), lineWidth: M.cropOutline)
            }
            HStack(spacing: M.cropChipGap) {
                // On the image: the chip's own colours in both modes (88), not the window's text.
                Text(label.name).textStyle(KType.footnote).foregroundStyle(KColor.wallpaperHandleRing)
                Text(label.detail).textStyle(KType.monoKey).foregroundStyle(KColor.wallpaperChipValue)
            }
            .padding(.horizontal, M.cropChipPaddingX)
            .frame(height: M.cropChipHeight)
            .background(Capsule().fill(KColor.wallpaperChipFill))
            .overlay(Capsule().strokeBorder(KColor.wallpaperChipStroke, lineWidth: KMetrics.Stroke.hairline))
            .fixedSize()
            .offset(x: target.minX + M.cropChipInsetX, y: target.minY + M.cropChipInsetY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Beside the preview while the crops are shown (91): the output ("exporting"), each other display with its dash
/// and pixel size, and the line under them.
struct WallpaperCropLegend: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    let canvas: WallpaperCanvas

    var body: some View {
        VStack(alignment: .leading, spacing: M.legendRowGap) {
            Text("Crops of other sizes").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: M.legendItemGap) {
                RoundedRectangle(cornerRadius: M.legendSampleRadius, style: .continuous)
                    .strokeBorder(KColor.textPrimary, lineWidth: M.legendSampleRing)
                    .frame(width: M.legendSampleWidth, height: M.legendSampleHeight)
                Text(editor.outputLabel.name).textStyle(KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
                Text("exporting").textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
            }
            // Each row carries its crop (two displays can share a name); nothing is read back by index.
            ForEach(Array(canvas.others.enumerated()), id: \.offset) { i, crop in
                HStack(spacing: M.legendItemGap) {
                    Canvas { gc, s in
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: s.height / 2))
                        p.addLine(to: CGPoint(x: s.width, y: s.height / 2))
                        gc.stroke(p, with: .color(KColor.textPrimary),
                                  style: StrokeStyle(lineWidth: M.legendLine, dash: M.cropDashes[i % M.cropDashes.count]))
                    }
                    .frame(width: M.legendSampleWidth, height: 2)
                    Text(crop.name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(WallpaperDisplay.label(crop.size)).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                }
            }
            // Audit 3, D109 (screen 91): the legend's divider is line #26272a.
            Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline).accessibilityHidden(true)
            Text("Every size is cut from the centre of the same composition, so the phone and the Mac show one picture. "
                 + "Handles outside the crop still shape it.")
                .textStyle(KType.captionLoose).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: M.legendWidth, alignment: .leading)
        .accessibilityElement(children: .contain)
        // Audit 2, I43: it fades in and out beside the preview (the editor's rows key eases the room it takes).
        .transition(KMotion.transition)
    }
}

// MARK: Toast (86)

/// The small ghost pill in a toast (86b's Show in Finder) and in Describe it's applied row (93's Undo): 30 high, 12 at
/// the sides, 12 pt, the card fill and stroke.
struct WallpaperPillButtonStyle: ButtonStyle {
    typealias M = KMetrics.Wallpaper
    /// 95's Change is 28 high.
    var height: CGFloat = KMetrics.Wallpaper.describeUndoHeight

    func makeBody(configuration: Configuration) -> some View {
        // Audit 2, I57: the ghost fill steps on hover and press, through KStateButtonStyle's state.
        KStateButtonBody(pressed: configuration.isPressed, focus: .capsule, label: configuration.label
            .textStyle(KType.caption)
            .foregroundStyle(KColor.textPrimary)
            .padding(.horizontal, M.describeUndoPaddingX)
            .frame(height: height)
            .background { KGhostFill().clipShape(Capsule().inset(by: 1)) }
            .kGradientStroke(Capsule(), .card)
            .contentShape(Capsule()))
    }
}

/// A check (or a warning), the line, the mono detail, and its button: over the preview, and in the window's stack.
struct WallpaperToastView: View {
    typealias M = KMetrics.Wallpaper
    let toast: WallpaperToast
    /// Audit 2, I42 (decided): a toast that stays until closed carries the window error toasts' close button.
    var close: (() -> Void)? = nil
    let action: () -> Void

    init(toast: WallpaperToast, close: (() -> Void)? = nil, action: @escaping () -> Void) {
        self.toast = toast
        self.close = close
        self.action = action
    }

    var body: some View {
        HStack(spacing: M.toastGap) {
            Icon(toast.kind == .done ? .check : .alertTriangle, size: M.toastIcon)
                .foregroundStyle(toast.kind == .done ? KColor.statusOk : KColor.statusWarn)
            Text(toast.title).textStyle(KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(1)
            if let detail = toast.detail {
                Text(detail).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary).lineLimit(1)
            }
            if let button = toast.button {
                Button(button, action: action)
                    .buttonStyle(WallpaperPillButtonStyle())
                    .focusEffectDisabled()
            }
            if let close {
                // MessageToastView's close button.
                Button(action: close) { Icon(.x, size: KMetrics.Button.iconSize).foregroundStyle(KColor.textSecondary) }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Close")
            }
        }
        .padding(.leading, M.toastLeading)
        .padding(.trailing, toast.button == nil && close == nil ? M.toastLeading : M.toastTrailing)
        .frame(height: M.toastHeight)
        .background(Capsule().fill(KColor.wallpaperToastFill))
        .overlay(Capsule().strokeBorder(KColor.wallpaperToastStroke, lineWidth: KMetrics.Stroke.hairline))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

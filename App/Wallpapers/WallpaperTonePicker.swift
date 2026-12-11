import AppKit
import KoppsaColor
import KoppsaWallpaper
import SwiftUI

/// The tone picker (doc 10 3.2; screen 84), two tabs:
/// - Palette: every palette tone with its name and number (the current one ringed; click or 1 to 9 assigns), Mix with
///   a second palette tone and an amount, then Lightness, Chroma, Hue and Opacity shifts that still follow the palette,
///   and Reset to tone.
/// - Custom: a fixed colour that does not follow the palette: a large swatch, OKLCH rulers with the sRGB and Display
///   P3 edges drawn, a colour field with the loupe, Opacity, and Back to palette tone.
/// With several elements selected it sets them all; Custom shows the first one's colour. Every change shows at once;
/// closing it makes the run one undo step. Switching tabs changes nothing.
struct WallpaperTonePicker: View {
    @Environment(\.wallpaperPopoverCap) private var cap
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    private var refs: [ToneRef] { editor.selectedTones }
    private var entries: [ToneTable.Entry] { editor.toneTable?.entries ?? [] }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.pickerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: M.pickerGap) {
            KSegmented("Tone source", selection: Binding(get: { editor.tonePickerTab }, set: { editor.tonePickerTab = $0 }),
                       options: WallpaperToneTab.allCases.map { (value: $0, title: $0.title) }, size: .tight, fills: true)
            // Capped (taller than the screen allows, never on a normal display): the tabs stay, the rest scrolls.
            if cap != nil {
                ScrollView(.vertical) { tabContent }.scrollIndicators(.automatic)
            } else {
                tabContent
            }
        }
        .padding(M.pickerPadding)
        .frame(width: M.pickerWidth)
        .background(KGradient.wallpaperMenuFill, in: shape)
        .kGradientStroke(shape, .wallpaperMenu)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(editor.selection.count > 1 ? "Tone for these elements" : "Tone for this element")
    }

    /// Both tabs, one over the other: the card is the taller one's height whichever is showing, so switching never
    /// resizes the panel; the hidden one is invisible, out of the keyboard and VoiceOver. They cross-fade in place.
    private var tabContent: some View {
        let palette = editor.tonePickerTab == .palette
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: M.pickerGap) {
                header
                self.palette
                WallpaperDivider()
                mix
                WallpaperDivider()
                adjust
            }
            .tabLayer(shown: palette)
            WallpaperCustomColourPane(editor: editor)
                .tabLayer(shown: !palette)
        }
        .animation(KMotion.swap(reduceMotion: reduceMotion), value: palette)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("Tone").textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
            Spacer(minLength: KMetrics.Space.x8)
            Button("Reset to tone") { editor.editPaletteTones(Self.reset) }
                .buttonStyle(.plain)
                .textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
                .disabled(!refs.contains { $0.isAdjusted || $0.isCustom })
        }
    }

    /// Reset to tone: no mix, no shifts, the tone's own chroma and hue, opaque.
    static func reset(_ r: inout ToneRef) {
        r.mix = nil
        r.lightnessShift = 0
        r.chromaScale = 1
        r.hueShift = 0
        r.opacity = 1
        r.custom = nil
    }

    // MARK: Palette row

    /// The tone every selected element is on, when they share one (a custom colour is on none).
    private var current: UUID? {
        guard let first = refs.first?.tone, refs.allSatisfy({ $0.tone == first && !$0.isCustom }) else { return nil }
        return first
    }

    /// Its height is reserved for the largest swatch (a palette of few tones): more tones draw smaller swatches
    /// in the same space, top aligned, so the picker is one height for every palette.
    private var palette: some View {
        ZStack(alignment: .top) {
            Self.swatchTemplate.hidden().accessibilityHidden(true)
            HStack(alignment: .top, spacing: M.pickerSwatchGap) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                    swatch(entry, i)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// One swatch at its largest, with its name and number: the space the row keeps.
    private static var swatchTemplate: some View {
        VStack(spacing: M.pickerSwatchLabelGap) {
            Color.clear.frame(width: M.pickerSwatch, height: M.pickerSwatch)
            Text("Tone").textStyle(KType.footnote).lineLimit(1)
            Text("1").textStyle(KType.mono10)
        }
    }

    private func swatch(_ entry: ToneTable.Entry, _ i: Int) -> some View {
        let on = current == entry.id
        let shape = RoundedRectangle(cornerRadius: M.pickerSwatchRadius, style: .continuous)
        return Button { editor.assignTone(position: i + 1) } label: {
            VStack(spacing: M.pickerSwatchLabelGap) {
                shape.fill(WallpaperToneColour.solid(ResolvedTone(lab: entry.lab)))
                    .overlay { shape.strokeBorder(KColor.wallpaperToneChipStroke, lineWidth: KMetrics.Stroke.hairline) }
                    .overlay {
                        shape.inset(by: -M.pickerRingOffset - M.pickerRing / 2)
                            .stroke(KColor.textPrimary, lineWidth: M.pickerRing)
                            .opacity(on ? 1 : 0)
                    }
                    // The ring moves from swatch to swatch with an ease, not a jump.
                    .animation(KMotion.value(reduceMotion: reduceMotion), value: on)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: M.pickerSwatch)
                Text(WallpaperToneNames.name(of: entry, at: i)).textStyle(KType.footnote)
                    .foregroundStyle(on ? KColor.textPrimary : KColor.textSecondary)
                    .lineLimit(1)
                if i < 9 {
                    Text("\(i + 1)").textStyle(KType.mono10).foregroundStyle(KColor.textTertiary)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        // K5a: name and number, as the keys 1 to 9 pick them.
        .accessibilityLabel(WallpaperAccessibility.swatchLabel(name: WallpaperToneNames.name(of: entry, at: i), index: i))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Mix

    private var mixOn: Bool { refs.contains { $0.mix != nil } }

    /// The second tone, when the selection shares it.
    private var mixTone: UUID? {
        guard let first = refs.first?.mix?.tone, refs.allSatisfy({ $0.mix?.tone == first }) else { return nil }
        return first
    }

    @ViewBuilder private var mix: some View {
        HStack(spacing: M.pickerMixGap) {
            Toggle(isOn: Binding(get: { mixOn }, set: { on in setMix(on) })) { EmptyView() }
                .toggleStyle(KToggleStyle(gap: 0))
                .accessibilityLabel("Mix with a second tone")
            Text("Mix with").textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
            mixMenu.mixControl(enabled: mixOn, reduceMotion: reduceMotion)
            Spacer(minLength: 0)
        }
        // Always there: with Mix off the second tone and the amount are dimmed and do not respond; turning Mix on
        // enables them in place, so nothing moves.
        let amounts = mixOn ? refs.map { $0.mix?.amount ?? 0 } : [Self.mixDefault]
        let name = mixTone.flatMap { id in entries.firstIndex { $0.id == id }.map { WallpaperToneNames.name(of: entries[$0], at: $0) } }
        let same = Set(amounts).count <= 1
        ruler("Mix", 0...1, scale: 100, decimals: 0, suffix: "%", values: amounts,
              text: same ? "\(Int(((amounts.last ?? 0) * 100).rounded()))% \(name ?? "")" : "mixed") { r, v in
            if var m = r.mix { m.amount = v; r.mix = m }
        }
        .mixControl(enabled: mixOn, reduceMotion: reduceMotion)
    }

    private var mixMenu: some View {
        let id = mixTone
        let i = id.flatMap { id in entries.firstIndex { $0.id == id } }
        let shape = Capsule()
        return Menu {
            ForEach(Array(entries.enumerated()), id: \.element.id) { k, entry in
                Button(WallpaperToneNames.name(of: entry, at: k)) {
                    editor.editPaletteTones { r in
                        r.mix = ToneRef.Mix(tone: entry.id, lightness: entry.lab.L, amount: r.mix?.amount ?? Self.mixDefault)
                    }
                }
            }
        } label: {
            HStack(spacing: M.pickerMenuGap) {
                RoundedRectangle(cornerRadius: M.pickerMenuSwatchRadius, style: .continuous)
                    .fill(i.map { WallpaperToneColour.solid(ResolvedTone(lab: entries[$0].lab)) } ?? KColor.well)
                    .frame(width: M.pickerMenuSwatch, height: M.pickerMenuSwatch)
                Text(i.map { WallpaperToneNames.name(of: entries[$0], at: $0) } ?? (mixOn ? "mixed" : "Tone"))
                    .textStyle(KType.caption)
                    .foregroundStyle(KColor.textPrimary)
                Icon(.chevronDown, size: M.pickerMenuChevron).foregroundStyle(KColor.textSecondary)
            }
            .padding(.leading, M.pickerMenuLeading)
            .padding(.trailing, M.pickerMenuTrailing)
            .frame(height: M.pickerMenuHeight)
            .background(KColor.well, in: shape)
            .overlay { shape.strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline) }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Second tone")
    }

    /// A new mix starts half way to the next tone in the palette.
    static let mixDefault = 0.5

    private func setMix(_ on: Bool) {
        let entries = entries
        editor.editPaletteTones { r in
            if on {
                guard r.mix == nil, !entries.isEmpty else { return }
                let i = entries.firstIndex { $0.id == r.tone } ?? 0
                let next = entries[(i + 1) % entries.count]
                r.mix = ToneRef.Mix(tone: next.id, lightness: next.lab.L, amount: Self.mixDefault)
            } else {
                r.mix = nil
            }
        }
    }

    // MARK: Adjust

    @ViewBuilder private var adjust: some View {
        ruler("Lightness", WallpaperRange.lightnessShift, signed: true, values: refs.map(\.lightnessShift),
              edges: edgesFor { $0.lightnessShift = $1 }) { r, v in r.lightnessShift = v }
        ruler("Chroma", WallpaperRange.chromaScale, scale: 100, decimals: 0, suffix: "%",
              values: refs.map(\.chromaScale), edges: edgesFor { $0.chromaScale = $1 }) { r, v in r.chromaScale = v }
        let hue = canShiftHue
        ruler("Hue", WallpaperRange.hueShift, decimals: 0, suffix: "°", signed: true, values: refs.map(\.hueShift),
              edges: hue ? edgesFor { $0.hueShift = $1 } : nil) { r, v in r.hueShift = v }
            .disabled(!hue)
        // Its line is always kept: empty when the tone has a hue, so the rows below never move.
        Text(Self.neutralHint).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(hue ? 0 : 1)
            .accessibilityHidden(hue)
            .animation(KMotion.value(reduceMotion: reduceMotion), value: hue)
        ruler("Opacity", WallpaperRange.unit, scale: 100, decimals: 0, suffix: "%", values: refs.map(\.opacity)) { r, v in
            r.opacity = v
        }
    }

    static let neutralHint = "This tone has almost no hue; use Custom"

    /// A Hue shift needs a tone (with its mix) of chroma 0.02 or more; for several, any one of them.
    private var canShiftHue: Bool {
        guard let table = editor.toneTable else { return false }
        return refs.contains { !$0.isCustom && table.canShiftHue($0) }
    }

    /// The gamut edges along a shift's range, for the first selected slot as a palette slot.
    private func edgesFor(_ set: @escaping (inout ToneRef, Double) -> Void) -> (ClosedRange<Double>) -> [KGamutEdge] {
        { range in
            guard let table = editor.toneTable, var ref = refs.first else { return [] }
            if ref.isCustom { ref.custom = nil }
            return KGamutEdge.edges { f in
                var r = ref
                set(&r, range.lowerBound + f * (range.upperBound - range.lowerBound))
                return table.unmapped(r)
            }
        }
    }

    /// A ruler over the selection's tone slots, live (the picker's close is the step).
    private func ruler(_ name: String, _ range: ClosedRange<Double>, scale: Double = 1, decimals: Int = 2,
                       suffix: String = "", signed: Bool = false, values: [Double], text: String? = nil,
                       edges: ((ClosedRange<Double>) -> [KGamutEdge])? = nil,
                       set: @escaping (inout ToneRef, Double) -> Void) -> some View {
        let shown = (range.lowerBound * scale)...(range.upperBound * scale)
        let spec = KDialSpec(name: name, range: shown, zero: signed ? 0 : shown.lowerBound,
                             step: KDialSpec.defaultStep(shown),
                             format: KValueFormat(decimals: decimals, signed: signed, suffix: suffix))
        let editor = editor
        return KCompactRuler(spec, value: Binding(get: { (values.first ?? range.lowerBound) * scale },
                                                  set: { v in
                                                      let value = min(max(v / scale, range.lowerBound), range.upperBound)
                                                      editor.editPaletteTones { set(&$0, value) }
                                                  }),
                             valueText: text ?? (Set(values).count > 1 ? "mixed" : nil),
                             edges: edges?(range) ?? [])
    }
}

/// The Custom tab (doc 10 3.2): the colour as a large swatch, OKLCH rulers (Iterate's fine-edit ruler) with the
/// sRGB and Display P3 edges, the colour field and the loupe, Opacity, and Back to palette tone.
struct WallpaperCustomColourPane: View {
    typealias M = KMetrics.Wallpaper
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let editor: WallpaperEditorModel
    @State private var text = ""
    @State private var invalid = false

    var body: some View {
        let c = editor.customColour ?? OKLCH(L: 0.5, C: 0, h: 0)
        VStack(alignment: .leading, spacing: M.pickerGap) {
            swatch(c)
            rulers(c)
            field(c)
            WallpaperDivider()
            opacity
            Button { editor.backToPaletteTone() } label: {
                HStack(spacing: M.pickerMenuGap) {
                    Icon(.arrowBackUp, size: M.pickerMenuChevron)
                    Text("Back to palette tone").textStyle(KType.caption)
                }
                .foregroundStyle(KColor.textSecondary)
            }
            .buttonStyle(.plain)
            .disabled(!editor.selectedTones.contains(where: \.isCustom))
        }
    }

    private func swatch(_ c: OKLCH) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.pickerSwatchRadius, style: .continuous)
        return shape.fill(WallpaperToneColour.solid(ResolvedTone(lab: c.mapped(to: .sRGB).lab, alpha: editor.customOpacity)))
            .overlay { shape.strokeBorder(KColor.wallpaperToneChipStroke, lineWidth: KMetrics.Stroke.hairline) }
            .frame(height: M.customSwatchHeight)
            // The colour eases to its new value.
            .animation(KMotion.value(reduceMotion: reduceMotion), value: c)
            .accessibilityElement()
            .accessibilityLabel(WallpaperAccessibility.customColour(c))
    }

    private static func stops(_ make: (Double) -> OKLCH, _ n: Int) -> Gradient {
        Gradient(colors: (0..<n).map { KTrackGradient.colour(make(Double($0) / Double(n - 1)).mapped(to: .sRGB)) })
    }

    private static func spec(_ name: String, _ range: ClosedRange<Double>, _ decimals: Int, _ suffix: String = "") -> KDialSpec {
        KDialSpec(name: name, range: range, zero: range.lowerBound, step: KDialSpec.defaultStep(range),
                  format: KValueFormat(decimals: decimals, suffix: suffix))
    }

    @ViewBuilder private func rulers(_ c: OKLCH) -> some View {
        let maxC = WallpaperRange.customChroma.upperBound
        let editor = editor
        KRuler(Self.spec("L", 0...1, 3), value: Binding(get: { c.L }, set: { v in editor.editCustom { $0.L = v } }),
               bar: Self.stops({ OKLCH(L: $0, C: c.C, h: c.h) }, 9),
               edges: KGamutEdge.edges { OKLCH(L: $0, C: c.C, h: c.h) })
        KRuler(Self.spec("C", 0...maxC, 3), value: Binding(get: { c.C }, set: { v in editor.editCustom { $0.C = v } }),
               bar: Self.stops({ OKLCH(L: c.L, C: $0 * maxC, h: c.h) }, 9),
               edges: KGamutEdge.edges { OKLCH(L: c.L, C: $0 * maxC, h: c.h) })
        KRuler(Self.spec("H", 0...360, 0, "°"), value: Binding(get: { c.h }, set: { v in editor.editCustom { $0.h = v } }),
               bar: Self.stops({ OKLCH(L: c.L, C: c.C, h: $0 * 360) }, 13),
               edges: KGamutEdge.edges { OKLCH(L: c.L, C: c.C, h: $0 * 360) })
    }

    private func field(_ c: OKLCH) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.customFieldRadius, style: .continuous)
        return HStack(spacing: M.pickerMenuGap) {
            TextField("", text: $text, prompt: Text(WallpaperToneColour.hex(ResolvedTone(lab: c.mapped(to: .sRGB).lab)))
                .foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.mono12)
                .foregroundStyle(KColor.textPrimary)
                .padding(.horizontal, M.customFieldPaddingX)
                .frame(height: M.pickerMenuHeight)
                .background(KColor.well, in: shape)
                .overlay { shape.strokeBorder(invalid ? KColor.dangerText : KColor.swatchStroke,
                                              lineWidth: KMetrics.Stroke.hairline) }
                .onChange(of: text) { _, _ in invalid = false }
                .onSubmit(submit)
                .accessibilityLabel("Colour: hex, rgb, hsl or oklch")
                .accessibilityValue(invalid ? "Not a colour" : "")
            Button {
                Task { @MainActor in
                    guard let picked = await ImageDoorModel.sample() else { return }
                    editor.editCustom { $0 = picked }
                }
            } label: {
                Icon(.colorPicker, size: M.customLoupeIcon).foregroundStyle(KColor.textSecondary)
                    .frame(width: M.pickerMenuHeight, height: M.pickerMenuHeight)
                    .background(KColor.well, in: shape)
                    .overlay { shape.strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline) }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityLabel("Pick a colour from the screen")
            .help("Pick a colour from the screen")
        }
    }

    private func submit() {
        if editor.setCustom(text: text) {
            text = ""
            invalid = false
        } else {
            invalid = true
        }
    }

    private var opacity: some View {
        let spec = KDialSpec(name: "Opacity", range: 0...100, zero: 0, step: KDialSpec.defaultStep(0...100),
                             format: KValueFormat(decimals: 0, suffix: "%"))
        let editor = editor
        return KCompactRuler(spec, value: Binding(get: { editor.customOpacity * 100 },
                                                  set: { editor.setCustomOpacity($0 / 100) }))
    }
}

/// The picker in its popover panel (key while open): 1 to 9 assign the palette's tones, Return closes it (the run
/// is one undo step), Tab moves through its controls and the arrows step a focused slider. A click outside or Esc
/// closes it through the panel.
struct WallpaperTonePickerPanelContent: View {
    let editor: WallpaperEditorModel
    @Environment(\.wallpaperPopoverCap) private var cap
    @FocusState private var focused: Bool

    var body: some View {
        WallpaperTonePicker(editor: editor)
            .fixedSize(horizontal: true, vertical: cap == nil)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            // Focused from its first frame, not a pass after it.
            .defaultFocus($focused, true)
            .onKeyPress(phases: .down) { press in
                // Typing in the Custom tab's colour field: its keys are text, not tones.
                if NSApp.keyWindow?.firstResponder is NSTextView { return .ignored }
                return Self.key(press.key, characters: press.characters, modifiers: press.modifiers, editor)
            }
    }

    /// The picker's own keys.
    static func key(_ key: KeyEquivalent, characters: String, modifiers: EventModifiers,
                    _ editor: WallpaperEditorModel) -> KeyPress.Result {
        if key == .return {
            editor.closeTonePicker()
            return .handled
        }
        guard modifiers.isDisjoint(with: [.command, .control, .option]), let d = Int(characters), (1...9).contains(d)
        else { return .ignored }
        editor.assignTone(position: d)
        return .handled
    }
}

private extension View {
    /// One of the picker's two tabs in the shared space: shown, or invisible and out of the keyboard and VoiceOver.
    func tabLayer(shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .disabled(!shown)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
    }

    /// Mix's second tone and amount: dimmed in the app's disabled style and inert while Mix is off.
    func mixControl(enabled: Bool, reduceMotion: Bool) -> some View {
        disabled(!enabled)
            .opacity(KMetrics.Control.opacity(enabled: enabled))
            .animation(KMotion.value(reduceMotion: reduceMotion), value: enabled)
    }
}

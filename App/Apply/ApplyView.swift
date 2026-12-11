import AppKit
import KoppsaColor
import KoppsaEngine
import SwiftUI

/// Apply (screens 17 and 62): Light/Dark and Page/App, Role shuffle, the preview, and the role bar. With role
/// shuffle open, screen 18's grid takes the main area. D switches light and dark, ⇧R shuffles the roles, esc closes
/// the grid.
struct ApplyView: View {
    typealias M = KMetrics.Apply
    @Bindable var session: PaletteSession
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if let grid = session.roleShuffleModel {
                RoleShuffleView(session: session, model: grid)
            } else if let colours = session.applyColours {
                VStack(alignment: .leading, spacing: M.gap) {
                    header
                    ScaledPreview(kind: "\(session.applyPreview.rawValue)\(session.applyCompact ? "-compact" : "")") {
                        switch session.applyPreview {
                        case .page: PagePreview(colours: colours)
                        case .app: AppPreview(colours: colours, compact: session.applyCompact)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: M.previewRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: M.previewRadius, style: .continuous)
                            .strokeBorder(KColor.applyPreviewRing, lineWidth: KMetrics.Stroke.hairline)
                    }
                    RoleBar(session: session)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { session.roleBarHeight = $0 }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { key($0) }
        .onAppear { focused = true }
        // E4: after a change made outside the page (a role menu, the inspector's Density, the header segments),
        // ⇧R and D come back to Apply unless a text field is being typed in, as on Iterate (D36).
        .onChange(of: session.changeCount) { reclaim() }
        .onChange(of: session.applyDark) { reclaim() }
        .onChange(of: session.applyPreview) { reclaim() }
        .onChange(of: session.applyCompact) { reclaim() }
        .onChange(of: session.roleShuffleOpen) { reclaim() }
    }

    private func reclaim() { if PageKeys.reclaims(textHasFocus: CommandRouter.textHasFocus) { focused = true } }

    private var header: some View {
        HStack {
            HStack(spacing: M.headerGap) {
                KSegmented("Preview mode", selection: $session.applyDark,
                           options: [(false, "Light"), (true, "Dark")], size: .compact)
                    .fixedSize()
                KSegmented("Preview", selection: $session.applyPreview,
                           options: ApplyPreviewKind.allCases.map { ($0, $0.title) }, size: .compact)
                    .fixedSize()
            }
            Spacer(minLength: KMetrics.Space.x8)
            RoleShuffleButton(title: "Role shuffle") { session.roleShuffle() }
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        // Esc is the window's (EscapeRouter).
        // Audit 2, I62 (decided): in the role shuffle grid the arrows choose a card and Return applies it.
        if session.roleShuffleOpen, press.modifiers.isEmpty {
            let columns = KMetrics.Apply.gridColumns
            switch press.key {
            case .leftArrow: session.moveRoleSelection(by: -1); return .handled
            case .rightArrow: session.moveRoleSelection(by: 1); return .handled
            case .upArrow: session.moveRoleSelection(by: -columns); return .handled
            case .downArrow: session.moveRoleSelection(by: columns); return .handled
            case .return: session.pickSelectedRoleOption(); return .handled
            default: break
            }
        }
        var mods = NSEvent.ModifierFlags()
        if press.modifiers.contains(.shift) { mods.insert(.shift) }
        if press.modifiers.contains(.option) { mods.insert(.option) }
        if press.modifiers.contains(.command) { mods.insert(.command) }
        if press.modifiers.contains(.control) { mods.insert(.control) }
        guard let action = ApplyKey.action(characters: press.characters, modifiers: mods),
              !Shortcuts.isMenuBound(ApplyKey.command(action)) else { return .ignored }
        session.perform(action)
        return .handled
    }
}

/// A page's single keys (Iterate, Apply, Systemize) live on the page, which takes focus on appear. When focus moves
/// to a control outside it, the page takes it back after the next change, unless a text field is being edited.
@MainActor enum PageKeys {
    /// Audit 2, I4: not after a control's own key run either (the control keeps the arrows).
    static func reclaims(textHasFocus: Bool, controlHasKeys: Bool = KControlKeys.shared.controlHasKeys) -> Bool {
        !textHasFocus && !controlHasKeys
    }
}

/// "Role shuffle" and "Shuffle again" with ⇧R: the glow button, 34 high.
struct RoleShuffleButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(.arrowsShuffle, size: KMetrics.Apply.shuffleIcon)
            Text(title)
            ButtonShortcut(text: "⇧R")
        }
        .buttonStyle(KButtonStyle(kind: .glow, size: .action))
        .focusEffectDisabled()
    }
}

// MARK: Role bar (screen 17)

/// The five roles with the tone each holds; each opens a menu of the palette's tones.
struct RoleBar: View {
    typealias M = KMetrics.Apply
    let session: PaletteSession
    /// Audit 2, I16: the role a drag is over, ringed.
    @State private var dropTarget: Role?
    /// Audit 2, I16 (decided): each card's view, where its menu opens.
    @State private var anchors = RoleMenuAnchors()

    var body: some View {
        HStack(spacing: M.roleGap) {
            ForEach(session.roleBar) { item in
                // Audit 2, I16 (decided): the card is a button that opens its menu on mouse-up, so a drag can start
                // anywhere on it and a plain click still opens the menu.
                Button {
                    openMenu(item.role)
                } label: {
                    card(item)
                }
                .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.roleRadius)))
                .background(RoleMenuAnchor(role: item.role, anchors: anchors))
                .fixedSize(horizontal: false, vertical: true)
                // Doc 06 4.7: drag a swatch onto a role to change it (E8). A card drags its tone.
                .draggable(session.roleDragText(item.role))
                .dropDestination(for: String.self) { texts, _ in
                    guard let text = texts.first else { return false }
                    return session.dropOnRole(item.role, text: text)
                } isTargeted: { over in
                    dropTarget = RoleDropTarget.after(dropTarget, role: item.role, isTargeted: over)
                }
                .overlay {
                    if dropTarget == item.role {
                        FocusBorder(shape: RoundedRectangle(cornerRadius: M.roleRadius, style: .continuous),
                                    keyboardOnly: false)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityLabel("\(item.title), \(item.toneName)\(item.marker.map { ", \($0)" } ?? "")")
            }
        }
    }

    private func openMenu(_ role: Role) {
        guard let view = anchors.views[role] else { return }
        // A6: under the card, 6 below, right edges aligned, as every menu.
        KMenuPopUp.show(RoleMenu.make(session: session, role: role), under: view)
    }

    private func card(_ item: RoleBarItem) -> some View {
        HStack(spacing: M.roleInner) {
            RoundedRectangle(cornerRadius: M.roleSwatchRadius, style: .continuous)
                .fill(KTrackGradient.colour(item.colour))
                .overlay {
                    RoundedRectangle(cornerRadius: M.roleSwatchRadius, style: .continuous)
                        .strokeBorder(KColor.applySwatchRing, lineWidth: KMetrics.Stroke.hairline)
                }
                .frame(width: M.roleSwatch, height: M.roleSwatch)
            VStack(alignment: .leading, spacing: M.roleTextGap) {
                HStack(spacing: KMetrics.Space.x4) {
                    Text(item.title).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                    // Doc 06 4.7's states (E9): a small warning mark, its sentence on hover.
                    if let marker = item.marker {
                        Icon(.alertTriangle, size: M.roleChevron).foregroundStyle(KColor.statusWarn)
                            .help(marker)
                    }
                }
                Text(item.toneName).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            Icon(.chevronDown, size: M.roleChevron).foregroundStyle(KColor.textHint)
        }
        .padding(M.rolePadding)
        .frame(maxWidth: .infinity)
        .kCard(radius: M.roleRadius)
        .help(item.help)
        .kRingHover(RoundedRectangle(cornerRadius: M.roleRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: M.roleRadius, style: .continuous))
    }

    /// A round swatch for a native menu item.
    static func swatch(_ c: OKLCH) -> NSImage {
        let s = KMetrics.Apply.menuSwatch
        let e = c.mapped(to: .sRGB).encoded(in: .sRGB)
        let colour = NSColor(srgbRed: min(max(e.r, 0), 1), green: min(max(e.g, 0), 1), blue: min(max(e.b, 0), 1),
                             alpha: 1)
        return NSImage(size: NSSize(width: s, height: s), flipped: false) { rect in
            colour.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }
}

// MARK: Role shuffle (screen 18)

/// Title, Keep text readable and Shuffle again, then the six mappings as page thumbnails.
struct RoleShuffleView: View {
    typealias M = KMetrics.Apply
    static let keepReadable = "Keep text readable, always on"
    let session: PaletteSession
    let model: RoleShuffleModel
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            HStack {
                HStack(alignment: .firstTextBaseline, spacing: M.shuffleTitleGap) {
                    Text(model.title).textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(model.subtitle).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                }
                Spacer(minLength: KMetrics.Space.x8)
                HStack(spacing: M.headerGap) {
                    // The engine always keeps text at 4.5:1 or better (doc 02 10.2), so this is drawn on and stays on.
                    Button {} label: {
                        Icon(.check, size: KMetrics.Button.iconSize)
                        Text("Keep text readable")
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                    .allowsHitTesting(false)
                    // Audit 4, A34: drawn as the button, but a label to the keys and VoiceOver: no Tab stop, no
                    // button trait, and it says it is always on.
                    .focusable(false)
                    .accessibilityRepresentation { Text(RoleShuffleView.keepReadable) }
                    RoleShuffleButton(title: "Shuffle again") { session.roleShuffle() }
                }
            }
            // Audit 2, I15: the header is not "outside the cards": a click on its title or on the drawn Keep text
            // readable does nothing, instead of reaching the close below.
            .contentShape(Rectangle())
            .onTapGesture {}
            // Rows of three, the thumbnails 262 high as drawn, shorter when the window is (F1): the spacer below
            // only takes what the rows leave.
            VStack(spacing: M.gridGap) {
                ForEach(Array(stride(from: 0, to: model.options.count, by: M.gridColumns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: M.gridGap) {
                        ForEach(model.options[start..<min(start + M.gridColumns, model.options.count)]) { option($0) }
                        ForEach(0..<max(0, start + M.gridColumns - model.options.count), id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                        }
                    }
                }
            }
            Spacer(minLength: 0).layoutPriority(-1)
        }
        // A click outside the cards closes the grid with no change (E23).
        .contentShape(Rectangle())
        .onTapGesture { session.closeRoleShuffle() }
        .focusEffectDisabled()
    }

    /// Audit 4, A23: "Current, text 7.1, passes, accent 2.6, fails".
    static func spoken(_ o: RoleShuffleModel.Option) -> String {
        "\(o.label), text \(ContrastVerdict.spoken(o.text, passes: !o.textLow)), "
            + "accent \(ContrastVerdict.spoken(o.accent, passes: !o.accentLow))"
    }

    private func option(_ o: RoleShuffleModel.Option) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.optionRadius, style: .continuous)
        return Button {
            session.pickRoleOption(o.index)
        } label: {
            VStack(alignment: .leading, spacing: M.optionInner) {
                GeometryReader { geo in
                    // Drawn for this card's size and the display's scale (cover at full height, whole when
                    // shorter) and shown one to one: never a bitmap scaled up.
                    if let image = session.roleThumbnail(o.map, size: geo.size, scale: displayScale) {
                        Image(nsImage: image)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 0, maxHeight: M.thumbnailHeight)
                .clipShape(RoundedRectangle(cornerRadius: M.thumbnailRadius, style: .continuous))
                HStack {
                    VStack(alignment: .leading, spacing: M.optionLabelGap) {
                        Text(o.label).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        HStack(spacing: M.optionFigureGap) {
                            figure("text", o.text, low: o.textLow)
                            figure("accent", o.accent, low: o.accentLow)
                        }
                    }
                    Spacer(minLength: KMetrics.Space.x8)
                    HStack(spacing: M.optionSwatchGap) {
                        ForEach(Array(o.swatches.enumerated()), id: \.offset) { _, c in
                            Circle().fill(KTrackGradient.colour(c))
                                .overlay(Circle().stroke(KColor.seedSwatchRing, lineWidth: KMetrics.Stroke.hairline))
                                .frame(width: M.optionSwatch, height: M.optionSwatch)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .padding(M.optionLabelPadding)
            }
            .padding(M.optionPadding)
            .kCard(radius: M.optionRadius)
            // Audit 2, I62: the outline marks the chosen card (Current when the grid opens), as on Topic.
            .overlay {
                if o.index == session.roleShuffleSelected {
                    shape.strokeBorder(KColor.proposalSelected, lineWidth: M.optionOutline)
                }
            }
            .kRingHover(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        // Audit 4, A23: a low figure is said, not only coloured.
        .accessibilityLabel(Self.spoken(o))
        .accessibilityAddTraits(o.index == session.roleShuffleSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func figure(_ name: String, _ value: String, low: Bool) -> some View {
        HStack(spacing: KMetrics.Space.x4) {
            Text(name).foregroundStyle(KColor.textSecondary)
            HStack(spacing: KMetrics.Contrast.failGap) {
                if low { FailMark() }
                Text(value).foregroundStyle(low ? KColor.statusWarn : KColor.textPrimary)
            }
        }
        .textStyle(KType.monoKey)
    }
}

// MARK: Inspector (screens 17 and 62)

/// The contrast of every text pair in the preview, a hint, Density (App), and the way to Systemize.
struct ApplyInspectorView: View {
    typealias M = KMetrics.Apply
    let session: PaletteSession
    let model: ApplyContrastModel

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            VStack(alignment: .leading, spacing: KMetrics.Inspector.titleGap) {
                Text(model.subtitle).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                Text(model.title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                ForEach(model.pairs) { pair in
                    HStack(spacing: M.pairGap) {
                        Text("Aa").textStyle(KType.chip)
                            .foregroundStyle(KTrackGradient.colour(pair.ink))
                            .frame(width: M.chipWidth, height: M.chipHeight)
                            .background(RoundedRectangle(cornerRadius: M.chipRadius, style: .continuous)
                                .fill(KTrackGradient.colour(pair.fill)))
                            .accessibilityHidden(true)
                        Text(pair.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(pair.ratio).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                        Text(pair.grade.title).textStyle(KType.footnote)
                            .foregroundStyle(pair.grade == .aa ? KColor.statusOkText : KColor.statusWarn)
                            .frame(width: M.gradeWidth, alignment: .trailing)
                    }
                    .frame(height: M.pairRow)
                    .accessibilityElement(children: .combine)
                }
            }
            Text(model.hint).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(M.hintPadding)
                .kCard(radius: M.hintRadius)
            if session.applyPreview == .app {
                VStack(alignment: .leading, spacing: M.densityGap) {
                    Text("Density").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    // Screen 62 draws Comfortable; Compact tightens the App preview's rows (E17).
                    KSegmented("Density", selection: Binding(get: { session.applyCompact },
                                                             set: { session.applyCompact = $0 }),
                               options: [(false, "Comfortable"), (true, "Compact")], size: .compact)
                        .fixedSize()
                }
            }
            Spacer(minLength: 0)
            // 280 wide, 40 high, 13 px label, centred (screen 17).
            Button { session.openSystemizeFromApply() } label: {
                HStack(spacing: KMetrics.Button.gap) {
                    Icon(.arrowRight, size: KMetrics.Button.iconSize)
                    Text(model.action)
                }
                .frame(width: M.actionWidth - 2 * KMetrics.Button.paddingX)
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
            .focusEffectDisabled()
        }
    }
}

/// Audit 2, I16: which role card a drag is over. A role's "not over" never clears another role's ring (the drag can
/// enter the next card before it leaves the last).
enum RoleDropTarget {
    static func after(_ current: Role?, role: Role, isTargeted: Bool) -> Role? {
        isTargeted ? role : (current == role ? nil : current)
    }
}

/// Audit 2, I16 (decided): a role's menu as an AppKit menu, opened by the card's click: the palette's tones (a
/// swatch each, the role's own ticked, a highlight too close in hue to the accent off), then Reset roles.
@MainActor enum RoleMenu {
    static func make(session: PaletteSession, role: Role) -> NSMenu {
        let menu = NSMenu(title: role.rawValue)
        menu.autoenablesItems = false
        for choice in session.roleChoices(for: role) {
            let item = item(choice.name) { session.setRole(role, to: choice.toneID) }
            item.image = RoleBar.swatch(choice.colour)
            item.state = choice.selected ? .on : .off
            item.isEnabled = choice.enabled
            menu.addItem(item)
        }
        // Doc 06 4.7's Reset roles (E10): back to the palette's own roles; off, it says why.
        menu.addItem(.separator())
        let reset = item("Reset roles") { session.resetRoles() }
        reset.isEnabled = session.resetRolesUnavailableReason == nil
        reset.toolTip = session.resetRolesUnavailableReason ?? "Back to the roles the palette gives itself"
        menu.addItem(reset)
        return menu
    }

    private static func item(_ title: String, run: @escaping () -> Void) -> NSMenuItem {
        let target = WallpaperCardMenu.Target(run)
        let item = NSMenuItem(title: title, action: #selector(WallpaperCardMenu.Target.fire), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        return item
    }
}

/// The role cards' views, by role.
@MainActor final class RoleMenuAnchors {
    var views: [Role: NSView] = [:]
}

/// Records a role card's view for its menu.
struct RoleMenuAnchor: NSViewRepresentable {
    let role: Role
    let anchors: RoleMenuAnchors

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        anchors.views[role] = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchors.views[role] = view }
}

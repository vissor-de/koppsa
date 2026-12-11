import SwiftUI

/// A palette's tones side by side, as the sidebar and toolbar draw them: 2 apart, the strip's corners on the ends.
struct PaletteStrip: View {
    let hex: [String]
    var radius: CGFloat

    var body: some View {
        KSwatchStrip(colours: hex.map(Self.colour), radius: radius).accessibilityHidden(true)
    }

    static func colour(_ hex: String) -> Color {
        guard let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
            return .clear
        }
        return RGBA(v).color
    }
}

/// A sidebar or rail item: the selected one gets the nav fill and the card stroke; focus draws the glow border.
private struct NavItemStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        Body(selected: selected, pressed: configuration.isPressed, label: configuration.label)
    }

    struct Body<Label: View>: View {
        let selected: Bool
        let pressed: Bool
        let label: Label
        @Environment(\.isFocused) private var focusReported
        /// This control's own focus, never the page's (`KControlFocus`).
        private var isFocused: Bool { KControlFocus.own(focusReported) }
        @Environment(\.kForceFocus) private var forceFocus
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: KMetrics.Shell.itemRadius, style: .continuous)
            let state = KInteraction.State(hovered: hovered, pressed: pressed)
            // Audit 2, I68 (decided): the selected fill, its ring and the focus ring sit 1 in from the row's top and
            // bottom, as the hover fill does, so a selected door never touches a hovered one.
            let inset = KMetrics.Shell.rowFillInsetY
            label
                .background {
                    if selected { KGradient.navSelectedFill.clipShape(shape.inset(by: 1)).padding(.vertical, inset) }
                }
                .background { KRowBackground(state: state, selected: selected) }
                .overlay {
                    if isFocused || forceFocus {
                        FocusBorder(shape: shape).padding(.vertical, inset)
                    } else if selected {
                        shape.strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline).padding(.vertical, inset)
                    }
                }
                .contentShape(shape)
                .onHover { hovered = $0 }
                .animation(KInteraction.animation, value: state)
        }
    }
}

private extension View {
    func navItem(selected: Bool, label: String) -> some View {
        buttonStyle(NavItemStyle(selected: selected))
            .focusEffectDisabled()
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The sidebar (screens 02, 13, 44, 50): Start, Library and Your library; the four doors; the recent palettes;
/// Settings at the foot. A 232 px panel without washes.
struct SidebarView: View {
    typealias S = KMetrics.Shell
    @Bindable var session: PaletteSession
    let model: SidebarModel
    /// On Library the sidebar lists the library's collections instead of the doors, recent and Settings (07).
    var library: LibraryModel? = nil
    var now = Date()
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.openSettings) private var openSettings

    /// The Curate group's items: none unless curator mode is on.
    private var curate: [SidebarItem] { SidebarItem.curate(on: services?.curator.isOn ?? false) }

    var body: some View {
        let selected = SidebarItem.selection(for: session.destination, recent: model.recent.map(\.id))
        if session.destination == .library, let library {
            // A19: the collections are part of the sidebar, which scrolls as one past what fits (no inner box).
            FitOrScroll {
                VStack(alignment: .leading, spacing: KMetrics.Library.sidebarGroupGap) {
                    VStack(spacing: S.viewItemGap) {
                        ForEach(SidebarItem.views, id: \.self) { view($0, selected: selected.isSelected($0)) }
                    }
                    // B85: the Curate group stays on Library, where the curator works (doc 06 4.12).
                    curateGroup(selected: selected)
                    LibraryCollectionsList(model: library)
                    Spacer(minLength: 0)
                }
                .padding(S.sidebarPadding)
            }
            .frame(width: S.sidebarWidth)
            .frame(maxHeight: .infinity)
            .kPanel(wash: .none)
        } else {
            standard(selected: selected)
        }
    }

    /// A13: the sidebar fits the window, Settings at its foot; when it cannot (curator mode's Curate group at 760
    /// high), it scrolls as one, Settings after the last group, so nothing is pushed off or squeezed.
    private func standard(selected: SidebarSelection) -> some View {
        FitOrScroll { standardColumn(selected: selected) }
            .frame(width: S.sidebarWidth)
            .frame(maxHeight: .infinity)
            .kPanel(wash: .none)
    }

    private func standardColumn(selected: SidebarSelection) -> some View {
        VStack(alignment: .leading, spacing: S.sidebarGroupGap) {
            VStack(spacing: S.viewItemGap) {
                ForEach(SidebarItem.views, id: \.self) { view($0, selected: selected.isSelected($0)) }
            }
            VStack(alignment: .leading, spacing: 0) {
                header("Doors").padding(.bottom, S.doorsHeaderBottom)
                ForEach(SidebarItem.doors, id: \.self) { door($0, selected: selected.isSelected($0)) }
            }
            curateGroup(selected: selected)
            if !model.recent.isEmpty {
                VStack(alignment: .leading, spacing: S.recentGap) {
                    header("Recent").padding(.bottom, S.recentHeaderBottom - S.recentGap)
                    ForEach(Array(model.recent.enumerated()), id: \.element.id) { i, p in
                        recent(p, first: i == 0, selected: selected.isSelected(recent: p.id))
                    }
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
                    .padding(.horizontal, S.itemPaddingX)
                    .padding(.bottom, S.dividerBottom)
                settings
            }
        }
        .padding(S.sidebarPadding)
    }

    /// The Curate group (curator mode only): the standard sidebar's and, B85, the Library sidebar's.
    @ViewBuilder private func curateGroup(selected: SidebarSelection) -> some View {
        if !curate.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                header("Curate").padding(.bottom, S.doorsHeaderBottom)
                ForEach(curate, id: \.self) { item in
                    Button { item.destination.map { session.destination = $0 } } label: {
                        quietRow(item, height: S.doorItemHeight)
                    }
                    .navItem(selected: selected.isSelected(item), label: item.title)
                }
            }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).textStyle(KType.caption).foregroundStyle(KColor.textHint)
            .padding(.horizontal, S.itemPaddingX)
            .accessibilityAddTraits(.isHeader)
    }

    private func count(for item: SidebarItem) -> Int? {
        switch item {
        case .library: model.libraryCount
        case .yourLibrary: model.yourLibraryCount
        case .recentlyDeleted: model.recentlyDeletedCount
        case .wallpapers: model.wallpapersCount
        default: nil
        }
    }

    private func view(_ item: SidebarItem, selected: Bool) -> some View {
        Button {
            // Library again while on Library shows the whole library.
            if item == .library, session.destination == .library, let library { Task { await library.select(.all) } }
            item.destination.map { session.destination = $0 }
        } label: {
            HStack(spacing: S.itemIconGap) {
                Icon(item.icon, size: S.viewIcon)
                    .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
                Text(item.title).textStyle(selected ? KType.buttonPrimary : KType.buttonSecondary)
                    .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
                Spacer(minLength: 0)
                if let n = count(for: item) {
                    Text("\(n)").textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                }
            }
            .padding(.horizontal, S.itemPaddingX)
            .frame(height: S.viewItemHeight)
        }
        .navItem(selected: selected, label: item.title)
    }

    private func door(_ item: SidebarItem, selected: Bool) -> some View {
        Button { item.destination.map { session.destination = $0 } } label: {
            quietRow(item, height: S.doorItemHeight, selected: selected)
        }
        .navItem(selected: selected, label: item.title)
    }

    /// Settings opens the Settings window (⌘,). I1: while a newer release is known, the update pill takes the ⌘,
    /// hint's place (screen 33) and opens the update sheet.
    private var settings: some View {
        Button { openSettings() } label: {
            quietRow(.settings, height: S.settingsHeight, hidesShortcut: session.updatePillText != nil)
        }
        .navItem(selected: false, label: SidebarItem.settings.title)
        .overlay(alignment: .trailing) {
            if let text = session.updatePillText {
                UpdatePill(text: text) { session.updateSheetOpen = true }
                    .padding(.trailing, S.itemPaddingX)
            }
        }
    }

    private func quietRow(_ item: SidebarItem, height: CGFloat, selected: Bool = false,
                          hidesShortcut: Bool = false) -> some View {
        HStack(spacing: S.itemIconGap) {
            Icon(item.icon, size: S.doorIcon).foregroundStyle(selected ? KColor.textPrimary : KColor.textHint)
            Text(item.title).textStyle(KType.callout).foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
            Spacer(minLength: 0)
            if !hidesShortcut, let s = item.shortcut {
                ShortcutGlyphs(modifiers: s.modifiers, key: s.key).foregroundStyle(KColor.textTertiary)
            }
        }
        .padding(.horizontal, S.itemPaddingX)
        .frame(height: height)
    }

    private func recent(_ p: RecentPalette, first: Bool, selected: Bool) -> some View {
        Button { model.open(p, in: session) } label: {
            VStack(alignment: .leading, spacing: S.recentStripGap) {
                PaletteStrip(hex: p.hex, radius: S.recentStripRadius).frame(height: S.recentStripHeight)
                HStack(alignment: .firstTextBaseline) {
                    Text(p.name).textStyle(KType.callout)
                        .foregroundStyle(first || selected ? KColor.textPrimary : KColor.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(RecentPalette.age(of: p.modified, now: now)).textStyle(KType.footnote)
                        .foregroundStyle(KColor.textTertiary)
                }
            }
            .padding(.horizontal, S.itemPaddingX)
            .padding(.vertical, S.recentPaddingY)
        }
        .navItem(selected: selected, label: p.name)
        // Audit 2, I60: the palette's menu, as on Start's Continue cards.
        .contextMenu { PaletteCardMenu(session: session, source: .yours(p.id)) { model.open(p, in: session) } }
    }
}

/// The icon rail (doc 07: below 1320 wide): the same items as the sidebar, icons only, each with its name as the
/// tooltip.
struct SidebarRail: View {
    typealias S = KMetrics.Shell
    @Bindable var session: PaletteSession
    let model: SidebarModel
    @Environment(AppServices.self) private var services: AppServices?
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let selected = SidebarItem.selection(for: session.destination, recent: model.recent.map(\.id))
        let curate = SidebarItem.curate(on: services?.curator.isOn ?? false)
        // Audit 4, A11: the rail fits the window, Settings at its foot; when it cannot (curator mode at 760 high), it
        // scrolls as one, as the sidebar does (A13, B107).
        FitOrScroll { column(selected: selected, curate: curate) }
            .frame(width: S.railWidth)
            .frame(maxHeight: .infinity)
            .kPanel(wash: .none)
    }

    private func column(selected: SidebarSelection, curate: [SidebarItem]) -> some View {
        VStack(spacing: S.railGroupGap) {
            VStack(spacing: S.railViewGap) {
                ForEach(SidebarItem.views, id: \.self) { item in
                    icon(item, size: S.viewIcon, height: S.railItem, selected: selected.isSelected(item))
                }
            }
            divider
            VStack(spacing: S.viewItemGap) {
                ForEach(SidebarItem.doors, id: \.self) { item in
                    icon(item, size: S.doorIcon, height: S.railDoorHeight, selected: selected.isSelected(item))
                }
            }
            if !curate.isEmpty {
                divider
                ForEach(curate, id: \.self) { item in
                    icon(item, size: S.doorIcon, height: S.railDoorHeight, selected: selected.isSelected(item))
                }
            }
            if !model.recent.isEmpty {
                divider
                VStack(spacing: S.viewItemGap) {
                    ForEach(model.recent) { p in
                        Button { model.open(p, in: session) } label: {
                            PaletteStrip(hex: p.hex, radius: S.railStripRadius)
                                .frame(width: S.railStripWidth, height: S.railStripHeight)
                                .frame(width: S.railItem, height: S.railRecentHeight)
                        }
                        .navItem(selected: selected.isSelected(recent: p.id), label: p.name)
                        .help(p.name)
                        .contextMenu { PaletteCardMenu(session: session, source: .yours(p.id)) { model.open(p, in: session) } }
                    }
                }
            }
            Spacer(minLength: 0)
            icon(.settings, size: S.doorIcon, height: S.railDoorHeight, selected: false, action: { openSettings() })
        }
        .padding(S.sidebarPadding)
        .frame(width: S.railWidth)
    }

    private var divider: some View {
        Rectangle().fill(KColor.line).frame(width: S.railDivider, height: KMetrics.Stroke.hairline)
    }

    private func icon(_ item: SidebarItem, size: CGFloat, height: CGFloat, selected: Bool,
                      action: (() -> Void)? = nil) -> some View {
        Button {
            if let action { action() } else if let d = item.destination { session.destination = d }
        } label: {
            Icon(item.icon, size: size)
                .foregroundStyle(selected ? KColor.textPrimary : (SidebarItem.views.contains(item)
                                                                 ? KColor.textSecondary : KColor.textHint))
                .frame(width: S.railItem, height: height)
        }
        .navItem(selected: selected, label: item.title)
        .help(item.title)
    }
}

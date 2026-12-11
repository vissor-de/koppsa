import AppKit
import KoppsaTokens
import SwiftUI

/// The Settings window (doc 07 6.9; screens 30 General, 25 Colour, 31 Export, 32 Updates): the title, the four tabs,
/// the selected tab's cards and its footer. Every control is stored by AppSettings and works; controls for features
/// the app does not have (Group 7A) are left out rather than drawn dead.
struct SettingsView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: SettingsTab

    /// The window's content height: the selected tab's, animated when the tab changes.
    @State private var height: CGFloat?
    /// Audit 2, I13: Show all tips was just clicked.
    @State private var tipsShown = false

    init(tab: SettingsTab = .general) { _tab = State(initialValue: tab) }
    @State private var libraryVersion: String?

    private typealias M = KMetrics.Settings
    private typealias C = SettingsCopy

    var body: some View {
        VStack(spacing: M.gap) {
            Text(tab.title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                .frame(maxWidth: .infinity).frame(height: M.titleRowHeight)
                .accessibilityAddTraits(.isHeader)
            tabs
            content
        }
        .padding(.top, M.paddingTop)
        .padding(.horizontal, M.paddingX)
        .padding(.bottom, M.paddingBottom)
        .frame(width: M.width)
        .fixedSize(horizontal: false, vertical: true)
        // Tabs differ in height (General 570, Colour 583, Export 448, Updates 387): the window animates to the new
        // height, its top edge held (DialogWindowChrome), the content top-aligned meanwhile.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
            if height == nil { height = h } else if height != h { withAnimation(KInteraction.motion(reduceMotion: reduceMotion)) { height = h } }
        }
        .frame(height: height, alignment: .top)
        .background { KPanelFill(wash: .screen).ignoresSafeArea() }
        .background(DialogWindowChrome(title: tab.title, leading: M.lightsLeading,
                                       centreY: M.paddingTop + M.titleRowHeight / 2))
        .task { libraryVersion = try? await services.library.version }
    }

    private var settings: AppSettings { services.settings }

    private var versions: (short: String, build: String) { AboutCopy.versions(bundle: .main) }

    // MARK: Tabs

    private var tabs: some View {
        HStack(spacing: M.tabGap) {
            ForEach(SettingsTab.allCases) { t in
                let selected = t == tab
                let shape = RoundedRectangle(cornerRadius: M.tabRadius, style: .continuous)
                Button { tab = t } label: {
                    VStack(spacing: M.tabLabelGap) {
                        Icon(t.icon, size: M.tabIcon)
                        Text(t.title).textStyle(KType.caption)
                    }
                    .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
                    .frame(width: M.tabWidth)
                    .padding(.vertical, M.tabPaddingY)
                    .background { if selected { shape.fill(KColor.settingsTabFill) } }
                    .overlay {
                        if selected { shape.strokeBorder(KColor.settingsTabRing, lineWidth: KMetrics.Stroke.hairline) }
                    }
                    .contentShape(shape)
                }
                .buttonStyle(KRowButtonStyle(selected: selected, radius: M.tabRadius))
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .general: general
        case .colour: colour
        case .export: export
        case .updates: updates
        }
    }

    // MARK: General (screen 30)

    @ViewBuilder private var general: some View {
        @Bindable var s = settings
        card {
            row(C.appearance) {
                KSegmented(C.appearance.title, selection: $s.appearance,
                           options: AppSettings.Appearance.allCases.map { ($0, $0.title) })
            }
            divider
            row(C.atLaunch) {
                KSegmented(C.atLaunch.title, selection: $s.atLaunch, options: AppSettings.Launch.allCases.map { ($0, $0.title) })
            }
        }
        card {
            row(C.topicEngine) {
                if BuiltInEngineNotice.preferredIsKeyword {
                    Text(C.builtInEngine).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                } else {
                    HStack(spacing: M.statusGap) {
                        Circle().fill(KColor.statusOk).frame(width: M.statusDot, height: M.statusDot)
                        Text(C.onDeviceModel).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            divider
            row(C.palettesLive) {
                HStack(spacing: M.fieldButtonGap) {
                    field(services.store.map { C.abbreviate($0.root) } ?? "", mono: true, chevron: false)
                    Button(C.show) {
                        if let root = services.store?.root { NSWorkspace.shared.activateFileViewerSelecting([root]) }
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
                    .disabled(services.store == nil)
                }
            }
            divider
            row(C.tips) {
                // Settings: tips reset feedback. The row says it worked for 3 s in place of the button, which is
                // off while no tip has been dismissed.
                ZStack(alignment: .trailing) {
                    Button(C.showAllTips) {
                        settings.showAllTipsAgain()
                        tipsShown = true
                        Task {
                            try? await Task.sleep(for: .seconds(M.tipsShownSeconds))
                            tipsShown = false
                        }
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
                    .disabled(!settings.tipsDismissed)
                    .opacity(tipsShown ? 0 : 1)
                    .accessibilityHidden(tipsShown)
                    if tipsShown {
                        Text(C.tipsShownAgain).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                            .lineLimit(1).fixedSize()
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
        }
        footer(C.generalFooter(short: versions.short, build: versions.build))
    }

    // MARK: Colour (screen 25)

    @ViewBuilder private var colour: some View {
        @Bindable var s = settings
        card {
            row(C.workingGamut) {
                KSegmented(C.workingGamut.title, selection: $s.workingGamut,
                           options: AppSettings.Gamut.allCases.map { ($0, $0.title) })
            }
            divider
            // WCAG 2 only: the APCA option is hidden in 1.0 (doc 07 9.3).
            row(C.contrastStandard) {
                KSegmented(C.contrastStandard.title, selection: .constant(0), options: [(0, C.wcag2)])
            }
            divider
            row(C.defaultTarget) {
                KSegmented(C.defaultTarget.title, selection: $s.defaultTarget,
                           options: AppSettings.targets.map { ($0, PaletteSession.targetText($0)) })
            }
        }
        card {
            row(C.hexValues) {
                KSegmented(C.hexValues.title, selection: $s.hexCase, options: AppSettings.HexCase.allCases.map { ($0, $0.title) })
            }
            divider
            row(C.showLCH) { toggle(C.showLCH.title, isOn: $s.showLCH) }
            divider
            row(C.namesOnTones) { toggle(C.namesOnTones.title, isOn: $s.namesOnTones) }
        }
        footer(C.colourFooter(short: versions.short, build: versions.build))
    }

    // MARK: Export (screen 31)

    @ViewBuilder private var export: some View {
        @Bindable var s = settings
        card {
            // Group 7A (A100): Default preset was removed: presets live with each palette (doc 06 4.9), and the app
            // has no app-wide default preset.
            row(C.defaultFolder) {
                HStack(spacing: M.fieldButtonGap) {
                    field(settings.exportFolder, mono: true, chevron: false)
                    Button(C.choose) {
                        if let url = PaletteSession.openFolderPanel(settings.exportFolderURL) {
                            settings.exportFolder = PaletteSession.displayPath(url.path)
                        }
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
                }
            }
            divider
            row(C.colourFormat) {
                KSegmented(C.colourFormat.title, selection: $s.exportColorFormat,
                           options: [(ColorFormat.hex, "hex"), (.oklch, "oklch"), (.both, "both")])
            }
        }
        card {
            // Group 7A (A103, A104): Token names and Comments in files were removed: the exporters write kebab-case
            // names only and write no contrast comments.
            row(C.darkSwitch) {
                KSegmented(C.darkSwitch.title, selection: $s.exportDarkSwitch,
                           options: [(DarkSwitch.system, "System"), (.attribute, "Attribute"), (.both, "Both")])
            }
            divider
            row(C.ramps) {
                KSegmented(C.ramps.title, selection: $s.exportRamps, options: AppSettings.Ramps.allCases.map { ($0, $0.title) })
            }
        }
        footer(C.exportFooter)
    }

    // MARK: Updates (screen 32)

    @ViewBuilder private var updates: some View {
        @Bindable var s = settings
        let checker = services.updates
        HStack(spacing: M.versionGap) {
            Image("koppsa-symbol").renderingMode(.template).resizable()
                .frame(width: M.versionSymbol, height: M.versionSymbol)
                .foregroundStyle(KColor.textPrimary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.versionLineGap) {
                Text(C.versionLine(short: versions.short, build: versions.build))
                    .textStyle(KType.cardTitle).foregroundStyle(KColor.textPrimary)
                // I1: what the last check found ("Koppsa is up to date. Checked today at 20:58.").
                if let status = checker.statusLine() {
                    Text(status).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { Task { await checker.checkNow() } } label: {
                Icon(.refresh, size: KMetrics.Button.iconSize)
                Text(C.checkNow)
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
            .disabled(checker.isChecking)
        }
        .padding(M.versionPadding)
        .kCard(radius: M.cardRadius)
        card {
            // No channel control in 1.0 (build plan I1): one feed, the latest release.
            row(C.checkAutomatically) { toggle(C.checkAutomatically.title, isOn: $s.checkAutomatically) }
            divider
            row(C.library) {
                Text(libraryVersion.map { C.libraryLine(version: $0, count: services.libraryCount ?? 0) } ?? "")
                    .textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
        }
        footer(C.updatesFooter)
    }

    // MARK: Parts

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }.kCard(radius: M.cardRadius)
    }

    private var divider: some View {
        Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
    }

    private func row<Control: View>(_ r: SettingsCopy.Row, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: M.rowGap) {
            VStack(alignment: .leading, spacing: M.rowTextGap) {
                Text(r.title).textStyle(KType.body).foregroundStyle(KColor.textPrimary)
                if let note = r.note {
                    Text(note).textStyle(KType.captionRelaxed).foregroundStyle(KColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        .padding(.vertical, M.rowPaddingY)
        .padding(.horizontal, M.rowPaddingX)
    }

    /// A value in a well with a chevron, as drawn (the palettes folder, Default preset, Default folder).
    /// Audit 2, I72: a read-only path well draws no chevron (it is not a menu); the well keeps its size.
    private func field(_ value: String, mono: Bool, chevron: Bool = true) -> some View {
        HStack(spacing: M.fieldGap) {
            Text(value).textStyle(mono ? KType.mono12 : KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(1)
            Icon(.chevronDown, size: M.fieldChevron).foregroundStyle(KColor.textHint)
                .opacity(chevron ? 1 : 0)
                .accessibilityHidden(!chevron)
        }
        .padding(.leading, M.fieldLeading)
        .padding(.trailing, M.fieldTrailing)
        .frame(height: M.fieldHeight)
        .kWell(radius: M.fieldRadius)
    }

    private func toggle(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { EmptyView() }
            .toggleStyle(KToggleStyle(gap: 0))
            .accessibilityLabel(label)
    }

    private func footer(_ text: String) -> some View {
        Text(text).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}


import KoppsaStore
import KoppsaTokens
import SwiftUI

/// Export's inspector (screens 21, 63 to 65): the preset and its folder, then the options the checked formats share,
/// and Export at the foot.
struct ExportInspectorView: View {
    typealias M = KMetrics.Export
    let session: PaletteSession
    let model: ExportScreen

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            PresetHeader(session: session, model: model)
            labelled("Destination") { DestinationField(session: session, path: model.destination) }
            labelled("Dark mode switch") {
                KSegmented("Dark mode switch", selection: Binding(get: { model.options.css.darkSwitch },
                                                                  set: { session.setExportDarkSwitch($0) }),
                           options: [(DarkSwitch.system, "System"), (.attribute, "Attribute"), (.both, "Both")])
                    .fixedSize()
            }
            labelled("Attribute") {
                SelectorField(session: session, value: model.options.css.darkSelector, error: model.error)
            }
            labelled("Ramps") {
                KSegmented("Ramps", selection: Binding(get: { model.options.css.onlyStepsInUse },
                                                       set: { session.setExportOnlyStepsInUse($0) }),
                           options: [(false, "All steps"), (true, "Only used")])
                    .fixedSize()
            }
            labelled("Colour format") {
                // The labels are the CSS value names the design draws (doc 05 8).
                KSegmented("Colour format", selection: Binding(get: { model.options.colorFormat },
                                                               set: { session.setExportColorFormat($0) }),
                           options: [(ColorFormat.hex, "hex"), (.oklch, "oklch"), (.both, "both")])
                    .fixedSize()
            }
            Spacer(minLength: 0)
            VStack(spacing: M.exportGap) {
                // E51, E91: pinned pairs that fail are named here; Export still runs and asks nothing.
                if let line = session.exportPinnedFailureLine {
                    HStack(spacing: KMetrics.Space.x8) {
                        Icon(.alertTriangle, size: KMetrics.Button.iconSize).foregroundStyle(KColor.statusWarn)
                            .accessibilityHidden(true)
                        Text(line).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Review") { session.reviewPinnedFailures() }
                            .buttonStyle(KLinkButtonStyle(inline: true))
                            .textStyle(KType.caption)
                            .underline()
                            .focusEffectDisabled()
                            .accessibilityHint("Opens Systemize with the first failing token selected")
                    }
                }
                Button { Task { await session.exportNow() } } label: {
                    Icon(.download, size: KMetrics.Button.iconSize)
                    Text(session.isExporting ? "Exporting\u{2026}" : model.exportTitle)
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .export))
                .frame(width: M.exportWidth)
                .disabled(!model.canExport || session.isExporting)
                .focusEffectDisabled()
                HStack(spacing: KMetrics.Space.x4) {
                    Text("Export again anytime with")
                    ShortcutGlyphs(modifiers: [.arrowBigUp, .command], key: "E", style: KType.mono12)
                }
                .textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                if let hint = model.hint {
                    Text(hint).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Audit 2, I67: a write that failed reads as a problem: the alert icon in the warning colour, as the
                // pinned-failure line above it.
                if let message = model.message {
                    HStack(alignment: .firstTextBaseline, spacing: KMetrics.Space.x8) {
                        Icon(.alertTriangle, size: KMetrics.Button.iconSize).foregroundStyle(KColor.statusWarn)
                            .accessibilityHidden(true)
                        Text(message).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func labelled<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: M.labelGap) {
            Text(label).textStyle(KType.caption).foregroundStyle(KColor.textHint)
            content()
        }
    }
}

/// Destination: the chosen folder in a well; clicking it opens the folder chooser.
private struct DestinationField: View {
    typealias M = KMetrics.Export
    let session: PaletteSession
    let path: String?

    var body: some View {
        Button { Task { await session.chooseExportDestination() } } label: {
            HStack(spacing: M.destinationGap) {
                Icon(.folder, size: M.fileIcon).foregroundStyle(KColor.textSecondary)
                Text(path ?? "Choose a folder").textStyle(KType.mono12)
                    .foregroundStyle(path == nil ? KColor.textSecondary : KColor.textPrimary)
                    .lineLimit(1).truncationMode(.head)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, M.destinationPaddingX)
            .frame(height: M.destinationHeight)
            // Audit 2, I57: the well steps on hover as a row on it does.
            .kRowHover(radius: M.destinationRadius, surface: KColor.wellToken)
            .kWell(radius: M.destinationRadius)
            .contentShape(Rectangle())
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.destinationRadius)))
        .focusEffectDisabled()
        .accessibilityLabel("Destination, \(path ?? "none")")
        .accessibilityHint("Chooses the folder to export to")
    }
}

/// The Attribute field: an edit goes to the preview on Return or a click away, one undo step and one preset write
/// (Audit 2, I81, as the inline names commit); a selector the exporters refuse shows their message under it, in the
/// hint style, and the preview keeps the last valid output.
private struct SelectorField: View {
    typealias M = KMetrics.Export
    let session: PaletteSession
    let value: String
    let error: String?
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Systemize.titleGap) {
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .textStyle(KType.mono12)
                .foregroundStyle(KColor.textPrimary)
                .padding(.horizontal, M.fieldPaddingX)
                .frame(height: M.fieldHeight)
                .kWell(radius: M.fieldRadius)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { was, now in if was, !now { commit() } }
                .onDisappear(perform: commit)
                .accessibilityLabel("Attribute")
            if let error {
                Text(error).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { text = value }
        .onChange(of: value) { if text != value, !focused { text = value } }
    }

    private func commit() {
        if text != value { session.setExportDarkSelector(text) }
    }
}

/// "Preset" over the preset's name. The name opens the presets menu (switch, save, rename, delete); saving and
/// renaming edit the name in place, Return to keep, esc to leave, and a refused name says why under it.
private struct PresetHeader: View {
    enum Editing { case save, rename }

    let session: PaletteSession
    let model: ExportScreen
    @State private var editing: Editing?
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.titleGap) {
            Text("Preset").textStyle(KType.caption).foregroundStyle(KColor.textHint)
            if editing != nil {
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .textStyle(KType.heading)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($focused)
                    // Audit 2, I80: focus once the field is there, as Your library's rename field does.
                    .onAppear { focused = true }
                    .onSubmit(commit)
                    // Audit 2, I61: Esc cancels the name through the window's layers (before a preview's Esc), and
                    // a click away saves a name that was typed, as the other inline names do (F17).
                    .escapeLayer(.field, active: focused) { editing = nil; problem = nil; return true }
                    .onChange(of: focused) { was, now in
                        guard was, !now, editing != nil else { return }
                        if text.trimmingCharacters(in: .whitespaces).isEmpty { editing = nil; problem = nil } else { commit() }
                    }
                    .onChange(of: text) { problem = nil }
                    .accessibilityLabel("Preset name")
                if let problem {
                    Text(problem).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Menu {
                    ForEach(model.presets) { preset in
                        // Audit 2, I72: the menu's own checkmark on the current preset.
                        Toggle(preset.name, isOn: Binding(get: { preset.id == session.exportPresetID },
                                                         set: { _ in session.selectExportPreset(preset.id) }))
                    }
                    if !model.presets.isEmpty { Divider() }
                    Button("Save as preset…") { begin(.save, "") }
                    if let name = model.presetName {
                        Button("Rename preset…") { begin(.rename, name) }
                        Button("Delete preset") { Task { _ = await session.deleteExportPreset() } }
                    }
                } label: {
                    Text(model.presetName ?? "Unsaved").textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                        .lineLimit(1)
                }
                // X1: the button style draws the heading label as styled; the borderless style flattens it.
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("Preset \(model.presetName ?? "Unsaved")")
                .accessibilityHint("Switch, save, rename or delete presets")
            }
        }
    }

    private func begin(_ mode: Editing, _ name: String) {
        text = name
        problem = nil
        editing = mode
    }

    private func commit() {
        let mode = editing, name = text
        Task {
            let message = mode == .rename ? await session.renameExportPreset(name) : await session.saveExportPreset(name)
            if let message { problem = message } else { editing = nil }
        }
    }
}

import KoppsaStore
import SwiftUI

/// Export's dialogs over the window: the overwrite check (screen 22), done (28) and the folder error (35).
struct ExportFlowDialog: View {
    let session: PaletteSession
    let flow: ExportFlow

    var body: some View {
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture { session.closeExportFlow() }
                .accessibilityHidden(true)
            switch flow {
            case .conflicts(let m): ExportConflictDialog(session: session, model: m)
            case .done(let m): ExportDoneDialog(session: session, model: m)
            case .folderError(let m): ExportFolderErrorDialog(session: session, model: m)
            }
        }
        .kDialogFocus()
        .onExitCommand { session.closeExportFlow() }
    }
}

private typealias M = KMetrics.Export

private extension View {
    func exportDialog(width: CGFloat, wash: KPanelWash = .none, label: String) -> some View {
        padding(M.dialogPadding)
            .frame(width: width)
            .kPanel(radius: M.dialogRadius, wash: wash)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isModal)
    }
}

/// A 48 disc, the title, and the line under it (screens 28 and 35).
private struct DiscHeader<Disc: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let disc: Disc

    var body: some View {
        HStack(spacing: M.discGap) {
            disc.frame(width: M.disc, height: M.disc).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.headerLineGap) {
                Text(title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary).accessibilityAddTraits(.isHeader)
                Text(subtitle).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The folder's path in a well, with a trailing control.
private struct PathWell<Trailing: View>: View {
    let path: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: M.pathGap) {
            Icon(.folder, size: M.fileIcon).foregroundStyle(KColor.textSecondary).accessibilityHidden(true)
            Text(path).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                .lineLimit(1).truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, M.pathPaddingX)
        .frame(height: M.pathHeight)
        .kWell(radius: M.pathRadius)
    }
}

// MARK: Screen 22

private struct ExportConflictDialog: View {
    let session: PaletteSession
    let model: ExportConflictModel
    @State private var dontAskAgain = false

    var body: some View {
        VStack(alignment: .leading, spacing: M.dialogGap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text(model.title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(model.subtitle).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: M.conflictRowGap) {
                ForEach(model.rows) { row in
                    HStack(spacing: M.rowParts) {
                        Icon(.code, size: M.fileIcon).foregroundStyle(KColor.textSecondary).accessibilityHidden(true)
                        Text(row.name).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.diff).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
                    }
                    .padding(.horizontal, M.conflictRowPaddingX)
                    .frame(height: M.conflictRowHeight)
                    .kWell(radius: M.conflictRowRadius)
                    .accessibilityElement(children: .combine)
                }
            }
            // E83: from now on this preset replaces files with Koppsa's header without asking. Audit 3, D73
            // (screen 22): its own row between the files and the buttons.
            if model.offersDontAskAgain {
                KCheckbox(title: "Don’t ask again for files Koppsa wrote", isOn: $dontAskAgain)
            }
            HStack(spacing: M.buttonGap) {
                Spacer(minLength: 0)
                Button("Cancel") { session.closeExportFlow() }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                    .keyboardShortcut(.cancelAction)
                Button("Keep both") { Task { await session.resolveExportConflicts(.saveNextTo) } }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                    .disabled(session.isExporting)
                    .accessibilityHint("Saves the new versions next to the files there")
                Button(model.replaceTitle) {
                    Task { await session.resolveExportConflicts(.overwrite, dontAskAgain: dontAskAgain) }
                }
                    .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                    .keyboardShortcut(.defaultAction)
                    .disabled(session.isExporting)
            }
            .focusEffectDisabled()
        }
        .exportDialog(width: M.conflictWidth, label: "Files already exist")
    }
}

// MARK: Screen 28

struct ExportDoneDialog: View {
    static let makeWallpaper = "Make a wallpaper"
    let session: PaletteSession
    let model: ExportDoneModel
    @State private var pathCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: M.dialogGap) {
            // Screen 28: "Make a wallpaper" sits in the title row, at its right, top-aligned.
            HStack(alignment: .top, spacing: M.discGap) {
                DiscHeader(title: model.title, subtitle: model.subtitle) {
                    Icon(.check, size: M.discIcon, stroke: M.discCheckStroke).foregroundStyle(KColor.textPrimary)
                        .frame(width: M.disc, height: M.disc)
                        .background(Circle().fill(KColor.panelTop))
                        .overlay(KGlowBorder(shape: Circle()))
                }
                // K5a (doc 10 2): a Mesh from the exported palette.
                if let id = session.document?.id, session.wallpapersModel != nil {
                    Button {
                        session.closeExportFlow()
                        session.makeWallpaper(from: .yours(id))
                    } label: {
                        HStack(spacing: M.makeWallpaperGap) {
                            Icon(.wallpaper, size: M.makeWallpaperIcon)
                            Text(ExportDoneDialog.makeWallpaper).lineLimit(1)
                        }
                    }
                    .buttonStyle(KLinkButtonStyle(height: M.makeWallpaperHeight))
                    .fixedSize()
                }
            }
            files
            PathWell(path: model.path) {
                // Audit 2, I19: the button says it worked (a toast would sit under the dialog's scrim).
                Button {
                    session.copyExportPath()
                    pathCopied = true
                    Task {
                        try? await Task.sleep(for: CopiedLabel.shown)
                        pathCopied = false
                    }
                } label: {
                    Icon(pathCopied ? .check : .copy, size: KMetrics.Button.iconSize)
                    Text(CopiedLabel.title(copied: pathCopied, idle: "Copy path"))
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .code))
                .focusEffectDisabled()
            }
            HStack(spacing: M.buttonGap) {
                HStack(spacing: KMetrics.Space.x4) {
                    Text("Export again to the same folder with").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Keycap(modifiers: [.arrowBigUp, .command], key: "E")
                }
                Spacer(minLength: 0)
                Button { session.showExportInFinder() } label: {
                    Icon(.folder, size: KMetrics.Button.iconSize)
                    Text("Show in Finder")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                Button("Done") { session.closeExportFlow() }
                    .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                    .keyboardShortcut(.defaultAction)
            }
            .focusEffectDisabled()
        }
        .exportDialog(width: M.doneWidth, wash: .dialog, label: "Export finished")
    }

    private var files: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, row in
                HStack(spacing: M.rowParts) {
                    Icon(row.isMarkdown ? .typography : .code, size: M.doneFileIcon).foregroundStyle(KColor.textSecondary)
                        .accessibilityHidden(true)
                    Text(row.name).textStyle(KType.mono12half).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(kind(row)).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                        .frame(width: M.kindWidth, alignment: .leading)
                    Text(row.size).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
                        .frame(width: M.sizeWidth, alignment: .trailing)
                }
                .padding(.horizontal, M.doneRowPaddingX)
                .frame(height: M.doneRowHeight)
                .overlay(alignment: .bottom) {
                    if i < model.rows.count - 1 { KColor.line.frame(height: KMetrics.Stroke.hairline) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(M.doneCardPadding)
        .kCard(radius: M.doneCardRadius)
    }

    /// The kind, and for a file not written now, why.
    private func kind(_ row: ExportDoneRow) -> String {
        switch row.status {
        case .written: row.kind
        case .unchanged: "\(row.kind), unchanged"
        case .skipped: "\(row.kind), skipped"
        }
    }
}

// MARK: Screen 35

private struct ExportFolderErrorDialog: View {
    let session: PaletteSession
    let model: ExportFolderErrorModel

    var body: some View {
        VStack(alignment: .leading, spacing: M.dialogGap) {
            DiscHeader(title: model.title, subtitle: model.subtitle) {
                Icon(.folder, size: M.discIcon).foregroundStyle(KColor.statusWarn)
                    .frame(width: M.disc, height: M.disc)
                    .background(Circle().fill(KColor.systemizeFailDisc))
            }
            PathWell(path: model.path) { EmptyView() }
            Text(model.body).textStyle(KType.bodyLoose).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: M.buttonGap) {
                Spacer(minLength: 0)
                Button("Cancel") { session.closeExportFlow() }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                    .keyboardShortcut(.cancelAction)
                Button("Export somewhere else") { Task { await session.chooseFolderAndRetry(startingAtLastFolder: false) } }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                Button { Task { await session.chooseFolderAndRetry() } } label: {
                    Icon(.folder, size: KMetrics.Button.iconSize)
                    Text("Choose folder again")
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                .keyboardShortcut(.defaultAction)
            }
            .focusEffectDisabled()
        }
        .exportDialog(width: M.folderErrorWidth, label: "Can’t write to folder")
    }
}

// MARK: Export again's confirmation

/// The quiet confirmation of Export again, in the Copied toast's style (screen 58).
struct ExportToastView: View {
    typealias T = KMetrics.Iterate
    let toast: ExportToast

    var body: some View {
        HStack(spacing: T.toastGap) {
            Icon(.check, size: KMetrics.Button.iconSize).foregroundStyle(KColor.textPrimary)
                .frame(width: T.toastSwatch, height: T.toastSwatch)
            Text("Exported").textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
            Text(toast.text).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary).lineLimit(1)
        }
        .padding(T.toastPadding)
        .background(Capsule().fill(KColor.bgCard))
        .overlay(KGlowBorder(shape: Capsule()))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: Wallpapers (K4b; screen 35's pattern)

/// A wallpaper export whose folder Koppsa cannot write to (doc 10 5.4): screen 35's dialog with Cancel and Choose
/// another folder.
struct WallpaperFolderErrorDialog: View {
    let error: WallpaperFolderError
    let cancel: () -> Void
    let chooseAnother: () -> Void

    var body: some View {
        ZStack {
            KColor.dialogScrim.ignoresSafeArea()
                .onTapGesture(perform: cancel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.dialogGap) {
                DiscHeader(title: error.title, subtitle: error.subtitle) {
                    Icon(.folder, size: M.discIcon).foregroundStyle(KColor.statusWarn)
                        .frame(width: M.disc, height: M.disc)
                        .background(Circle().fill(KColor.systemizeFailDisc))
                }
                PathWell(path: error.path) { EmptyView() }
                Text(error.body).textStyle(KType.bodyLoose).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: M.buttonGap) {
                    Spacer(minLength: 0)
                    Button("Cancel", action: cancel)
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .regular))
                        .keyboardShortcut(.cancelAction)
                    Button(action: chooseAnother) {
                        Icon(.folder, size: KMetrics.Button.iconSize)
                        Text("Choose another folder")
                    }
                    .buttonStyle(KButtonStyle(kind: .primary, size: .regular))
                    .keyboardShortcut(.defaultAction)
                }
                .focusEffectDisabled()
            }
            .exportDialog(width: M.folderErrorWidth, label: "Can’t write to folder")
        }
        .kDialogFocus()
        .onExitCommand(perform: cancel)
    }
}

/// Audit 2, I19: a Copy button that says "Copied" for a moment after it is clicked.
enum CopiedLabel {
    static let shown: Duration = .milliseconds(1500)
    static func title(copied: Bool, idle: String) -> String { copied ? "Copied" : idle }
}

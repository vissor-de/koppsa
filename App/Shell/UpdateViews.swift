import SwiftUI

/// "1.1 ready" (screen 33): in the sidebar's Settings row in place of ⌘,, and in the toolbar while the full sidebar
/// is not shown. It shows only while a newer release is known and Later was not pressed for it; clicking it opens
/// the update sheet.
struct UpdatePill: View {
    typealias M = KMetrics.Update
    let text: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: M.pillGap) {
                Circle().fill(KColor.glowFrom).frame(width: M.pillDot, height: M.pillDot)
                Text(text).textStyle(KType.footnote).foregroundStyle(KColor.textPrimary).lineLimit(1)
            }
            .padding(.leading, M.pillLeading)
            .padding(.trailing, M.pillTrailing)
            .frame(height: M.pillHeight)
            .background(KColor.panelTop, in: Capsule(style: .continuous))
            .overlay(KGlowBorder(shape: Capsule(style: .continuous)))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(KStateButtonStyle())
        .accessibilityLabel(text)
        .accessibilityHint("Shows what is new")
        .fixedSize()
    }
}

extension PaletteSession {
    /// The pill's text while it shows (UpdateChecker.showsPill), else nil.
    var updatePillText: String? {
        guard let updates, updates.showsPill else { return nil }
        return updates.pillText
    }
}

/// The update sheet (screen 33): the symbol, "Koppsa 1.1 is ready", what the person has and when the release came
/// out, the release notes, how the download works, and Later and Download update. Download update opens the disk
/// image in the browser; Later hides the pill until a newer release is known.
struct UpdateSheetView: View {
    typealias M = KMetrics.Update
    let updates: UpdateChecker
    let release: UpdateRelease
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack {
                KColor.dialogScrim
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                sheet.frame(width: min(M.width, geo.size.width - 2 * M.margin))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .onKeyPress(.escape) { close(); return .handled }
    }

    var sheet: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            header
            if !release.notes.isEmpty { notes }
            well
            footer
        }
        .padding(M.padding)
        .kPanel(radius: M.radius, wash: .dialog)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Update available")
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        HStack(spacing: M.headerGap) {
            Image("koppsa-symbol").renderingMode(.template).resizable()
                .frame(width: M.symbol, height: M.symbol)
                .foregroundStyle(KColor.textPrimary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: M.headerLineGap) {
                Text(updates.sheetTitle(release)).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(updates.sheetSubline(release)).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(release.notes.enumerated()), id: \.offset) { i, note in
                let parts = UpdateRelease.split(note: note)
                HStack(alignment: .firstTextBaseline, spacing: M.noteGap) {
                    if let title = parts.title {
                        Text(title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                            .frame(width: M.noteTitleWidth, alignment: .leading)
                    }
                    Text(parts.detail).textStyle(KType.calloutNote).foregroundStyle(KColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, M.noteRowPaddingY)
                .overlay(alignment: .bottom) {
                    if i < release.notes.count - 1 {
                        Rectangle().fill(KColor.line).frame(height: KMetrics.Stroke.hairline)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, M.notesPaddingY)
        .padding(.horizontal, M.notesPaddingX)
        .kCard(radius: M.notesRadius)
    }

    private var well: some View {
        HStack(spacing: M.wellGap) {
            Icon(.download, size: M.wellIcon).foregroundStyle(KColor.textSecondary)
            Text(UpdateChecker.installNote).textStyle(KType.captionReason).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, M.wellPaddingY)
        .padding(.horizontal, M.wellPaddingX)
        .kWell(radius: M.wellRadius)
    }

    private var footer: some View {
        HStack(spacing: M.buttonGap) {
            Spacer(minLength: 0)
            Button("Later") {
                updates.putOffAvailable()
                close()
            }
            .buttonStyle(KButtonStyle(kind: .ghost))
            Button {
                updates.download()
                close()
            } label: {
                Icon(.download, size: KMetrics.Button.iconSize)
                Text("Download update")
            }
            .buttonStyle(KButtonStyle(kind: .primary))
            .keyboardShortcut(.defaultAction)
        }
    }
}

/// The window's update sheet over everything but the command palette; focus comes back where it was when it closes.
struct UpdateSheetOverlay: ViewModifier {
    @Bindable var session: PaletteSession
    let focusMemory: FocusMemory

    func body(content: Content) -> some View {
        content
            .overlay {
                // Audit 2, I55: as every dialog, a fade (KMotion).
                KAppear(if: session.updateSheetOpen && session.updates?.available != nil) {
                    if let updates = session.updates, let release = updates.available {
                        UpdateSheetView(updates: updates, release: release) { session.updateSheetOpen = false }
                    }
                }
            }
            .onChange(of: session.updateSheetOpen) { _, open in
                if open { focusMemory.remember() } else { focusMemory.restore() }
            }
    }
}

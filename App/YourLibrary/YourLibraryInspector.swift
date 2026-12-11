import KoppsaStore
import SwiftUI

/// Your library's inspector (doc 06 4.10): the selected palette's name, tones and tags, then the same action row as
/// the Library inspector's: Open in Iterate, then Make a wallpaper. Neither creates a palette.
struct YourLibraryInspector: View {
    typealias L = KMetrics.Library
    @Bindable var session: PaletteSession
    let model: YourLibraryModel

    var body: some View {
        if let p = Self.inspected(model) {
            VStack(alignment: .leading, spacing: L.inspectorGap) {
                VStack(alignment: .leading, spacing: L.titleGap) {
                    Text("Your library").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    Text(p.name).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                PaletteStrip(hex: p.hex, radius: L.inspectorStripRadius).frame(height: L.inspectorStrip)
                if !p.tags.isEmpty {
                    KFlowLayout(spacing: L.tagGap, leading: true) {
                        ForEach(Array(p.tags.enumerated()), id: \.offset) { _, tag in
                            Text(tag).textStyle(KType.caption).foregroundStyle(KColor.textPrimary)
                                .padding(.horizontal, L.tagPaddingX)
                                .frame(height: L.tagHeight)
                                .background(KColor.well, in: Capsule(style: .continuous))
                                .overlay(Capsule(style: .continuous).strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                // As the Library inspector's row: side by side when they fit, else one above the other; never
                // truncated.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: L.actionsGap) {
                        openButton(p.id)
                        wallpaperButton(p.id, name: p.name)
                        Spacer(minLength: 0)
                    }
                    VStack(alignment: .leading, spacing: L.actionsGap) {
                        openButton(p.id)
                        wallpaperButton(p.id, name: p.name)
                    }
                }
                .focusEffectDisabled()
            }
        }
    }

    /// The palette the inspector shows, with its action row: only a single selection, as the Library inspector
    /// shows its row only for one selected palette.
    static func inspected(_ model: YourLibraryModel) -> PaletteSummary? {
        let ids = model.selection.map { [$0] } ?? []
        guard showsActions(selected: ids), let id = ids.first else { return nil }
        return model.summaries.first { $0.id == id }
    }

    /// The row is shown for exactly one selected palette, never for none or several.
    static func showsActions(selected: [UUID]) -> Bool { selected.count == 1 }

    /// The open path a double-click takes.
    static func open(_ id: UUID, model: YourLibraryModel, session: PaletteSession) { model.open(id, in: session) }

    /// The shared action (doc 10 2) on this saved palette: no palette is created.
    static func makeWallpaper(_ id: UUID, session: PaletteSession) { session.makeWallpaper(from: .yours(id)) }

    private func openButton(_ id: UUID) -> some View {
        Button { Self.open(id, model: model, session: session) } label: { Text("Open in Iterate").lineLimit(1).fixedSize() }
            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
            .fixedSize()
            .accessibilityHint(KShortcutHint.text("Return"))
    }

    private func wallpaperButton(_ id: UUID, name: String) -> some View {
        MakeWallpaperButton(paletteName: name) { Self.makeWallpaper(id, session: session) }
    }
}

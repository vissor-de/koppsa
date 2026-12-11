import KoppsaColor
import SwiftUI

/// The selected tone in the inspector (screen 10): its place and role, the name, a large swatch, coverage, rank
/// by area, LCH and hex, why Koppsa kept it, its neighbours in the image, then Lock tone and Drop.
struct ImageInspector: View {
    typealias M = KMetrics.Image
    let model: ImageDoorModel

    var body: some View {
        if let d = model.detail {
            VStack(alignment: .leading, spacing: M.inspectorGap) {
                VStack(alignment: .leading, spacing: M.inspectorTitleGap) {
                    Text(d.heading).textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    Text(d.name).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                let swatch = RoundedRectangle(cornerRadius: M.largeSwatchRadius, style: .continuous)
                swatch.fill(KTrackGradient.colour(d.colour))
                    .frame(height: M.largeSwatch)
                    .accessibilityHidden(true)
                VStack(spacing: M.rowGap) {
                    row("Coverage", d.coverage)
                    row("Rank by area", d.rank)
                    row("LCH", d.lch)
                    row("Hex", d.hex.lowercased())
                }
                Text(d.explanation).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(M.explainPadding)
                    .kCard(radius: M.explainRadius)
                VStack(alignment: .leading, spacing: M.neighbourLabelGap) {
                    Text("Neighbours in the image").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    HStack(spacing: M.neighbourGap) {
                        ForEach(Array(d.neighbours.enumerated()), id: \.offset) { _, c in
                            RoundedRectangle(cornerRadius: M.neighbourRadius, style: .continuous)
                                .fill(KTrackGradient.colour(c))
                                .frame(maxWidth: .infinity)
                                .frame(height: M.neighbourHeight)
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel("\(d.neighbours.count) neighbouring colours")
                }
                Spacer(minLength: 0)
                KActionRow(actions: [
                    KAction(d.locked ? "Unlock tone" : "Lock tone", icon: d.locked ? .lockOpen : .lock) {
                        Task { await model.toggleLock() }
                    },
                    KAction("Drop", icon: .trash, disabled: model.toneCount <= ImageDoorModel.toneRange.lowerBound) {
                        Task { await model.dropSelected() }
                    },
                ], style: KButtonStyle(kind: .ghost, size: .compact), spacing: M.actionsGap)
            }
        } else {
            ImageEmptyInspector(fileName: model.result?.file.name)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: 0)
            Text(value).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
        }
        .textStyle(KType.caption)
        .padding(.horizontal, M.rowPaddingX)
        .frame(height: M.rowHeight)
        .kWell(radius: M.rowRadius)
        .accessibilityElement(children: .combine)
    }
}

/// Audit 2, I70 (decided): with no tone selected (a click on the photo, Esc), the inspector says what to do, in
/// the empty inspector's style (WallpaperEmptyInspector: the caption, the heading, then a line).
struct ImageEmptyInspector: View {
    typealias M = KMetrics.Image
    let fileName: String?

    static let heading = "No tone selected"
    static let line = "Select a tone, or Pick spot to add one."

    var body: some View {
        VStack(alignment: .leading, spacing: M.inspectorGap) {
            VStack(alignment: .leading, spacing: M.inspectorTitleGap) {
                Text(fileName ?? "Image").textStyle(KType.caption).foregroundStyle(KColor.textHint).lineLimit(1)
                Text(Self.heading).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(Self.line).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

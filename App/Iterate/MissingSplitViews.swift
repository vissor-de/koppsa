import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import SwiftUI

// MARK: What's missing (screen 15)

/// The What's missing card under the lightness track: the header with its count and Close, then up to three
/// suggestions side by side, each with its swatch, name, reason, the palette with it added, Add and Try in place.
struct WhatsMissingCard: View {
    typealias M = KMetrics.Iterate
    let session: PaletteSession
    let model: WhatsMissingModel

    var body: some View {
        VStack(alignment: .leading, spacing: M.missingGap) {
            HStack {
                HStack(spacing: M.missingTitleGap) {
                    Icon(.sparkles, size: M.missingIcon).foregroundStyle(KColor.glowFrom)
                    Text("What’s missing").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(model.subtitle).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: KMetrics.Space.x8)
                CloseCircle(size: M.missingClose, label: "Close What’s missing") { session.closeWhatsMissing() }
            }
            .padding(.horizontal, M.missingInset)
            HStack(alignment: .top, spacing: M.suggestionGap) {
                ForEach(model.suggestions) { SuggestionCard(session: session, model: $0) }
            }
            Spacer(minLength: 0)
        }
        .padding(M.missingPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .kCard(radius: M.missingRadius)
    }
}

struct SuggestionCard: View {
    typealias M = KMetrics.Iterate

    /// "Try in place", and "Put back" while the suggestion is tried in place (D81).
    static func tryTitle(trying: Bool) -> String { trying ? "Put back" : "Try in place" }

    let session: PaletteSession
    let model: MissingSuggestionModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.suggestionRadius, style: .continuous)
        let swatch = RoundedRectangle(cornerRadius: M.suggestionSwatchRadius, style: .continuous)
        let trying = session.missingTryIndex == model.index
        VStack(alignment: .leading, spacing: M.suggestionGap) {
            HStack(alignment: .bottom) {
                Text(model.hex)
                Spacer(minLength: KMetrics.Space.x8)
                Text(model.lightness).opacity(M.suggestionValueOpacity)
            }
            .textStyle(KType.monoKey)
            .foregroundStyle(KTrackGradient.colour(model.ink))
            .padding(M.suggestionSwatchPadding)
            .frame(maxWidth: .infinity, minHeight: M.suggestionSwatchHeight, maxHeight: M.suggestionSwatchHeight,
                   alignment: .bottom)
            .background {
                swatch.fill(KTrackGradient.colour(model.colour))
            }
            Group {
                Text(model.name).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary).lineLimit(1)
                Text(model.reason).textStyle(KType.captionReason).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: M.reasonMinHeight, alignment: .topLeading)
                HStack(spacing: M.suggestionStripGap) {
                    ForEach(Array(model.strip.enumerated()), id: \.offset) { _, c in
                        Rectangle().fill(KTrackGradient.colour(c))
                    }
                }
                .frame(height: M.suggestionStripHeight)
                .clipShape(RoundedRectangle(cornerRadius: M.suggestionStripRadius, style: .continuous))
                .accessibilityHidden(true)
            }
            .padding(.horizontal, M.missingInset)
            HStack(spacing: M.suggestionButtonGap) {
                Button { session.addMissing(model.index) } label: {
                    Icon(.plus, size: KMetrics.Button.iconSize)
                    Text("Add")
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .small))
                // While trying, the same button puts the palette back (a second press), and says so (D81).
                Button { session.tryMissing(model.index) } label: {
                    if trying { Icon(.arrowBackUp, size: KMetrics.Button.iconSize) }
                    Text(Self.tryTitle(trying: trying))
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
                .accessibilityAddTraits(trying ? .isSelected : [])
            }
            .focusEffectDisabled()
        }
        .padding(M.suggestionPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            GeometryReader { geo in
                LinearGradient(stops: [.init(color: KColor.topicFieldTop, location: 0),
                                       .init(color: KColor.panelTop,
                                             location: min(1, M.suggestionFillDepth / max(geo.size.height, 1)))],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipShape(shape.inset(by: 1))
        }
        .kGradientStroke(shape, .card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(model.name) \(model.hex)")
    }
}

/// A ghost circle with a 17 px x (screens 15 and 57).
struct CloseCircle: View {
    let size: CGFloat
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(.x, size: KMetrics.Button.iconOnlyGlyph).foregroundStyle(KColor.textSecondary)
                .frame(width: size, height: size)
                .background(KGhostFill().clipShape(Circle().inset(by: 1)))
                .overlay(Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(KStateButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(label)
    }
}

// MARK: Split (screen 57)

/// The inspector while a tone splits: the two results, the mode, the palette before and after, Merge back and
/// Keep split.
struct SplitInspectorView: View {
    typealias M = KMetrics.Inspector
    let session: PaletteSession
    let model: SplitModel

    static let distanceSpec = KDialSpec(name: "Distance", range: Palette.splitDistanceRange, zero: 0,
                                        step: Palette.splitDistanceStep, format: KValueFormat(decimals: 2))

    var body: some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: M.titleGap) {
                    Text("Split").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    Text(model.title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: KMetrics.Space.x8)
                CloseCircle(size: M.splitClose, label: "Close split") { session.cancelSplit() }
            }
            HStack(spacing: M.splitGap) {
                ForEach(Array(model.results.enumerated()), id: \.offset) { _, c in
                    RoundedRectangle(cornerRadius: M.splitResultRadius, style: .continuous)
                        .fill(KTrackGradient.colour(c))
                        .frame(maxWidth: .infinity)
                        .frame(height: M.splitResultHeight)
                        .accessibilityLabel(NumberFormat.hex(c))
                }
            }
            VStack(alignment: .leading, spacing: M.splitGap) {
                Text("Split along").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                KSegmented("Split along", selection: Binding(get: { model.mode }, set: { session.setSplitMode($0) }),
                           options: SplitMode.allCases.map { ($0, $0.title) }, size: .compact)
                    .fixedSize()
            }
            // The Distance ruler (H10): 0 to 0.40 in steps of 0.01, its bar from one result to the other.
            KRuler(Self.distanceSpec, value: Binding(get: { model.distance }, set: { session.setSplitDistance($0) }),
                   bar: model.bar.count == 2 ? KTrackGradient.oklab(from: model.bar[0], to: model.bar[1]) : nil)
            VStack(alignment: .leading, spacing: M.splitGap) {
                Text("Palette before and after").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                HStack(spacing: M.splitGap) {
                    strip(model.before)
                    Icon(.arrowRight, size: M.splitArrow).foregroundStyle(KColor.textHint)
                    strip(model.after)
                }
                .accessibilityHidden(true)
            }
            Text(model.explanation).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(M.explainPadding)
                .kCard(radius: M.explainRadius)
            Spacer(minLength: 0)
            HStack(spacing: M.splitGap) {
                Button { session.cancelSplit() } label: { Text("Merge back") }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                Button { session.keepSplit() } label: {
                    Icon(.check, size: KMetrics.Button.iconSize)
                    Text("Keep split")
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .compact))
            }
            .focusEffectDisabled()
        }
    }

    private func strip(_ colours: [OKLCH]) -> some View {
        KSwatchStrip(colours: colours.map(KTrackGradient.colour), radius: M.splitStripRadius)
            .frame(width: M.splitStripWidth, height: M.splitStripHeight)
    }
}

// MARK: Origin pins (screen 13)

/// The tones' pins over the origin image, which fills its box from the centre: each pin at its place in the image.
struct OriginPins: View {
    typealias M = KMetrics.Inspector
    let pins: [ImagePin]
    let imageSize: CGSize

    var body: some View {
        GeometryReader { geo in
            let box = geo.size
            let w = max(imageSize.width, 1), h = max(imageSize.height, 1)
            let scale = max(box.width / w, box.height / h)
            let size = CGSize(width: w * scale, height: h * scale)
            let origin = CGPoint(x: (box.width - size.width) / 2, y: (box.height - size.height) / 2)
            ForEach(pins) { pin in
                Circle().fill(KTrackGradient.colour(pin.colour))
                    .overlay(Circle().strokeBorder(KColor.imagePinBorder, lineWidth: M.originPinBorder))
                    .frame(width: M.originPin, height: M.originPin)
                    .position(x: origin.x + pin.position.x * size.width, y: origin.y + pin.position.y * size.height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

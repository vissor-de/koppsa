import KoppsaEngine
import SwiftUI

/// The tones of Fuji dawn, as the design draws them on Controls and Iterate.
enum GalleryTones {
    static let fuji: [(id: String, name: String, hex: String)] = [
        ("snow", "Snow", "#efeeff"), ("sunrise", "Sunrise", "#fdaa24"), ("reed", "Reed", "#c85c2e"),
        ("fuji", "Fuji", "#1f40b6"), ("night", "Night", "#050d39"),
    ]

    static func track(_ axis: KTrackAxis) -> [KTrackTone] {
        fuji.compactMap { KTrackTone.from(id: $0.id, name: $0.name, hex: $0.hex, axis: axis) }
    }
}

/// Surfaces, strokes, dials, rulers, tracks and steppers in every state the design draws, in one appearance.
struct PartsSheet: View {
    let title: String
    let scheme: ColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x18) {
            Text(title).textStyle(KType.sectionTitle)
            SurfaceSpecimens()
            StrokeSpecimens()
            NestedSurfaces()
            DialSpecimens()
            RulerSpecimens()
            TrackSpecimens()
        }
        .padding(KMetrics.Panel.boardPadding.edgeInsets)
        .frame(width: 620, alignment: .leading)
        .kPanel(wash: .board)
        .background(KColor.bgWindow)
        .environment(\.colorScheme, scheme)
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).textStyle(KType.caption).foregroundStyle(KColor.textHint) }
}

/// Controls "Surfaces": four steps of charcoal, each swatch with the swatch stroke.
private struct SurfaceSpecimens: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
            Caption("Surfaces, swatch stroke")
            HStack(spacing: KMetrics.Space.x12) {
                swatch("Window", KColor.bgWindowToken)
                swatch("Panel", KColor.bgPanelToken)
                swatch("Card", KColor.bgCardToken)
                swatch("Control", KColor.bgControlToken)
            }
        }
    }

    private func swatch(_ name: String, _ token: ColorToken) -> some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
            RoundedRectangle(cornerRadius: KMetrics.Radius.swatch, style: .continuous).fill(token.color)
                .frame(height: KMetrics.Card.specimenHeight)
                .kSwatchStroke()
            Text(name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            Text(token.dark.css).textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Controls "Strokes": 1 px, visible on all four sides.
private struct StrokeSpecimens: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
            Caption("Strokes")
            HStack(spacing: KMetrics.Space.x12) {
                specimen("Panel", KMetrics.Card.specimenPanelRadius, .panel) {
                    LinearGradient(colors: [KColor.panelTop, KColor.bgPanel], startPoint: .top, endPoint: .bottom)
                }
                specimen("Card", KMetrics.Radius.card, .card) { KGradient.cardFill }
                specimen("Primary", KMetrics.Radius.card, .primary) { KGradient.primaryFill }
                specimen("Glow", KMetrics.Radius.card, .glow) { KGradient.glowFill }
            }
        }
    }

    private func specimen<Fill: View>(_ name: String, _ radius: CGFloat, _ stroke: KStroke,
                                      @ViewBuilder fill: () -> Fill) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
            fill().clipShape(shape.inset(by: 1))
                .frame(height: KMetrics.Card.specimenHeight)
                .kGradientStroke(shape, stroke)
            Text(name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A panel with a card and a well inside, showing the inner radius each passes on.
private struct NestedSurfaces: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
            Caption("Panel, card and well")
            KPanel {
                HStack(spacing: KMetrics.Space.x12) {
                    KCard {
                        InnerRadiusLabel(title: "Card 18, padding 16")
                    }
                    KCard(padding: KMetrics.Card.compactPadding) {
                        InnerRadiusLabel(title: "Card 18, padding 10")
                    }
                    KWell(radius: KMetrics.Track.radius) {
                        Text("Well").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: KMetrics.Track.height)
                    }
                }
            }
        }
    }
}

private struct InnerRadiusLabel: View {
    let title: String
    @Environment(\.kInnerRadius) private var inner

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x4) {
            Text(title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            Text("inner radius \(Int(inner ?? 0))").textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The Mood dials at the three drawn sizes, with the values each file shows.
private struct DialSpecimens: View {
    @State private var controls: [Double] = [0.24, 0.71]
    @State private var screen: [Double] = [0.09, 0.122, 0.77, 0]
    @State private var board: [Double] = [0.09, 0.122, 0.77, 0]

    private static let captions = [
        "Warmer to the right, cooler to the left", "From grey to full colour, clamped to sRGB",
        "Spreads or gathers the lightness range", "Mixes every tone toward the ground",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x14) {
            Caption("Mood dials: Controls 104, Iterate 88, Wheels 112")
            HStack(spacing: KMetrics.Space.x24) {
                KDial(.mood(.temperature), value: $controls[0], size: KMetrics.Dial.controls)
                KDial(.mood(.contrast), value: $controls[1], size: KMetrics.Dial.controls)
            }
            HStack(spacing: KMetrics.Space.x24) {
                ForEach(Array(DialState.Dial.allCases.enumerated()), id: \.offset) { i, dial in
                    KDial(.mood(dial), value: $screen[i], size: KMetrics.Dial.screen)
                }
            }
            HStack(spacing: KMetrics.Space.x12) {
                ForEach(Array(DialState.Dial.allCases.enumerated()), id: \.offset) { i, dial in
                    KCard(padding: KMetrics.Card.dialPadding) {
                        VStack(spacing: KMetrics.Card.dialGap) {
                            KDial(.mood(dial), value: $board[i], size: KMetrics.Dial.board)
                            Text(Self.captions[i]).textStyle(KType.captionLoose).foregroundStyle(KColor.textHint)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// Controls "Rulers" and the Wheels board's Stretch ruler.
private struct RulerSpecimens: View {
    @State private var lightness = 0.4313894614719276
    @State private var hue = 266.0
    @State private var stretch = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Ruler.stackGap) {
            Caption("Rulers")
            KRuler(.lightness, value: $lightness, bar: KTrackGradient.lightnessRuler(hue: 266))
            KRuler(.hue, value: $hue, bar: KTrackGradient.hueRuler)
            KRuler(.stretch, value: $stretch)
        }
    }
}

/// Controls "Tracks and steppers" and the Iterate lightness track.
private struct TrackSpecimens: View {
    @State private var lightness = GalleryTones.track(.lightness)
    @State private var hue = GalleryTones.track(.hue)
    @State private var selection: String? = "fuji"
    @State private var iterateSelection: String?
    @State private var tones = 5

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x18) {
            Caption("Tracks and steppers")
            KToneTrack(.lightness, tones: lightness, selection: $selection,
                       onChange: { id, v in set(&lightness, id, v) })
            KToneTrack(.hue, tones: hue, selection: $selection, onChange: { id, v in set(&hue, id, v) })
            HStack {
                Text("Tones").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                Spacer()
                KStepper(value: "\(tones)", size: .regular, decreaseLabel: "Fewer tones", increaseLabel: "More tones",
                         decrease: { tones = max(1, tones - 1) }, increase: { tones += 1 })
            }
            Caption("Iterate lightness track")
            KToneTrack(.lightness, tones: lightness, selection: $iterateSelection, style: .bars,
                       onChange: { id, v in set(&lightness, id, v) })
        }
    }

    private func set(_ tones: inout [KTrackTone], _ id: String, _ value: Double) {
        if let i = tones.firstIndex(where: { $0.id == id }) { tones[i].value = value }
    }
}

/// Wheels "Harmony wheel": triad on Fuji, 266°.
struct WheelSheet: View {
    let title: String
    let scheme: ColorScheme
    @State private var model = KHarmonyWheelModel(baseHue: 266, stretch: 1, structure: .triad)

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x18) {
            Text(title).textStyle(KType.sectionTitle)
            HStack(alignment: .center, spacing: KMetrics.Space.x32) {
                KHarmonyWheel(model: $model, handleColours: [RGBA(0x7290d6), RGBA(0xcd766e), RGBA(0x63a469)])
                KRuler(.stretch, value: $model.stretch)
                    .frame(width: 240)
            }
        }
        .padding(KMetrics.Panel.boardPadding.edgeInsets)
        .frame(width: 620, alignment: .leading)
        .kPanel(wash: .board)
        .background(KColor.bgWindow)
        .environment(\.colorScheme, scheme)
    }
}

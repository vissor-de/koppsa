import SwiftUI

extension KInsets {
    var edgeInsets: EdgeInsets { EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing) }
}

// MARK: Gradient stroke

/// The 1 px gradient strokes of doc 07 2.2, visible on all four sides, per appearance.
enum KStroke: Hashable, Sendable {
    /// Panels: 160°, white 15.5% top left, 7.5% at 30%, 6.5% at 65%, lilac 17.5% bottom right.
    case panel
    /// Cards and ghost buttons: top to bottom, 13.5% to 5.8%.
    case card
    /// Primary buttons and the active segment: top to bottom, 21.5% to 9.5%.
    case primary
    /// The glow (the Start and Topic fields): the glow gradient at 120°, interpolated in OKLCH. Never focus.
    case glow
    /// The wallpaper palette menu (screen 90): 160°, white 18%, 7% at 40%, lilac 22%.
    case wallpaperMenu

    func gradient(in size: CGSize) -> LinearGradient {
        switch self {
        case .panel: KGradient.panelStroke.linear(in: size)
        case .card: KGradient.cardStroke
        case .primary: KGradient.primaryStroke
        case .glow: KGradient.glow.linear(in: size)
        case .wallpaperMenu: KGradient.wallpaperMenuStroke.linear(in: size)
        }
    }
}

/// Strokes the shape's edge with a gradient, inside the edge as a CSS border-box border is.
struct KGradientStrokeModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let stroke: KStroke
    var width: CGFloat = KMetrics.Stroke.hairline

    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { geo in
                shape.strokeBorder(stroke.gradient(in: geo.size), lineWidth: width)
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    /// A reusable 1 px gradient stroke on any insettable shape.
    func kGradientStroke<S: InsettableShape>(_ shape: S, _ stroke: KStroke) -> some View {
        modifier(KGradientStrokeModifier(shape: shape, stroke: stroke))
    }

    /// The swatch stroke (Controls, Surfaces): 1 px swatch.stroke round a colour swatch.
    func kSwatchStroke(radius: CGFloat = KMetrics.Radius.swatch) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline)
            .allowsHitTesting(false))
    }
}

// MARK: Inner radius

extension EnvironmentValues {
    /// The radius a shape nested in the nearest panel or card should use: that container's radius minus its inset
    /// (the inner-radius rule). Nil outside a container.
    @Entry var kInnerRadius: CGFloat? = nil
}

// MARK: Panel

/// How strong the two top washes of a panel are.
enum KPanelWash: Hashable, Sendable {
    /// The app screens (02, 13, 44, 45): peach 7%, blue-grey 5%.
    case screen
    /// The brand boards (Controls, Wheels): peach 5%, blue-grey 3.5%.
    case board
    /// Screen 28's done dialog: peach 10%, blue-grey 8%.
    case dialog
    /// Screen 37's keyboard shortcuts sheet: peach 6%, blue-grey 5%.
    case sheet
    /// The sidebar, rail and inspector, and dialogs 22 and 35: the fill only.
    case none

    var peach: Color {
        switch self {
        case .screen: KColor.panelWashPeach
        case .board: KColor.panelWashPeachBoard
        case .dialog: KColor.panelWashPeachDialog
        case .sheet: KColor.panelWashPeachSheet
        case .none: .clear
        }
    }

    var blue: Color {
        switch self {
        case .screen: KColor.panelWashBlue
        case .board: KColor.panelWashBlueBoard
        case .dialog: KColor.panelWashBlueDialog
        case .sheet: KColor.panelWashBlue
        case .none: .clear
        }
    }
}

/// The panel's fill (doc 07 2.2): panel.top at the top to bg.panel at 200 px, plus the two washes:
/// `radial-gradient(520px 220px at 18% -60px, peach, transparent 70%)` and
/// `radial-gradient(520px 240px at 92% -80px, blue-grey, transparent 70%)`.
struct KPanelFill: View {
    var wash: KPanelWash = .screen

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(stops: [.init(color: KColor.panelTop, location: 0),
                                       .init(color: KColor.bgPanel,
                                             location: min(1, KMetrics.Panel.fillDepth / max(geo.size.height, 1)))],
                               startPoint: .top, endPoint: .bottom)
                // The washes overflow the panel (1040 wide, centred near its edges) and are only clipped when drawn:
                // a clip does not limit hit testing, so without this the main panel's washes, above the sidebar and
                // the toolbar row in z-order, took their clicks (F1).
                if wash != .none { washes(geo.size).allowsHitTesting(false) }
            }
        }
    }

    /// An ellipse of 2 x the radii, where SwiftUI's radius fraction 0.5 is the ellipse's edge, so 70% is 0.35.
    @ViewBuilder private func washes(_ size: CGSize) -> some View {
        EllipticalGradient(colors: [wash.peach, .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.35)
            .frame(width: KMetrics.Panel.washWidth, height: KMetrics.Panel.peachWashHeight)
            .position(x: size.width * KMetrics.Panel.peachWashX, y: KMetrics.Panel.peachWashY)
        EllipticalGradient(colors: [wash.blue, .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.35)
            .frame(width: KMetrics.Panel.washWidth, height: KMetrics.Panel.blueWashHeight)
            .position(x: size.width * KMetrics.Panel.blueWashX, y: KMetrics.Panel.blueWashY)
    }
}

extension View {
    /// A panel behind this view: the fill and washes, radius 20, and the 160° stroke on all four sides.
    func kPanel(radius: CGFloat = KMetrics.Panel.radius, wash: KPanelWash = .screen) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background { KPanelFill(wash: wash).clipShape(shape.inset(by: 1)) }
            .kGradientStroke(shape, .panel)
    }
}

/// A panel with its padding; content inside gets the inner radius (20 minus the padding).
struct KPanel<Content: View>: View {
    var radius: CGFloat = KMetrics.Panel.radius
    var padding: KInsets = KMetrics.Panel.screenPadding
    var wash: KPanelWash = .screen
    let content: Content

    init(radius: CGFloat = KMetrics.Panel.radius, padding: KInsets = KMetrics.Panel.screenPadding,
         wash: KPanelWash = .screen, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.padding = padding
        self.wash = wash
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.kInnerRadius, KMetrics.innerRadius(outer: radius, inset: padding.minimum))
            .padding(padding.edgeInsets)
            .kPanel(radius: radius, wash: wash)
    }
}

// MARK: Card

/// The card's fill: card.top at the top to bg.card at 56 px (screens 02 and 13, Wheels).
struct KCardFill: View {
    var depth: CGFloat = KMetrics.Card.fillDepth
    /// A clickable card's hover or press (KCardPressStyle) steps the fill (KInteraction).
    @Environment(\.kInteractionState) private var state
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let stops = KInteraction.fill(KInteraction.cardStops, state, scheme: KInteraction.Scheme(colorScheme),
                                      enabled: isEnabled) ?? KInteraction.cardStops
        GeometryReader { geo in
            LinearGradient(stops: [.init(color: stops[0].color, location: 0),
                                   .init(color: stops[1].color, location: min(1, depth / max(geo.size.height, 1)))],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

extension View {
    /// A card behind this view: the card fill, the radius, and the calm vertical stroke.
    func kCard(radius: CGFloat = KMetrics.Card.radius) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background { KCardFill().clipShape(shape.inset(by: 1)) }
            .kGradientStroke(shape, .card)
    }
}

/// A card with its padding; content inside gets the inner radius (the card's radius minus the padding).
struct KCard<Content: View>: View {
    var radius: CGFloat = KMetrics.Card.radius
    var padding: KInsets = KMetrics.Card.padding
    let content: Content

    init(radius: CGFloat = KMetrics.Card.radius, padding: KInsets = KMetrics.Card.padding,
         @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.kInnerRadius, KMetrics.innerRadius(outer: radius, inset: padding.minimum))
            .padding(padding.edgeInsets)
            .kCard(radius: radius)
    }
}

// MARK: Well

extension View {
    /// A well behind this view (tracks and rulers): well fill and a 1 px well.line border.
    func kWell(radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(KColor.well, in: shape)
            .overlay(shape.strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline).allowsHitTesting(false))
    }
}

/// A well with fixed height and radius around its content.
struct KWell<Content: View>: View {
    let radius: CGFloat
    let content: Content

    init(radius: CGFloat, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.content = content()
    }

    var body: some View { content.kWell(radius: radius) }
}

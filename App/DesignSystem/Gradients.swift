import KoppsaColor
import SwiftUI

/// A CSS `linear-gradient(<angle>deg, …)`: the gradient line runs through the centre at the CSS angle (0° points
/// up, clockwise) and is long enough that the corners get the first and last stops, as CSS defines it.
struct CSSLinearGradient: Sendable {
    let angle: Double
    let stops: [Gradient.Stop]

    func points(in size: CGSize) -> (start: UnitPoint, end: UnitPoint) {
        guard size.width > 0, size.height > 0 else { return (.top, .bottom) }
        let a = angle * .pi / 180
        let dx = sin(a), dy = -cos(a)
        let half = (abs(size.width * dx) + abs(size.height * dy)) / 2
        let cx = size.width / 2, cy = size.height / 2
        return (UnitPoint(x: (cx - dx * half) / size.width, y: (cy - dy * half) / size.height),
                UnitPoint(x: (cx + dx * half) / size.width, y: (cy + dy * half) / size.height))
    }

    func linear(in size: CGSize) -> LinearGradient {
        let p = points(in: size)
        return LinearGradient(stops: stops, startPoint: p.start, endPoint: p.end)
    }
}

enum KGradient {
    /// Panel stroke, 160°: white 15.5% top left, 7.5% at 30%, 6.5% at 65%, lilac 17.5% bottom right.
    static let panelStroke = CSSLinearGradient(angle: 160, stops: [
        .init(color: KColor.panelStrokeStartToken.color, location: 0),
        .init(color: KColor.panelStrokeSide1Token.color, location: 0.30),
        .init(color: KColor.panelStrokeSide2Token.color, location: 0.65),
        .init(color: KColor.panelStrokeEndToken.color, location: 1),
    ])

    /// The Harmony door's controls card (screen 12b), 160°: white 13%, 6% at 40%, lilac 16%.
    static let harmonyCardStroke = CSSLinearGradient(angle: 160, stops: [
        .init(color: KColor.harmonyCardStrokeStartToken.color, location: 0),
        .init(color: KColor.harmonyCardStrokeMidToken.color, location: 0.40),
        .init(color: KColor.harmonyCardStrokeEndToken.color, location: 1),
    ])

    /// The wallpaper palette menu (screen 90): fill #232427 to #1c1d20, stroke 160° white 18%, 7% at 40%, lilac 22%.
    static let wallpaperMenuFill = LinearGradient(colors: [KColor.wallpaperMenuTopToken.color,
                                                           KColor.wallpaperMenuBottomToken.color],
                                                  startPoint: .top, endPoint: .bottom)
    static let wallpaperMenuStroke = CSSLinearGradient(angle: 160, stops: [
        .init(color: KColor.wallpaperMenuStrokeStartToken.color, location: 0),
        .init(color: KColor.wallpaperMenuStrokeMidToken.color, location: 0.40),
        .init(color: KColor.wallpaperMenuStrokeEndToken.color, location: 1),
    ])

    /// Card and ghost stroke, top to bottom 13.5% to 5.8%.
    static let cardStroke = LinearGradient(colors: [KColor.cardStrokeTopToken.color, KColor.cardStrokeBottomToken.color],
                                           startPoint: .top, endPoint: .bottom)
    /// Primary stroke, top to bottom 21.5% to 9.5%.
    static let primaryStroke = LinearGradient(colors: [KColor.primaryStrokeTopToken.color,
                                                       KColor.primaryStrokeBottomToken.color],
                                              startPoint: .top, endPoint: .bottom)
    static let primaryFill = LinearGradient(colors: [KColor.primaryTop, KColor.primaryBottom], startPoint: .top, endPoint: .bottom)
    static let ghostFill = LinearGradient(colors: [KColor.ghostTop, KColor.bgCard], startPoint: .top, endPoint: .bottom)
    static let glowFill = LinearGradient(colors: [KColor.glowFillTop, KColor.glowFillBottom], startPoint: .top, endPoint: .bottom)
    static let cardFill = LinearGradient(colors: [KColor.cardTop, KColor.bgCard], startPoint: .top, endPoint: .bottom)

    /// `linear-gradient(in oklch 120deg, glow.from, glow.to)`: SwiftUI interpolates in sRGB, so the OKLCH path is
    /// sampled into 17 stops (hue the shorter way round, as CSS does), per appearance.
    static let glow = CSSLinearGradient(angle: 120, stops: glowStops(samples: 17))

    static func glowStops(samples: Int) -> [Gradient.Stop] {
        let dark = oklchSamples(KColor.glowFromToken.dark, KColor.glowToToken.dark, samples)
        let light = oklchSamples(KColor.glowFromToken.light, KColor.glowToToken.light, samples)
        return (0..<samples).map { i in
            let token = ColorToken(name: "glow.\(i)", dark: dark[i], light: light[i])
            return Gradient.Stop(color: token.color, location: Double(i) / Double(samples - 1))
        }
    }

    /// OKLCH from one colour to another in n samples; hue the shorter way round, or the longer (`longer hue`).
    static func oklchSamples(_ from: RGBA, _ to: RGBA, _ n: Int, longerHue: Bool = false) -> [RGBA] {
        let a = OKLCH(RGB(r: Double(from.r) / 255, g: Double(from.g) / 255, b: Double(from.b) / 255))
        let b = OKLCH(RGB(r: Double(to.r) / 255, g: Double(to.g) / 255, b: Double(to.b) / 255))
        var dh = Hue.difference(from: a.h, to: b.h)
        if longerHue { dh = dh > 0 ? dh - 360 : dh + 360 }
        return (0..<n).map { i in
            let t = Double(i) / Double(n - 1)
            let c = OKLCH(L: a.L + (b.L - a.L) * t, C: a.C + (b.C - a.C) * t, h: Hue.normalised(a.h + dh * t))
            let e = c.mapped(to: .sRGB).encoded(in: .sRGB)
            func byte(_ v: Double) -> UInt8 { UInt8((min(max(v.finiteOrZero, 0), 1) * 255).rounded()) }
            return RGBA(r: byte(e.r), g: byte(e.g), b: byte(e.b), a: 1)
        }
    }
}

/// The design's glow ring (1 px, glow.from to glow.to at 120°) on the few things the screens draw with it: icon
/// discs, toasts, the update and library pills, the Start and Topic fields, Describe it's bar and the glow button
/// (Shuffle unlocked). Never a focus ring or a control's outline otherwise; `ControlOutlineTests` keeps the list.
struct KGlowBorder<S: InsettableShape>: View {
    let shape: S
    var body: some View { GradientBorder(shape: shape, gradient: KGradient.glow) }
}

/// Draws a CSS gradient border of 1 px inside any inset shape.
struct GradientBorder<S: InsettableShape>: View {
    let shape: S
    let gradient: CSSLinearGradient
    var width: CGFloat = KMetrics.Stroke.hairline

    var body: some View {
        GeometryReader { geo in
            shape.strokeBorder(gradient.linear(in: geo.size), lineWidth: width)
        }
        .allowsHitTesting(false)
    }
}

extension KGradient {
    /// The selected sidebar and rail item (screens 02, 13, 44, 50): top to bottom.
    static let navSelectedFill = LinearGradient(colors: [KColor.navSelectedTop, KColor.navSelectedBottom],
                                                startPoint: .top, endPoint: .bottom)
}

extension KGradient {
    /// The Harmony door's ring: `conic-gradient(in oklch longer hue, …)` from the top, each leg sampled in OKLCH.
    static let harmonyRing: AngularGradient = {
        let stops = KColor.harmonyRingStops
        let legs = stops.count - 1
        let perLeg = 24
        var out = [Gradient.Stop]()
        for leg in 0..<legs {
            let samples = oklchSamples(stops[leg], stops[leg + 1], perLeg + 1, longerHue: true)
            for (i, c) in samples.enumerated() where leg == 0 || i > 0 {
                out.append(.init(color: c.color, location: (Double(leg) + Double(i) / Double(perLeg)) / Double(legs)))
            }
        }
        return AngularGradient(stops: out, center: .center, startAngle: .degrees(-90), endAngle: .degrees(270))
    }()
}

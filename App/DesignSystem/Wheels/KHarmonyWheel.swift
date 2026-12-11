import CoreText
import KoppsaColor
import KoppsaEngine
import SwiftUI

/// Harmony wheel logic, kept apart from the view: where each handle sits, turning the base hue, and stretching the
/// structure by dragging a handle. Hue offsets and the stretch range come from the engine.
struct KHarmonyWheelModel: Sendable, Hashable {
    var baseHue: Double
    var stretch: Double
    var structure: HarmonyStructure

    /// One arrow press turns the base hue by 1% of the circle (the engine defines no step).
    static let hueStep = 3.6

    /// Each handle's hue, as the engine places it: base + offset x stretch.
    var handleHues: [Double] { structure.offsets.map { Hue.normalised(baseHue + $0 * stretch) } }

    mutating func turn(by degrees: Double) { baseHue = Hue.normalised(baseHue + degrees) }

    /// C64: the scroll wheel turns the base hue one arrow step per wheel step (up turns clockwise).
    mutating func scroll(steps: Double) { turn(by: steps * Self.hueStep) }

    /// C64: a typed base hue, "210" or "210°", wrapped into 0..<360; nil for anything else.
    static func parseHue(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces)
        let digits = t.hasSuffix("°") ? String(t.dropLast()).trimmingCharacters(in: .whitespaces) : t
        guard !digits.isEmpty, let v = Double(digits), v.isFinite else { return nil }
        return Hue.normalised(v)
    }

    /// Sets the base hue from typed text; false (nothing changed) when it is not a hue.
    @discardableResult mutating func setHue(_ text: String) -> Bool {
        guard let h = Self.parseHue(text) else { return false }
        baseHue = h
        return true
    }

    /// Dragging handle `index` (not the base) to `hue`: the stretch that puts the handle nearest the pointer,
    /// within the engine's range, choosing among full turns the one closest to the current stretch.
    mutating func drag(handle index: Int, to hue: Double) {
        // The index first (audit 1, S4): a structure with fewer handles may come in during a drag.
        guard index > 0, structure.offsets.indices.contains(index) else { return }
        let offset = structure.offsets[index]
        guard offset != 0 else { return }
        let diff = hue - baseHue
        let range = HarmonySettings.stretchRange
        var best = stretch
        var bestDistance = Double.infinity
        for k in -2...2 {
            let s = min(max((diff + 360 * Double(k)) / offset, range.lowerBound), range.upperBound)
            let landed = Hue.normalised(baseHue + offset * s)
            let miss = abs(Hue.difference(from: landed, to: hue))
            let distance = miss * 1000 + abs(s - stretch)
            if distance < bestDistance {
                bestDistance = distance
                best = s
            }
        }
        stretch = best
    }

    /// A point's place on a wheel of a given size, in degrees (0 up, clockwise).
    static func hue(at point: CGPoint, size: CGFloat) -> Double {
        KWheelRenderer.hue(at: point, centre: CGPoint(x: size / 2, y: size / 2))
    }
}

/// The harmony wheel (Wheels "Harmony wheel", screens 12 and 39 to 43): the hue ring from KoppsaColor, 36 ticks,
/// the inner disk with the base hue and its arrow keys, and one handle per structure slot (the base larger).
///
/// Turn the wheel (drag anywhere but a handle, or the left and right arrow keys) to move every handle together;
/// drag a handle other than the base to stretch the structure. `onChange` follows every move; `onCommit` runs when
/// a drag or key run ends.
struct KHarmonyWheel: View {
    typealias M = KMetrics.Wheel

    /// Where the wheel's parts sit at one drawn size.
    struct Geometry: Hashable, Sendable {
        let size: CGFloat
        let ringInner: CGFloat
        let handleRadius: CGFloat
        let baseHandle: CGFloat
        let handle: CGFloat
        let tickFrom: CGFloat
        let tickLong: CGFloat
        let tickShort: CGFloat
        let keysTop: CGFloat
        let value: TextStyle
        /// The drawing's size over the design's: the parts drawn in fixed sizes (the disk's gap and caption, the
        /// keycaps, the tick width) follow it, so the wheel is drawn at the size it is shown, never scaled.
        var k: CGFloat = 1
        /// How the wheel is drawn: the Wheels board's, or the Harmony door's (screen 12b).
        var look: Look = .board
        /// The door's wheel diameter D (its outer hairline's box); `size` is its slot, D and the degree labels.
        var diameter: CGFloat = 0

        enum Look: Hashable, Sendable { case board, door }

        /// This geometry drawn `factor` times as large: every length and the hue's type, exactly, so the ring,
        /// ticks, handles and text are drawn sharp at their final size (no scaleEffect, no bitmap scaled up).
        func scaled(_ factor: CGFloat) -> Geometry {
            guard factor != 1 else { return self }
            return Geometry(size: size * factor, ringInner: ringInner * factor, handleRadius: handleRadius * factor,
                            baseHandle: baseHandle * factor, handle: handle * factor, tickFrom: tickFrom * factor,
                            tickLong: tickLong * factor, tickShort: tickShort * factor, keysTop: keysTop * factor,
                            value: value.scaled(factor), k: k * factor, look: look, diameter: diameter * factor)
        }

        /// How far the drawing reaches from the centre: the ring's edge, or a handle's edge if it reaches further.
        var reach: CGFloat {
            guard look == .board else { return max(doorReach.width, doorReach.height) }
            return max(size / 2, handleRadius + max(baseHandle, handle) / 2)
        }

        // MARK: The Harmony door (screen 12b)

        typealias W = KMetrics.HarmonyWheel
        /// The degree labels: mono 10 at every size.
        static let labelStyle = KType.mono10
        static var labelWidth: CGFloat { W.labels.map { labelStyle.width($0.text) }.max() ?? 0 }
        static var labelHeight: CGFloat { labelStyle.lineHeightPoints }

        /// The door's radius `r` of the design's 500 at this wheel's diameter.
        func r(_ r: CGFloat) -> CGFloat { r * diameter / W.designDiameter }

        /// How far the door's whole drawing reaches from the centre, across and down: the outer hairline, the
        /// handles with their rings and halos at any angle, and the degree labels outside r 248 (90 and 270 reach
        /// out sideways, 0 and 180 up and down).
        var doorReach: CGSize {
            let hairline = r(W.outerHairline) + W.hairline / 2
            let handles = handleRadius + baseHandle / 2 + W.haloGap + W.haloWidth / 2
            let across = r(W.labelRadius) + Self.labelWidth
            let down = r(W.labelRadius) + Self.labelHeight / 2
            return CGSize(width: max(hairline, handles, across, diameter / 2),
                          height: max(hairline, handles, down, diameter / 2))
        }

        /// The door's wheel at diameter D: radii from the design's 500, its slot square and wide enough for the
        /// labels on both sides, so the wheel's centre is the slot's.
        static func door(diameter d: CGFloat) -> Geometry {
            let k = d / W.designDiameter
            var g = Geometry(size: d, ringInner: W.ringInner * k, handleRadius: W.handleRadius * k,
                             baseHandle: 2 * W.baseHandle * k, handle: 2 * W.handle * k, tickFrom: W.tickFrom * k,
                             tickLong: (W.tickLongTo - W.tickFrom) * k, tickShort: (W.tickShortTo - W.tickFrom) * k,
                             keysTop: W.keysTop, value: KType.wheelValueDoor, look: .door, diameter: d)
            let reach = g.doorReach
            g = Geometry(size: 2 * max(reach.width, reach.height), ringInner: g.ringInner, handleRadius: g.handleRadius,
                         baseHandle: g.baseHandle, handle: g.handle, tickFrom: g.tickFrom, tickLong: g.tickLong,
                         tickShort: g.tickShort, keysTop: g.keysTop, value: g.value, look: .door, diameter: d)
            return g
        }

        /// The largest door wheel whose whole drawing fits a square slot `side` across.
        static func door(fitting side: CGFloat) -> Geometry {
            guard side > 0 else { return door(diameter: 0) }
            // The labels reach r 248 of 500 plus their width: side = 2 (0.496 D + w) when they reach furthest.
            let labels = (side / 2 - labelWidth) / (W.labelRadius / W.designDiameter)
            var d = max(0, min(side, labels))
            // Rounding in the measurement: step down until it fits.
            while d > 0, door(diameter: d).size > side + 0.001 { d -= 0.5 }
            return door(diameter: d)
        }

        /// The door at the design's D 500.
        static var doorDesign: Geometry { door(diameter: W.designDiameter) }

        /// The Wheels board: 300 across.
        static let board = Geometry(size: M.size, ringInner: M.ringInner, handleRadius: M.handleRadius,
                                    baseHandle: M.baseHandle, handle: M.handle, tickFrom: M.tickFrom,
                                    tickLong: M.tickLong, tickShort: M.tickShort, keysTop: M.keysTop,
                                    value: KType.wheelValue)
    }

    @Binding var model: KHarmonyWheelModel
    /// The tone colour shown in each handle, in the structure's order.
    let handleColours: [RGBA]
    var geometry: Geometry = .board
    var onCommit: (KHarmonyWheelModel) -> Void = { _ in }
    /// The structure's name under the door's value ("base hue, triad").
    var structureName: (HarmonyStructure) -> String = { $0.rawValue }

    @State private var drag: DragState?
    @State private var keyRun = false
    /// C64: the base hue typed in place of its value; nil while not typing.
    @State private var typed: String?
    @FocusState private var fieldFocused: Bool
    @FocusState private var wheelFocused: Bool
    /// A scroll run is under way, to commit once when it ends.
    @State private var scrollRun = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    private enum DragState: Equatable {
        case turning(lastHue: Double)
        case handle(Int)
    }

    private var G: Geometry { geometry }

    var body: some View {
        drawing
        .frame(width: G.size, height: G.size)
        // Audit 2, I58: the focus ring round the wheel when it has the keys.
        .overlay { if wheelFocused { FocusBorder(shape: Circle()).allowsHitTesting(false) } }
        .contentShape(Circle())
        .gesture(dragGesture)
        // C64: the scroll wheel turns the base hue; one history change per scroll run.
        .kScrollWheel { input in
            if input.steps != 0 {
                scrollRun = true
                model.scroll(steps: input.steps)
            }
            if input.ended && scrollRun {
                scrollRun = false
                onCommit(model)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($wheelFocused)
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat, .up]) { press in
                KControlKeys.mark()
            if press.phase == .up {
                if keyRun { onCommit(model) }
                keyRun = false
            } else {
                keyRun = true
                model.turn(by: press.key == .rightArrow ? KHarmonyWheelModel.hueStep : -KHarmonyWheelModel.hueStep)
            }
            return .handled
        }
        // Audit 4, A26: Return, or a digit, on the focused wheel types an exact base hue, as a click on the digits.
        .onKeyPress(.return) {
            guard canType, typed == nil else { return .ignored }
            beginTyping()
            return .handled
        }
        .onKeyPress(characters: .decimalDigits, phases: .down) { press in
            guard canType, typed == nil else { return .ignored }
            beginTyping(press.characters)
            return .handled
        }
        // While typing, the field is VoiceOver's; otherwise the wheel is one adjustable element.
        .accessibilityElement(children: typed == nil ? .ignore : .contain)
        .accessibilityLabel(Self.spokenLabel(model.structure.rawValue))
        .accessibilityValue("\(Int(model.baseHue.rounded()))°")
        .accessibilityAction(named: "Type a base hue") { beginTyping() }
        .accessibilityAdjustableAction { direction in
            model.turn(by: direction == .increment ? KHarmonyWheelModel.hueStep : -KHarmonyWheelModel.hueStep)
            onCommit(model)
        }
    }

    @ViewBuilder private var drawing: some View {
        switch G.look {
        case .board:
            ZStack {
                if let ring = KWheelRenderer.shared.ring(diameter: G.size, scale: displayScale, scheme: scheme) {
                    Image(decorative: ring, scale: displayScale)
                        .resizable()
                        .frame(width: G.size, height: G.size)
                }
                disk
                ticks
                ForEach(Array(model.handleHues.enumerated()), id: \.offset) { i, hue in
                    handle(i, hue)
                }
            }
        case .door:
            ZStack {
                let outer = 2 * G.r(W.ringOuter)
                if let ring = KWheelRenderer.shared.ring(diameter: outer, inner: G.r(W.ringInner), scale: displayScale,
                                                         scheme: scheme) {
                    // The ring's bitmap is rendered at its shown size and pixel density: one pixel per pixel.
                    Image(decorative: ring, scale: displayScale)
                        .resizable()
                        .frame(width: outer, height: outer)
                }
                KHarmonyDoorWheelDrawing(geometry: G, hues: model.handleHues, colours: doorHandleColours)
                doorCentre
            }
        }
    }

    typealias W = KMetrics.HarmonyWheel

    /// Each handle's tone colour; a missing one is its hue at the ring's colour, never grey.
    private var doorHandleColours: [Color] {
        model.handleHues.enumerated().map { i, hue in
            if i < handleColours.count { return handleColours[i].color }
            let c = KWheelRenderer.colour(hue: hue)
            func byte(_ v: Double) -> UInt8 { UInt8((min(max(v.finiteOrZero, 0), 1) * 255).rounded()) }
            return RGBA(r: byte(Double(c.r)), g: byte(Double(c.g)), b: byte(Double(c.b)), a: 1).color
        }
    }

    /// The door's centre: the value, "base hue, <structure>" and the arrow keycaps (screen 12b).
    private var doorCentre: some View {
        VStack(spacing: W.centreGap) {
            hueValue
            Text("base hue, \(structureName(model.structure).lowercased())").textStyle(KType.caption)
                .foregroundStyle(KColor.textSecondary)
                .lineLimit(1)
            HStack(spacing: W.keysGap) {
                Keycap(modifiers: [], key: "←", colour: KColor.textSecondary, paddingX: W.keyPaddingX)
                Keycap(modifiers: [], key: "→", colour: KColor.textSecondary, paddingX: W.keyPaddingX)
            }
            .padding(.top, W.keysTop - W.centreGap)
        }
        .frame(width: 2 * G.r(W.disc) * W.centreWidthFraction)
    }

    private var disk: some View {
        let d = 2 * G.ringInner
        // radial-gradient(circle at 50% 30%, …): the default size reaches the farthest corner of the box.
        let far = hypot(d / 2, d * (1 - M.diskGradientCentreY))
        return VStack(spacing: M.diskGap * G.k) {
            hueValue
            Text("base hue").textStyle(KType.caption.scaled(G.k)).foregroundStyle(KColor.textSecondary)
            HStack(spacing: KMetrics.Space.x6 * G.k) {
                Keycap(modifiers: [], key: "←", scale: G.k)
                Keycap(modifiers: [], key: "→", scale: G.k)
            }
            .padding(.top, G.keysTop)
        }
        .frame(width: d, height: d)
        .background(Circle().fill(RadialGradient(
            colors: [KColor.wheelDiskCentreToken.color(scheme), KColor.wheelDiskEdgeToken.color(scheme)],
            center: UnitPoint(x: 0.5, y: M.diskGradientCentreY), startRadius: 0, endRadius: far)))
        // box-shadow: inset 0 0 0 1px
        .overlay(Circle().strokeBorder(KColor.wheelDiskStroke, lineWidth: KMetrics.Stroke.hairline))
    }

    /// C64: the base hue; a click types a value in its place (Return sets it, esc leaves it), and keys go back to
    /// the wheel after. The digits are centred on the wheel by their ink, the degree sign hangs 1 right of the last
    /// digit, its top at the digits' cap height, outside the centring (KWheelValueLayout); typing keeps the rule.
    @ViewBuilder private var hueValue: some View {
        if let typed {
            let digits = typed.hasSuffix("°") ? String(typed.dropLast()) : typed
            KWheelValueLayout(digits: digits, style: G.value, field: true) {
                TextField("", text: Binding(get: { typed }, set: { self.typed = $0 }))
                    .textFieldStyle(.plain)
                    .textStyle(G.value)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(KColor.textPrimary)
                    .frame(width: G.look == .door ? 2 * G.r(W.guide) : G.ringInner)
                    .focused($fieldFocused)
                    .onSubmit {
                        if model.setHue(typed) { onCommit(model) }
                        endTyping()
                    }
                    .onExitCommand { endTyping() }
                    .onChange(of: fieldFocused) { _, now in if !now { self.typed = nil } }
                    .accessibilityLabel("Base hue in degrees")
                degree
            }
        } else {
            let digits = "\(Int(model.baseHue.rounded()))"
            KWheelValueLayout(digits: digits, style: G.value, field: false) {
                Text(digits).textStyle(G.value).foregroundStyle(KColor.textPrimary)
                degree
            }
            .contentShape(Rectangle())
            .onTapGesture { beginTyping() }
            .help("Type a base hue")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(digits)°")
        }
    }

    private var degree: some View {
        Text("°").textStyle(G.value).foregroundStyle(KColor.textPrimary).fixedSize().accessibilityHidden(true)
    }

    /// Audit 4, A26: the label names the wheel and its structure; the hue is its value, said once.
    nonisolated static func spokenLabel(_ structure: String) -> String { "Hue wheel, \(structure)" }

    /// The door's wheel has the value field (the board's does not).
    private var canType: Bool { if case .door = G.look { true } else { false } }

    /// The value field opens on the digits, or on a first typed digit.
    private func beginTyping(_ start: String? = nil) {
        guard canType else { return }
        typed = start ?? "\(Int(model.baseHue.rounded()))"
        DispatchQueue.main.async { fieldFocused = true }
    }

    private func endTyping() {
        typed = nil
        wheelFocused = true
    }

    private var ticks: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<M.tickCount {
                let a = Double(i) * 360 / Double(M.tickCount) * .pi / 180
                let len = i % 3 == 0 ? G.tickLong : G.tickShort
                var line = Path()
                line.move(to: CGPoint(x: c.x + G.tickFrom * sin(a), y: c.y - G.tickFrom * cos(a)))
                line.addLine(to: CGPoint(x: c.x + (G.tickFrom + len) * sin(a), y: c.y - (G.tickFrom + len) * cos(a)))
                context.stroke(line, with: .color(KColor.wheelTickToken.color(scheme)), lineWidth: M.tickWidth * G.k)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func handle(_ i: Int, _ hue: Double) -> some View {
        let size = i == 0 ? G.baseHandle : G.handle
        let a = hue * .pi / 180
        let colour = i < handleColours.count ? handleColours[i].color : KColor.bgControl
        return Circle().fill(colour)
            // Group 6 (C72, F61): 1 px in the subtle border token, no dark outline in light mode.
            .overlay(Circle().strokeBorder(KColor.handleBorderToken.color, lineWidth: KMetrics.Stroke.hairline))
            .frame(width: size, height: size)
            .position(x: G.size / 2 + G.handleRadius * sin(a), y: G.size / 2 - G.handleRadius * cos(a))
            .allowsHitTesting(false)
    }

    /// Which handle (other than the base) is under a point, if any.
    private func handleIndex(at p: CGPoint) -> Int? {
        for (i, hue) in model.handleHues.enumerated().reversed() where i > 0 {
            let a = hue * .pi / 180
            let c = CGPoint(x: G.size / 2 + G.handleRadius * sin(a), y: G.size / 2 - G.handleRadius * cos(a))
            if hypot(p.x - c.x, p.y - c.y) <= G.handle / 2 { return i }
        }
        return nil
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { g in
                let hue = KHarmonyWheelModel.hue(at: g.location, size: G.size)
                switch drag {
                case nil:
                    // Audit 2, I86: dragging the wheel gives it the keys, with its ring.
                    wheelFocused = true
                    if let i = handleIndex(at: g.startLocation) {
                        drag = .handle(i)
                        model.drag(handle: i, to: hue)
                    } else {
                        let start = KHarmonyWheelModel.hue(at: g.startLocation, size: G.size)
                        model.turn(by: Hue.difference(from: start, to: hue))
                        drag = .turning(lastHue: hue)
                    }
                case .turning(let last):
                    model.turn(by: Hue.difference(from: last, to: hue))
                    drag = .turning(lastHue: hue)
                case .handle(let i):
                    model.drag(handle: i, to: hue)
                }
            }
            .onEnded { _ in
                drag = nil
                onCommit(model)
            }
    }
}

/// The Harmony door's wheel drawing (screen 12b), in vectors at the size it is shown: the gradient hairlines at
/// r 213, 236 and 165.5, the tick ring, the degree labels outside it, the centre disc with its dashed guide, a spoke
/// to each handle in its tone, and the handles with their rings and halos. No line joins the handles.
struct KHarmonyDoorWheelDrawing: View {
    typealias W = KMetrics.HarmonyWheel
    let geometry: KHarmonyWheel.Geometry
    let hues: [Double]
    let colours: [Color]

    var body: some View {
        Canvas { context, size in
            let G = geometry
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            func point(_ degrees: Double, _ r: CGFloat) -> CGPoint {
                let a = degrees * .pi / 180
                return CGPoint(x: c.x + r * sin(a), y: c.y - r * cos(a))
            }
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
            // The hairlines' gradients across each circle's box: the inner one top left to bottom right, the outer
            // one top right to bottom left.
            func inner(_ r: CGFloat) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: [
                    .init(color: KColor.harmonyHairlinePeach.opacity(W.innerFromOpacity), location: 0),
                    .init(color: KColor.harmonyHairlineInnerMid, location: 0.5),
                    .init(color: KColor.glowTo.opacity(W.innerToOpacity), location: 1),
                ]), startPoint: CGPoint(x: c.x - r, y: c.y - r), endPoint: CGPoint(x: c.x + r, y: c.y + r))
            }
            func outer(_ r: CGFloat) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: [
                    .init(color: KColor.glowTo.opacity(W.outerOpacity), location: 0),
                    .init(color: KColor.harmonyHairlineOuterMid, location: 0.5),
                    .init(color: KColor.harmonyHairlinePeach.opacity(W.outerOpacity), location: 1),
                ]), startPoint: CGPoint(x: c.x + r, y: c.y - r), endPoint: CGPoint(x: c.x - r, y: c.y + r))
            }
            context.stroke(circle(G.r(W.innerHairline)), with: inner(G.r(W.innerHairline)), lineWidth: W.hairline)
            context.stroke(circle(G.r(W.outerHairline)), with: outer(G.r(W.outerHairline)), lineWidth: W.hairline)

            // Ticks every 5 degrees, long every 30.
            for deg in stride(from: 0, to: 360, by: W.tickStep) {
                let long = deg % W.tickLongEvery == 0
                var line = Path()
                line.move(to: point(Double(deg), G.r(W.tickFrom)))
                line.addLine(to: point(Double(deg), G.r(long ? W.tickLongTo : W.tickShortTo)))
                context.stroke(line, with: .color(long ? KColor.harmonyTickMajor : KColor.harmonyTickMinor),
                               style: StrokeStyle(lineWidth: W.tickWidth, lineCap: .round))
            }

            // The degree labels outside the outer hairline: 0 and 180 centred on r 248, 90 and 270 starting there.
            for label in W.labels {
                let text = context.resolve(Text(label.text).font(KHarmonyWheel.Geometry.labelStyle.font)
                    .foregroundStyle(KColor.textHint))
                let at = point(Double(label.degrees), G.r(W.labelRadius))
                let anchor: UnitPoint = switch label.degrees {
                case 90: .leading
                case 270: .trailing
                default: .center
                }
                context.draw(text, at: at, anchor: anchor)
            }

            // The centre disc, its hairline and the dashed guide.
            let disc = G.r(W.disc)
            context.fill(circle(disc), with: .radialGradient(
                Gradient(colors: [KColor.harmonyDiscCentre, KColor.harmonyDiscEdge]),
                center: CGPoint(x: c.x, y: c.y - disc + 2 * disc * W.discGradientCentreY),
                startRadius: 0, endRadius: 2 * disc * W.discGradientRadius))
            context.stroke(circle(disc), with: .color(KColor.harmonyDiscStroke), lineWidth: W.hairline)
            context.stroke(circle(G.r(W.discHairline)), with: outer(G.r(W.discHairline)), lineWidth: W.hairline)
            context.stroke(circle(G.r(W.guide)), with: .color(KColor.harmonyGuide),
                           style: StrokeStyle(lineWidth: W.hairline, dash: W.guideDash))

            // A spoke to each handle, from the disc's edge to 4 before the handle.
            for (i, hue) in hues.enumerated() {
                let radius = (i == 0 ? G.baseHandle : G.handle) / 2
                let end = G.handleRadius - radius - W.spokeEndGap
                guard end > disc else { continue }
                var spoke = Path()
                spoke.move(to: point(hue, disc))
                spoke.addLine(to: point(hue, end))
                context.stroke(spoke, with: .color(colour(i).opacity(W.spokeOpacity)),
                               style: StrokeStyle(lineWidth: W.spokeWidth, lineCap: .round))
            }
            // The handles: the halo, the tone, its ring; the base's centre dot. The base last, on top.
            for i in hues.indices.reversed() {
                let radius = (i == 0 ? G.baseHandle : G.handle) / 2
                let at = point(hues[i], G.handleRadius)
                func around(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)) }
                context.stroke(around(radius + W.haloGap), with: .color(colour(i).opacity(W.haloOpacity)),
                               lineWidth: W.haloWidth)
                context.fill(around(radius), with: .color(colour(i)))
                // #f4f4f5 in both modes: the handle ring rule (Group 6), never text.primary's dark light value.
                context.stroke(around(radius), with: .color(KColor.handleRing), lineWidth: W.handleRing)
                if i == 0 { context.fill(around(W.baseDot), with: .color(KColor.handleRing)) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func colour(_ i: Int) -> Color { i < colours.count ? colours[i] : KColor.textPrimary }
}

/// Where a value's glyphs sit in a text style: their ink (image bounds, y up from the baseline) and the font's cap
/// height, from Core Text with the style's tracking.
enum KWheelValueMetrics {
    static func ink(_ text: String, _ style: TextStyle) -> CGRect {
        guard !text.isEmpty else { return .zero }
        let attributed = NSAttributedString(string: text, attributes: [.font: style.nsFont, .kern: style.tracking])
        return CTLineGetImageBounds(CTLineCreateWithAttributedString(attributed), nil)
    }

    static func advance(_ text: String, _ style: TextStyle) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let attributed = NSAttributedString(string: text, attributes: [.font: style.nsFont, .kern: style.tracking])
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
    }

    static func capHeight(_ style: TextStyle) -> CGFloat { style.nsFont.capHeight }

    /// From the value's centre line (its digits' ink centre) to the degree sign's leading edge, and how far down
    /// to move the sign from the digits' line so its ink top meets the cap height (negative: up).
    static func degree(digits: String, style: TextStyle) -> (x: CGFloat, y: CGFloat, inkLeft: CGFloat) {
        let d = ink(digits, style), sign = ink("°", style)
        return (d.width / 2 + KMetrics.HarmonyWheel.degreeGap - sign.minX, sign.maxY - capHeight(style), sign.minX)
    }
}

/// The wheel's value (screen 12b): the digits (a Text, or the typing field) centred on the layout's centre line by
/// their ink, the degree sign placed after them and left out of the centring. The layout is as wide as the
/// digits' element; the sign hangs past its trailing edge.
struct KWheelValueLayout: Layout {
    let digits: String
    let style: TextStyle
    /// The digits are a centred text field (as wide as it is given): its text is centred in it.
    let field: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let first = subviews.first else { return .zero }
        return first.sizeThatFits(.unspecified)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let ink = KWheelValueMetrics.ink(digits, style)
        let advance = KWheelValueMetrics.advance(digits, style)
        let size = subviews[0].sizeThatFits(.unspecified)
        // The digits' ink centre, from the start of their text.
        let inkMid = digits.isEmpty ? 0 : ink.midX
        if field {
            // A centred field draws its text from its centre less half the advance.
            subviews[0].place(at: CGPoint(x: bounds.midX - (inkMid - advance / 2), y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(size))
        } else {
            subviews[0].place(at: CGPoint(x: bounds.midX - inkMid, y: bounds.minY), anchor: .topLeading,
                              proposal: ProposedViewSize(size))
        }
        let sign = KWheelValueMetrics.degree(digits: digits, style: style)
        let x = digits.isEmpty ? bounds.midX : bounds.midX + sign.x
        subviews[1].place(at: CGPoint(x: x, y: bounds.minY + sign.y), anchor: .topLeading, proposal: .unspecified)
    }
}

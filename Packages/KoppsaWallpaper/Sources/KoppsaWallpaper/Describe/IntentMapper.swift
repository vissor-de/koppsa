import Foundation
import KoppsaColor
import KoppsaEngine

/// Turns a `WallpaperIntent` into a recipe change (doc 10 5.6, doc 08 18). One table per form, written here and
/// documented in doc 10 5.6. A missing intent field changes nothing; the palette and its tones never change; the
/// result goes through `validated()`.
///
/// Global (every form, Finish): grain sets the grain amount, grainSize its size, blur the blur (x 100 pt), blend the
/// blend style; softness without blur raises the blur to softness x 20 pt.
public enum IntentMapper {
    /// Softness with no blur in the intent raises the Finish blur to this many points at softness 1.
    public static let softnessBlur = 20.0

    /// Applies `intent`. A form in it switches first when it differs from the current one (`switchingForm`: the
    /// form's saved state when visited, otherwise its default with the current colours); then the rest applies to the resulting form. `palette`: the palette the
    /// recipe draws from (a frozen recipe's frozen tones as a palette).
    public static func apply(_ intent: WallpaperIntent, to recipe: WallpaperRecipe, palette: Palette,
                             aspect: Double? = nil) throws -> WallpaperRecipe {
        let intent = intent.validated()
        var r = recipe
        if let form = intent.form, form != r.form {
            r = try r.switchingForm(to: form, palette: palette, aspect: aspect)
        }
        let table = try ToneTable(recipe: r, palette: palette)
        let tones = IntentTone.of(table)

        // Finish.
        if let g = intent.grain { r.finish.grainAmount = g }
        if let s = intent.grainSize { r.finish.grainSize = s }
        if let b = intent.blend { r.finish.blend = b }
        if let b = intent.blur {
            r.finish.blur = b * WallpaperRange.blur.upperBound
        } else if let s = intent.softness {
            r.finish.blur = max(r.finish.blur, s * softnessBlur)
        }

        // The form's own values.
        r.formParams = mapped(r.formParams, intent, table: table, seed: r.seed)

        // Tones: the ground first, then the lead (a lead that is the ground tone stays the ground where there is one).
        let ground = intent.groundTone.flatMap { IntentTone.resolve($0, in: tones) }
        if let ground, let slot = groundSlot(r.formParams) {
            r.formParams = swapping(slot, to: ground, in: r.formParams)
        }
        if let lead = intent.leadTone.flatMap({ IntentTone.resolve($0, in: tones) }),
           !(lead.id == ground?.id && groundSlot(r.formParams) != nil),
           let slot = leadSlot(r.formParams) {
            r.formParams = swapping(slot, to: lead, in: r.formParams)
        }

        // Describe it: colour requests. Named colours make every slot a custom tone; then the relative changes.
        // The palette is never touched.
        if !intent.colours.isEmpty { r.formParams = coloured(r.formParams, intent.colours, table: table) }
        if !intent.adjust.isZero { r.formParams = adjusted(r.formParams, intent.adjust, table: table) }
        return r.validated()
    }

    // MARK: Colours

    /// Every slot becomes a custom tone of the named colours, spread across the slots in the order named (the first
    /// share of the slots takes the first colour, and so on). Each slot keeps its own lightness, so the composition
    /// keeps its depth; the chroma is fitted into Display P3 at that lightness.
    static func coloured(_ p: FormParams, _ colours: [WallpaperIntent.NamedColour], table: ToneTable) -> FormParams {
        let n = refs(p).count
        guard n > 0, !colours.isEmpty else { return p }
        var k = 0
        return mapRefs(p, only: nil) { ref in
            let c = colours[min(k * colours.count / n, colours.count - 1)]
            k += 1
            return ref.customised(fitted(OKLCH(L: table.unmapped(ref).L, C: c.chroma, h: c.hue)))
        }
    }

    /// `c` with its chroma lowered until it lies inside Display P3 (lightness and hue kept).
    public static func fitted(_ c: OKLCH) -> OKLCH {
        var c = OKLCH(L: min(max(c.L, 0), 1), C: min(max(c.C, 0), WallpaperRange.customChroma.upperBound), h: c.h)
        var tries = 0
        while c.C > 0.001, !c.isInGamut(.displayP3), tries < 60 {
            c.C *= 0.92
            tries += 1
        }
        // At the very ends of lightness only grey fits.
        if !c.isInGamut(.displayP3) { c.C = 0 }
        return c
    }

    /// Steps of the relative changes: 15 degrees of warmth, chroma x1.3, lightness 0.08, lightness spread x1.25;
    /// softer narrows the spread x0.8 and the chroma x0.88.
    public static let warmthStep = 15.0
    public static let chromaStep = 1.3
    public static let lightnessStep = 0.08
    public static let contrastStep = 1.25
    public static let softenSpread = 0.8
    public static let softenChroma = 0.88

    /// The relative changes on every slot: a palette slot through its hue, chroma and lightness shifts (it keeps
    /// following the palette), a custom slot in its own colour (fitted into Display P3).
    static func adjusted(_ p: FormParams, _ a: WallpaperIntent.Adjust, table: ToneTable) -> FormParams {
        let now = refs(p).map { table.unmapped($0) }
        guard !now.isEmpty else { return p }
        let mean = now.map(\.L).reduce(0, +) / Double(now.count)
        let spread = pow(contrastStep, a.contrast) * pow(softenSpread, a.soften)
        let chroma = pow(chromaStep, a.chroma) * pow(softenChroma, a.soften)
        return mapRefs(p, only: nil) { ref in
            let c = table.unmapped(ref)
            let L = min(max(mean + (c.L - mean) * spread + lightnessStep * a.lightness, 0), 1)
            var h = c.h
            if a.warmth != 0, c.C >= ToneTable.hueShiftMinChroma {
                h = WallpaperColours.turned(c.h, toward: a.warmth > 0 ? WallpaperColours.warmHue : WallpaperColours.coolHue,
                                            by: warmthStep * abs(a.warmth))
            }
            if ref.isCustom { return ref.customised(fitted(OKLCH(L: L, C: c.C * chroma, h: h))) }
            var r = ref
            r.lightnessShift += L - c.L
            r.chromaScale *= chroma
            var d = (h - c.h).truncatingRemainder(dividingBy: 360)
            if d > 180 { d -= 360 }
            if d < -180 { d += 360 }
            r.hueShift += d
            return r.validated()
        }
    }

    // MARK: Per form

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    static func count(_ range: ClosedRange<Int>, _ t: Double) -> Int {
        range.lowerBound + Int((Double(range.upperBound - range.lowerBound) * t).rounded())
    }

    /// The complexity counts: mesh side 2 to 6, aurora shapes 3 to 12, bands 2 to 12, rings 2 to 16, stripes 2 to 30.
    public static let meshSides = 2...6
    public static let auroraShapes = 3...12
    public static let bandCounts = 2...12
    public static let ringCounts = 2...16
    public static let stripeCounts = 2...30
    /// Scale: tile columns 32 (fine) to 4 (big), dot spacing 10 to 60 pt, flow scale 0.1 to 1.
    public static let tileColumns = (fine: 32.0, big: 4.0)
    public static let dotSpacing = 10.0...60.0

    static func mapped(_ params: FormParams, _ i: WallpaperIntent, table: ToneTable, seed: UInt64) -> FormParams {
        switch params {
        case .linear(var p):
            if let a = i.angle { p.angle = a }
            return .linear(p)
        case .radial:
            return params
        case .conic(var p):
            if let s = i.softness { p.centreSoftness = s }
            return .conic(p)
        case .mesh(var p):
            if let k = i.complexity {
                let side = count(meshSides, k)
                if side != p.columns || side != p.rows { p = p.resized(columns: side, rows: side, tones: table, seed: seed) }
            }
            if let s = i.softness { p.smoothness = s }
            if let c = i.contrast { for k in p.points.indices { p.points[k].pinch = c } }
            return .mesh(p)
        case .aurora(var p):
            if let k = i.complexity { p = p.withShapeCount(count(auroraShapes, k), tones: table, seed: seed) }
            if let s = i.softness {
                p.softness = s
                for k in p.shapes.indices { p.shapes[k].softness = s }
            }
            if let c = i.contrast { p.glow = c }
            return .aurora(p)
        case .bands(var p):
            if let k = i.complexity { p = p.withBandCount(count(bandCounts, k), tones: table) }
            if let s = i.softness {
                p.edge = s
                for k in p.bands.indices { p.bands[k].edge = s }
            }
            if let c = i.contrast { p.depth = c }
            // Bands stack across their direction: a 180 degree (downward) angle is the default, direction 0.
            if let a = i.angle { p.direction = a - 180 }
            return .bands(p)
        case .rings(var p):
            if let k = i.complexity { p = p.withRingCount(count(ringCounts, k), tones: table) }
            if let s = i.softness { for k in p.rings.indices { p.rings[k].edge = s } }
            return .rings(p)
        case .stripes(var p):
            if let k = i.complexity { p = p.withStripeCount(count(stripeCounts, k), tones: table, seed: seed) }
            if let s = i.softness { p.edge = s }
            if let a = i.angle { p.angle = a }
            return .stripes(p)
        case .tiles(var p):
            if let z = i.scale {
                let columns = Int(lerp(tileColumns.fine, tileColumns.big, z).rounded())
                if !p.square { p.rows = max(1, Int((Double(p.rows) * Double(columns) / Double(max(p.columns, 1))).rounded())) }
                p.columns = columns
                p.overrides = p.overrides.filter { $0.key.column < p.columns && $0.key.row < (p.square ? p.columns : p.rows) }
            }
            return .tiles(p)
        case .dots(var p):
            if let z = i.scale {
                let spacing = lerp(dotSpacing.lowerBound, dotSpacing.upperBound, z)
                let k = spacing / p.spacing
                p.spacing = spacing
                p.sizeMax *= k
                p.sizeMin *= k
            }
            if let c = i.contrast { p.sizeMin = p.sizeMax * (1 - c) }
            if let a = i.angle {
                let cx = (p.start.x + p.end.x) / 2, cy = (p.start.y + p.end.y) / 2
                let half = hypot(p.end.x - p.start.x, p.end.y - p.start.y) / 2
                let rad = a * .pi / 180, dx = sin(rad) * half, dy = -cos(rad) * half
                p.start = WorkingPoint(x: cx - dx, y: cy - dy)
                p.end = WorkingPoint(x: cx + dx, y: cy + dy)
            }
            return .dots(p)
        case .flow(var p):
            if let k = i.complexity { p.detail = count(FlowParams.detailRange, k) }
            if let z = i.scale { p.scale = lerp(FlowParams.scaleRange.lowerBound, FlowParams.scaleRange.upperBound, z) }
            if let c = i.contrast { p.contrast = c }
            return .flow(p)
        }
    }

    // MARK: Tone places

    /// Where a form's ground is: Aurora's, Tiles' and Dots' ground, the outer ring.
    enum Slot { case ground, stop(Int), point(Int), shape(Int), band(Int), ring(Int), stripe(Int) }

    static func groundSlot(_ p: FormParams) -> Slot? {
        switch p {
        case .aurora, .tiles, .dots: .ground
        case .rings(let r): r.rings.isEmpty ? nil : .ring(r.rings.count - 1)
        default: nil
        }
    }

    /// The leading place: the first stop (the start of a gradient, the centre of a radial), the first mesh point
    /// (the top left, where Diagonal puts the lightest tone), the largest aurora shape, the back band (it fills the
    /// frame), the inner ring, the first stripe.
    static func leadSlot(_ p: FormParams) -> Slot? {
        switch p {
        case .linear, .radial, .conic, .tiles, .dots, .flow: p.stops.isEmpty ? nil : .stop(0)
        case .mesh(let m): m.points.isEmpty ? nil : .point(0)
        case .aurora(let a):
            a.shapes.indices.max { a.shapes[$0].size < a.shapes[$1].size }.map(Slot.shape)
        case .bands(let b): b.bands.isEmpty ? nil : .band(0)
        case .rings(let r): r.rings.isEmpty ? nil : .ring(0)
        case .stripes(let s): s.stripes.isEmpty ? nil : .stripe(0)
        }
    }

    static func tone(at slot: Slot, _ p: FormParams) -> UUID? {
        switch (slot, p) {
        case (.ground, .aurora(let a)): a.ground.tone
        case (.ground, .tiles(let t)): t.ground.tone
        case (.ground, .dots(let d)): d.ground.tone
        case (.stop(let k), _): p.stops.indices.contains(k) ? p.stops[k].tone.tone : nil
        case (.point(let k), .mesh(let m)): m.points.indices.contains(k) ? m.points[k].tone.tone : nil
        case (.shape(let k), .aurora(let a)): a.shapes.indices.contains(k) ? a.shapes[k].tone.tone : nil
        case (.band(let k), .bands(let b)): b.bands.indices.contains(k) ? b.bands[k].tone.tone : nil
        case (.ring(let k), .rings(let r)): r.rings.indices.contains(k) ? r.rings[k].tone.tone : nil
        case (.stripe(let k), .stripes(let s)): s.stripes.indices.contains(k) ? s.stripes[k].tone.tone : nil
        default: nil
        }
    }

    /// Puts `target` at `slot` by swapping it with the tone there, wherever either appears in the form: the form keeps
    /// the same tones in the same amounts, only their places trade.
    static func swapping(_ slot: Slot, to target: IntentTone, in p: FormParams) -> FormParams {
        // A custom colour at the slot stays; custom slots elsewhere never trade (doc 10, 3).
        guard let current = tone(at: slot, p), current != target.id,
              refs(p, only: slot).allSatisfy({ !$0.isCustom }) else { return p }
        let palette = refs(p).filter { !$0.isCustom }
        let currentL = palette.first { $0.tone == current }?.lightness ?? target.lightness
        if !palette.contains(where: { $0.tone == target.id }) {
            // The tone is not in the form yet: only the slot takes it.
            return mapRefs(p, only: slot) { var r = $0; r.tone = target.id; r.lightness = target.lightness; return r }
        }
        return mapRefs(p, only: nil) { ref in
            guard !ref.isCustom else { return ref }
            var r = ref
            if ref.tone == current { r.tone = target.id; r.lightness = target.lightness }
            else if ref.tone == target.id { r.tone = current; r.lightness = currentL }
            return r
        }
    }

    /// Every tone slot of the form, in form order.
    public static func slots(_ p: FormParams) -> [ToneRef] { refs(p) }

    /// Every tone slot of the form, or only `slot`'s.
    static func refs(_ p: FormParams, only slot: Slot? = nil) -> [ToneRef] {
        var out: [ToneRef] = []
        _ = mapRefs(p, only: slot) { out.append($0); return $0 }
        return out
    }

    /// `f` over every tone slot, or only over `slot`.
    static func mapRefs(_ p: FormParams, only slot: Slot?, _ f: (ToneRef) -> ToneRef) -> FormParams {
        func on(_ s: Slot) -> Bool {
            guard let slot else { return true }
            switch (slot, s) {
            case (.ground, .ground): return true
            case let (.stop(a), .stop(b)), let (.point(a), .point(b)), let (.shape(a), .shape(b)),
                 let (.band(a), .band(b)), let (.ring(a), .ring(b)), let (.stripe(a), .stripe(b)): return a == b
            default: return false
            }
        }
        func stops(_ s: [GradientStop]) -> [GradientStop] {
            s.enumerated().map { k, st in var st = st; if on(.stop(k)) { st.tone = f(st.tone) }; return st }
        }
        switch p {
        case .linear(var x): x.stops = stops(x.stops); return .linear(x)
        case .radial(var x): x.stops = stops(x.stops); return .radial(x)
        case .conic(var x): x.stops = stops(x.stops); return .conic(x)
        case .flow(var x): x.stops = stops(x.stops); return .flow(x)
        case .tiles(var x):
            x.stops = stops(x.stops)
            if on(.ground) { x.ground = f(x.ground) }
            if slot == nil {
                for (k, o) in x.overrides { if let t = o.tone { x.overrides[k]?.tone = f(t) } }
            }
            return .tiles(x)
        case .dots(var x):
            x.stops = stops(x.stops)
            if on(.ground) { x.ground = f(x.ground) }
            return .dots(x)
        case .mesh(var x):
            for k in x.points.indices where on(.point(k)) { x.points[k].tone = f(x.points[k].tone) }
            return .mesh(x)
        case .aurora(var x):
            if on(.ground) { x.ground = f(x.ground) }
            for k in x.shapes.indices where on(.shape(k)) { x.shapes[k].tone = f(x.shapes[k].tone) }
            return .aurora(x)
        case .bands(var x):
            for k in x.bands.indices where on(.band(k)) { x.bands[k].tone = f(x.bands[k].tone) }
            return .bands(x)
        case .rings(var x):
            for k in x.rings.indices where on(.ring(k)) { x.rings[k].tone = f(x.rings[k].tone) }
            return .rings(x)
        case .stripes(var x):
            for k in x.stripes.indices where on(.stripe(k)) { x.stripes[k].tone = f(x.stripes[k].tone) }
            return .stripes(x)
        }
    }

    // MARK: What changed

    /// Describe it: never silent. The line after a request, as a sentence: "Tones set to purple and blue.",
    /// "Warmer.", "Darker and softer.", then any other change ("Aurora form", "softness 0.90").
    public static func summary(_ intent: WallpaperIntent, tones: [IntentTone]) -> String {
        let i = intent.validated()
        var parts: [String] = []
        if !i.colours.isEmpty { parts.append("tones set to " + list(i.colours.map(\.name))) }
        let a = i.adjust
        if a.warmth != 0 { parts.append(a.warmth > 0 ? "warmer" : "cooler") }
        if a.lightness != 0 { parts.append(a.lightness > 0 ? "lighter" : "darker") }
        if a.soften > 0 { parts.append("softer") }
        if a.chroma != 0 { parts.append(a.chroma > 0 ? "more colourful" : "muted") }
        if a.contrast != 0 { parts.append(a.contrast > 0 ? "more contrast" : "less contrast") }
        if let form = i.form { parts.append("\(form.rawValue) form") }
        parts += changes(i, tones: tones)
        guard let first = parts.first else { return "" }
        let sentence = list([first.prefix(1).uppercased() + first.dropFirst()] + parts.dropFirst())
        return sentence + "."
    }

    /// "a", "a and b", "a, b and c".
    static func list(_ words: [String]) -> String {
        guard words.count > 1 else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + (words.last ?? "")
    }

    /// The applied line (screen 93): "softness 0.90", "grain 0.30 medium", "blend Soft", "Night as ground", in the
    /// intent's field order. The form is named apart.
    public static func changes(_ intent: WallpaperIntent, tones: [IntentTone]) -> [String] {
        let i = intent.validated()
        func n(_ v: Double) -> String { String(format: "%.2f", v) }
        var out: [String] = []
        if let v = i.softness { out.append("softness \(n(v))") }
        if let v = i.contrast { out.append("contrast \(n(v))") }
        if let v = i.grain {
            out.append("grain \(n(v))" + (i.grainSize.map { " \($0.rawValue)" } ?? ""))
        } else if let s = i.grainSize {
            out.append("grain \(s.rawValue)")
        }
        // Screen 93: the blur that comes with softness (soft, foggy) is not listed on its own.
        if let v = i.blur, i.softness == nil { out.append("blur \(n(v))") }
        if let v = i.complexity { out.append("complexity \(n(v))") }
        if let v = i.scale { out.append("scale \(n(v))") }
        if let b = i.blend { out.append("blend \(b.rawValue.prefix(1).uppercased() + b.rawValue.dropFirst())") }
        if let a = i.angle { out.append("angle \(Int(a.rounded()))°") }
        if let t = i.leadTone.flatMap({ IntentTone.resolve($0, in: tones) }) { out.append("\(t.name) leads") }
        if let t = i.groundTone.flatMap({ IntentTone.resolve($0, in: tones) }) { out.append("\(t.name) as ground") }
        return out
    }
}

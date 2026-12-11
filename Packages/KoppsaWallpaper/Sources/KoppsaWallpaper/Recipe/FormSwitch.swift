import Foundation
import KoppsaEngine

/// One form's own state inside a wallpaper (schema 3): its elements, composition, tone slots (with Mix, shifts and
/// custom colours), stops and seed. Finish, tone weights and on/off, the output and the palette link are the whole
/// wallpaper's and are not in it.
public struct FormState: Sendable, Hashable, Codable {
    public var formParams: FormParams
    public var seed: UInt64

    public init(formParams: FormParams, seed: UInt64) {
        self.formParams = formParams
        self.seed = seed
    }

    public var form: WallpaperForm { formParams.form }
}

extension WallpaperRecipe {
    /// The form strip, ⌘] and ⌘[, Describe it (doc 10 3): the current form's state is kept, and the other form comes
    /// back as it was left, or, on its first visit, as its default geometry with the current form's colours in order
    /// (`inheriting`). The palette link never changes, and neither do the name, Finish, tone settings and frozen
    /// colours. The same form changes nothing. `palette`: the palette it follows, or its frozen colours as one.
    /// `aspect`: the main display's, for a new Mesh's frame.
    public func switchingForm(to form: WallpaperForm, palette: Palette, aspect: Double? = nil) throws -> WallpaperRecipe {
        guard form != self.form else { return self }
        var out = self
        out.savedForms.removeAll { $0.form == form || $0.form == self.form }
        out.savedForms.append(FormState(formParams: formParams, seed: seed))
        if let saved = savedForms.first(where: { $0.form == form }) {
            out.formParams = saved.formParams
            out.seed = saved.seed
        } else {
            let fresh = try Self.makeDefault(form: form, palette: palette, seed: seed, aspect: aspect)
            let table = try ToneTable(recipe: self, palette: palette)
            out.formParams = fresh.formParams.inheriting(colourSequence(tones: table), tones: table, settings: tones,
                                                         seed: seed)
        }
        return out.validated()
    }

    /// Reset form: the current form's default for the palette again (its own default colours). The other forms'
    /// saved states and everything shared stay.
    public func resettingForm(palette: Palette, aspect: Double? = nil) throws -> WallpaperRecipe {
        let fresh = try Self.makeDefault(form: form, palette: palette, seed: seed, aspect: aspect)
        var out = self
        out.formParams = fresh.formParams
        return out.validated()
    }

    /// The form's state as saved, or the current one for the current form; nil for a form not visited yet.
    public func state(of form: WallpaperForm) -> FormState? {
        form == self.form ? FormState(formParams: formParams, seed: seed) : savedForms.first { $0.form == form }
    }
}

// MARK: - The colour sequence

/// One colour of a form's sequence: a whole tone slot (tone, Mix, shifts or custom colour) and how much of the form
/// uses it.
public struct ColourSlot: Sendable, Hashable, Codable {
    public var tone: ToneRef
    /// The elements using it over all elements, 0...1.
    public var share: Double

    public init(tone: ToneRef, share: Double) {
        self.tone = tone
        self.share = share
    }
}

extension WallpaperRecipe {
    /// The current form's colours in element order (doc 10 5.5's Tab order), each whole slot once (its first place
    /// kept), with its share. Mesh points row by row; stops along the sequence; aurora shapes back to front; bands
    /// bottom to top; rings inside out; stripes left to right; tiles row by row as drawn (hidden ones left out). A
    /// ground (Aurora, Tiles, Dots) is no element of the Tab order: it comes last, as one element.
    public func colourSequence(tones table: ToneTable) -> [ColourSlot] {
        func byPosition(_ s: [GradientStop]) -> [ToneRef] {
            s.enumerated().sorted { $0.element.position != $1.element.position
                ? $0.element.position < $1.element.position : $0.offset < $1.offset }.map(\.element.tone)
        }
        let refs: [ToneRef]
        switch formParams {
        case .linear(let p): refs = byPosition(p.stops)
        case .radial(let p): refs = byPosition(p.stops)
        case .conic(let p): refs = byPosition(p.stops)
        case .flow(let p): refs = byPosition(p.stops)
        case .dots(let p): refs = byPosition(p.stops) + [p.ground]
        case .mesh(let p): refs = p.points.map(\.tone)
        case .aurora(let p): refs = p.shapes.map(\.tone) + [p.ground]
        case .bands(let p): refs = p.bands.map(\.tone)
        case .rings(let p): refs = p.rings.map(\.tone)
        case .stripes(let p): refs = p.stripes.map(\.tone)
        case .tiles(let p): refs = p.drawn(tones: table, seed: seed).filter { !$0.hidden }.map(\.tone) + [p.ground]
        }
        guard !refs.isEmpty else { return [] }
        var order: [ToneRef] = []
        var counts: [ToneRef: Int] = [:]
        for r in refs {
            if counts[r] == nil { order.append(r) }
            counts[r, default: 0] += 1
        }
        return order.map { ColourSlot(tone: $0, share: Double(counts[$0] ?? 0) / Double(refs.count)) }
    }
}

extension FormParams {
    /// A form's default with its colours taken from `sequence` instead of the palette's default assignment (doc 10
    /// 3: a form opened for the first time). Geometry and composition stay the default's.
    /// - Stops (Linear, Radial, Conic, Flow, Tiles' gradient, Dots) and sequences (Bands, Rings, Stripes): one per
    ///   slot in order, clamped to the form's count range (the first slots kept past the most; repeated from the
    ///   start below the fewest), spread evenly (Conic round the circle, Bands, Rings and Stripes as their defaults).
    /// - Tiles keeps the sequence's shares, so its Random, Checker and other patterns draw from the slots by them.
    /// - A ground (Aurora, Tiles, Dots) takes the darkest slot, as the defaults take the darkest tone; Dots' stops are
    ///   the other slots, Tiles' stops all of them.
    /// - Mesh: the points get the slots in order along the default's diagonal fill, each slot's count by its share
    ///   times its tone's weight (a custom colour weighs 1).
    /// - Aurora: each shape draws a slot other than the ground, seeded, by share times tone weight.
    func inheriting(_ sequence: [ColourSlot], tones table: ToneTable, settings: ToneSettings, seed: UInt64) -> FormParams {
        guard !sequence.isEmpty else { return self }
        func slots(_ range: ClosedRange<Int>, from seq: [ColourSlot] = sequence) -> [ToneRef] {
            let n = min(max(seq.count, range.lowerBound), range.upperBound)
            return (0..<n).map { seq[$0 % seq.count].tone }
        }
        func even(_ refs: [ToneRef], wrap: Bool = false) -> [GradientStop] {
            let n = refs.count
            return refs.enumerated().map { i, t in
                GradientStop(position: wrap ? Double(i) / Double(n) : n > 1 ? Double(i) / Double(n - 1) : 0, tone: t)
            }
        }
        func weight(_ s: ColourSlot) -> Double { s.share * (s.tone.isCustom ? 1 : settings.entry(for: s.tone.tone).weight) }
        let darkest = sequence.enumerated().min { a, b in
            let la = table.unmapped(a.element.tone).L, lb = table.unmapped(b.element.tone).L
            return la != lb ? la < lb : a.offset < b.offset
        }!.element
        let rest = sequence.count > 1 ? sequence.filter { $0 != darkest } : sequence
        let stopRange = 2...WallpaperRange.maxStops
        switch self {
        case .linear(var p): p.stops = even(slots(stopRange)); return .linear(p)
        case .radial(var p): p.stops = even(slots(stopRange)); return .radial(p)
        case .conic(var p): p.stops = even(slots(stopRange), wrap: true); return .conic(p)
        case .flow(var p): p.stops = even(slots(stopRange)); return .flow(p)
        case .dots(var p):
            p.ground = darkest.tone
            p.stops = even(slots(stopRange, from: rest))
            return .dots(p)
        case .tiles(var p):
            p.ground = darkest.tone
            p.stops = even(slots(stopRange))
            // Every pattern draws from these slots by these shares.
            p.shares = sequence
            return .tiles(p)
        case .bands(var p):
            let refs = slots(BandsParams.countRange)
            let n = refs.count
            p.bands = refs.enumerated().map { k, t in
                let offset = k == 0 ? 0 : n == 2 ? 0.54 : 0.26 + (0.82 - 0.26) * Double(k - 1) / Double(max(n - 2, 1))
                return Band(tone: t, offset: offset, phase: Double(k) * 50)
            }
            return .bands(p)
        case .rings(var p):
            let width = p.rings.first?.width ?? 0.1
            p.rings = slots(RingsParams.countRange).map { Ring(tone: $0, width: width) }
            return .rings(p)
        case .stripes(var p):
            let softness = p.stripes.first?.softness ?? 1
            p.stripes = slots(StripesParams.countRange).enumerated().map { i, t in
                Stripe(tone: t, width: p.widthMode == .varied ? StripesParams.variedWidth(seed: seed, index: i) : 1,
                       softness: softness)
            }
            return .stripes(p)
        case .mesh(var p):
            let n = p.points.count
            let counts = MeshParams.apportion(n, sequence.map(weight))
            let filled = sequence.indices.flatMap { [Int](repeating: $0, count: counts[$0]) }
            func key(_ i: Int) -> Int { i % p.columns + i / p.columns }
            let order = (0..<n).sorted { key($0) != key($1) ? key($0) < key($1) : $0 < $1 }
            for (slot, i) in order.enumerated() where slot < filled.count { p.points[i].tone = sequence[filled[slot]].tone }
            return .mesh(p)
        case .aurora(var p):
            p.ground = darkest.tone
            let weights = rest.map(weight)
            for i in p.shapes.indices {
                var r = Draw.rng(seed, .inherit, i)
                p.shapes[i].tone = rest[Draw.weighted(weights, &r)].tone
            }
            return .aurora(p)
        }
    }
}

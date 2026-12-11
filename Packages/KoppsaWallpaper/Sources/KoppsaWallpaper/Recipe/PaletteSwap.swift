import Foundation
import KoppsaColor
import KoppsaEngine

/// Changing a wallpaper's palette (doc 10, 2 and 5.3): the form, the composition and every element's tone slot
/// stay, in the current form and in every form's saved state; each slot's tone is swapped for a tone of the new palette. Tones holding the same role in both palettes are
/// matched first (the ground stays the ground), then the rest by lightness order.
extension WallpaperRecipe {
    /// A tone for the mapping: its id and OKLab lightness.
    public struct SwapTone: Sendable, Hashable {
        public var id: UUID
        public var lightness: Double

        public init(id: UUID, lightness: Double) {
            self.id = id
            self.lightness = lightness
        }
    }

    /// The palette's tones as the user sees them (dials applied), in palette order.
    public static func swapTones(_ palette: Palette) -> [SwapTone] {
        palette.displayed.tones.map { SwapTone(id: $0.id, lightness: $0.color.L) }
    }

    /// Where each old tone goes. Roles first, in the order background, surface, text, accent, highlight: an old tone
    /// that holds a role goes to the new tone holding it, when neither is matched yet. The other old tones, darkest
    /// first, take the unmatched new tones in the same lightness order, spread evenly over them when the counts
    /// differ (every new tone is used again when none is left unmatched).
    public static func toneMap(from old: [SwapTone], roles oldRoles: RoleMap?, to new: [SwapTone],
                               roles newRoles: RoleMap?) -> [UUID: SwapTone] {
        guard !new.isEmpty else { return [:] }
        let newByID = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let oldIDs = Set(old.map(\.id))
        var map: [UUID: SwapTone] = [:]
        var used = Set<UUID>()
        if let oldRoles, let newRoles {
            let pairs: [(RoleSource, RoleSource)] = [
                (oldRoles.background, newRoles.background), (oldRoles.surface, newRoles.surface),
                (oldRoles.text, newRoles.text), (oldRoles.accent, newRoles.accent),
                (oldRoles.highlight, newRoles.highlight),
            ]
            for (a, b) in pairs {
                guard case .tone(let from) = a, case .tone(let to) = b, oldIDs.contains(from), map[from] == nil,
                      !used.contains(to), let target = newByID[to] else { continue }
                map[from] = target
                used.insert(to)
            }
        }
        func byLightness(_ tones: [SwapTone]) -> [SwapTone] {
            tones.enumerated().sorted { a, b in
                a.element.lightness != b.element.lightness ? a.element.lightness < b.element.lightness : a.offset < b.offset
            }.map(\.element)
        }
        let restOld = byLightness(old.filter { map[$0.id] == nil })
        var restNew = byLightness(new.filter { !used.contains($0.id) })
        if restNew.isEmpty { restNew = byLightness(new) }
        for (i, tone) in restOld.enumerated() {
            if restOld.count == 1 {
                map[tone.id] = restNew.min { abs($0.lightness - tone.lightness) < abs($1.lightness - tone.lightness) }
            } else {
                let j = Int((Double(i) * Double(restNew.count - 1) / Double(restOld.count - 1)).rounded())
                map[tone.id] = restNew[min(max(j, 0), restNew.count - 1)]
            }
        }
        return map
    }

    /// This wallpaper on another palette (one undo step in the editor). `old` is the palette it follows now; when it
    /// cannot be read, the tones its slots remember stand in. Frozen colours are let go: the wallpaper follows the new
    /// palette.
    public func onPalette(_ palette: Palette, id: UUID, roles: RoleMap?, from old: Palette?,
                          roles oldRoles: RoleMap?) -> WallpaperRecipe {
        let new = Self.swapTones(palette)
        guard !new.isEmpty else { return self }
        var oldTones = old.map(Self.swapTones) ?? []
        var seen = Set(oldTones.map(\.id))
        // Every form's slots, the saved ones too (doc 10 5.3).
        for ref in formParams.toneRefs + savedForms.flatMap(\.formParams.toneRefs) where !ref.isCustom {
            if seen.insert(ref.tone).inserted { oldTones.append(SwapTone(id: ref.tone, lightness: ref.lightness)) }
            if let m = ref.mix, seen.insert(m.tone).inserted {
                oldTones.append(SwapTone(id: m.tone, lightness: m.lightness))
            }
        }
        let map = Self.toneMap(from: oldTones, roles: oldRoles, to: new, roles: roles)
        func target(_ id: UUID, _ lightness: Double) -> SwapTone {
            map[id] ?? new.min { abs($0.lightness - lightness) < abs($1.lightness - lightness) } ?? new[0]
        }
        var out = self
        out.paletteID = id
        out.frozen = nil
        // Custom colours stay as they are (doc 10, 5.3): only palette slots map to the new palette.
        func swap(_ ref: ToneRef) -> ToneRef {
            guard !ref.isCustom else { return ref }
            var ref = ref
            let t = target(ref.tone, ref.lightness)
            ref.tone = t.id
            ref.lightness = t.lightness
            if var m = ref.mix {
                let mt = target(m.tone, m.lightness)
                m.tone = mt.id
                m.lightness = mt.lightness
                ref.mix = m
            }
            return ref
        }
        out.formParams = formParams.mappingTones(swap)
        for i in out.savedForms.indices { out.savedForms[i].formParams = out.savedForms[i].formParams.mappingTones(swap) }
        // Each tone's on/off and weight follow it to its new tone (the first one wins where two meet).
        var entries: [ToneSettings.Entry] = []
        var placed = Set<UUID>()
        for e in tones.entries {
            guard let t = map[e.tone], placed.insert(t.id).inserted else { continue }
            entries.append(ToneSettings.Entry(tone: t.id, enabled: e.enabled, weight: e.weight))
        }
        out.tones = ToneSettings(entries: entries)
        return out.validated()
    }
}

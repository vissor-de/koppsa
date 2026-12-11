import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// Carrying token edits across palette changes (doc 05, 4.2).
extension TokenSystem {
    /// The token system of a changed palette, keeping what the designer did to the old one: ramp IDs, names and
    /// overrides by shared anchor tones, user-set refs, pins, targets and custom tokens. Enforcement, suggestions and
    /// build notices are recomputed; carry-over notices come first.
    public static func rebuild(from old: TokenSystem, palette: Palette, roles: RoleMap, naming: Naming) -> TokenSystem {
        let (fresh, accentIndex) = buildRamps(palette: palette, roles: roles, naming: naming)
        var carried = [Notice]()

        // Ramp identity: the old palette ramp holding the new ramp's first anchor, else the first old ramp sharing
        // any anchor tone. Each old ramp is used at most once.
        let oldPalette = old.ramps.filter { $0.kind == .palette }
        let newPalette = fresh.indices.filter { fresh[$0].kind == .palette }
        var match = [Int: Ramp](), used = Set<String>()
        for i in newPalette {
            guard let first = fresh[i].anchorToneIDs.first,
                  let o = oldPalette.first(where: { !used.contains($0.id) && $0.anchorToneIDs.contains(first) }) else { continue }
            match[i] = o
            used.insert(o.id)
        }
        for i in newPalette where match[i] == nil {
            let ids = Set(fresh[i].anchorToneIDs)
            guard let o = oldPalette.first(where: { !used.contains($0.id) && !ids.isDisjoint(with: $0.anchorToneIDs) }) else { continue }
            match[i] = o
            used.insert(o.id)
        }

        // Names: matched ramps the designer named keep their names while valid and unique; every other ramp gets
        // the default name of its current first anchor, after them, with the usual clash rules.
        var names = [Int: String](), taken = Set<String>()
        for i in newPalette {
            guard let o = match[i], o.userNamed, rampNameProblem(o.name) == nil, !taken.contains(o.name) else { continue }
            names[i] = o.name
            taken.insert(o.name)
        }
        var renames = [Int: String]()
        for i in newPalette where names[i] == nil {
            let r = fresh[i]
            guard case .anchor(let step) = r.base, let tone = r.anchors[step] else { continue }
            let name = defaultName(for: tone, naming: naming, taken: taken)
            names[i] = name
            taken.insert(name)
            if let o = match[i], o.userNamed { renames[i] = o.name }
        }

        // IDs, overrides (dropped on steps that are now anchors) and the assembled ramps.
        var next = old.nextRampNumber
        var ramps = [Ramp]()
        for (i, r) in fresh.enumerated() {
            let previous: Ramp?
            let id: String, name: String
            if r.kind == .neutral {
                previous = old.ramps.first { $0.kind == .neutral }
                id = "neutral"
                name = "neutral"
            } else {
                previous = match[i]
                if let p = previous {
                    id = p.id
                } else {
                    id = "ramp-\(next)"
                    next += 1
                }
                name = names[i] ?? r.name
                if let oldName = renames[i] {
                    carried.append(Notice(kind: .rampRenamed, message: "ramp \(oldName) renamed to \(name)"))
                }
            }
            // A kept ramp keeps its settings (doc 05, 3.3): the fresh 11-step anchors move to its steps.
            let settings = previous?.settings ?? RampSettings()
            let steps = settings.steps
            var anchors = [Int: Tone]()
            var base = r.base
            if case .anchor(let s) = r.base {
                let b = remap(s, from: .eleven, to: steps)
                base = .anchor(step: b)
                anchors[b] = r.anchors[s]
            }
            for s in r.anchors.keys.sorted() {
                let j = remap(s, from: .eleven, to: steps)
                if anchors[j] == nil { anchors[j] = r.anchors[s] }
            }
            let stepNumbers = settings.stepNumbers
            var overrides = [Int: OKLCH]()
            for (step, colour) in (previous?.overrides ?? [:]).sorted(by: { $0.key < $1.key }) {
                if anchors[step] != nil {
                    carried.append(Notice(kind: .overrideDropped,
                                          message: "\(name) \(stepNumbers[step]) override dropped because the step is now an anchor"))
                } else {
                    overrides[step] = colour
                }
            }
            let userNamed = r.kind == .palette && renames[i] == nil && (match[i]?.userNamed ?? false)
            ramps.append(Ramp(id: id, name: name, kind: r.kind, anchors: anchors, overrides: overrides, base: base,
                              userNamed: userNamed, settings: settings))
        }

        // Semantic tokens: all kept. Modes that are not user-set take the default ref again; a user-set ref whose
        // ramp is gone goes back to the default (custom tokens: neutral, same step) and loses its flag.
        let accentRamp = accentIndex.map { ramps[$0].id } ?? "neutral"
        // Default refs are written in 11-step indices; each takes its ramp's step by rank (doc 05, 3.3).
        // Safe: ramp IDs are unique (built that way, and checked on decode).
        let rampSteps = Dictionary(uniqueKeysWithValues: ramps.map { ($0.id, $0.settings.steps) })
        func fitted(_ ref: StepRef, _ mode: Mode) -> StepRef {
            StepRef(rampID: ref.rampID, step: rankStep(ref.step, mode: mode, count: (rampSteps[ref.rampID] ?? .eleven).rawValue))
        }
        // Safe: the default token list is a constant with unique IDs.
        let defaults = Dictionary(uniqueKeysWithValues: defaultTokens(accent: accentRamp).map { ($0.id, $0) })
        let neutralCount = rampSteps["neutral"]?.rawValue ?? 11
        let rampIDs = Set(ramps.map(\.id))
        var semantic = [SemanticToken]()
        for token in old.semantic {
            var t = token
            var reset = false
            for mode in Mode.allCases {
                let current = token.ref(mode)
                let fallback = customNumber(token.id) == nil ? (defaults[token.id]?.ref(mode)).map { fitted($0, mode) } : nil
                let defaultRef = fallback ?? StepRef(rampID: "neutral", step: min(current.step, neutralCount - 1))
                var ref = defaultRef, userSet = false
                if token.userSet(mode) {
                    if rampIDs.contains(current.rampID) {
                        ref = current
                        userSet = true
                    } else {
                        reset = true
                    }
                }
                switch mode {
                case .light: t.light = ref; t.userSetLight = userSet
                case .dark: t.dark = ref; t.userSetDark = userSet
                }
            }
            if reset {
                carried.append(Notice(kind: .tokenReset, message: "\(token.name) reset to default because its ramp was removed"))
            }
            semantic.append(t)
        }

        let build = accentRamp == "neutral" ? [Notice(kind: .accentOnNeutral, message: accentNotice)] : []
        return TokenSystem(ramps: ramps, semantic: semantic, notices: carried + build, nextRampNumber: next,
                           darkRules: old.darkRules)
    }
}

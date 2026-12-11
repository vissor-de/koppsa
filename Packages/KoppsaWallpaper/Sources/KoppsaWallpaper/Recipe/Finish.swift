import Foundation

/// Global finishing of every form (doc 10, 3.4 and 3.6).
public struct Finish: Sendable, Hashable, Codable {
    public enum GrainSize: String, Sendable, Hashable, Codable, CaseIterable {
        case fine, medium, coarse

        /// Grain cell side in pixels at 1440 on the long side.
        var cell: Double {
            switch self {
            case .fine: 1
            case .medium: 2
            case .coarse: 3
            }
        }
    }

    public enum Blend: String, Sendable, Hashable, Codable, CaseIterable {
        /// Straight perceptual blend.
        case natural
        /// Chroma kept up through the middle, no grey dip.
        case vivid
        /// Natural with chroma at 85 %.
        case soft

        var code: UInt32 {
            switch self {
            case .natural: 0
            case .vivid: 1
            case .soft: 2
            }
        }
    }

    /// 0...1; 1 moves lightness by up to 0.12.
    public var grainAmount: Double
    public var grainSize: GrainSize
    /// Tinted grain moves toward the palette's lightest and darkest tones; mono changes lightness only.
    public var grainTinted: Bool
    /// 0...100 pt at 1440 on the long side, scaled with the output.
    public var blur: Double
    /// -1...1: negative darkens the edges toward the darkest tone, positive lightens toward the lightest.
    public var falloff: Double
    /// Degrees, clockwise, of the whole composition.
    public var rotation: Double
    /// 0.5...3 of the whole composition.
    public var zoom: Double
    public var blend: Blend

    /// Neutral: no grain, blur, falloff, rotation or zoom; Natural blend. Doc 10 gives no Finish defaults.
    public init(grainAmount: Double = 0, grainSize: GrainSize = .medium, grainTinted: Bool = false, blur: Double = 0,
                falloff: Double = 0, rotation: Double = 0, zoom: Double = 1, blend: Blend = .natural) {
        self.grainAmount = grainAmount
        self.grainSize = grainSize
        self.grainTinted = grainTinted
        self.blur = blur
        self.falloff = falloff
        self.rotation = rotation
        self.zoom = zoom
        self.blend = blend
    }

    public func validated() -> Finish {
        var f = self
        f.grainAmount = WallpaperRange.clamp(grainAmount, WallpaperRange.unit, or: 0)
        f.blur = WallpaperRange.clamp(blur, WallpaperRange.blur, or: 0)
        f.falloff = WallpaperRange.clamp(falloff, WallpaperRange.falloff, or: 0)
        f.rotation = WallpaperRange.angle(rotation)
        f.zoom = WallpaperRange.clamp(zoom, WallpaperRange.zoom, or: 1)
        return f
    }
}

/// Per tone: on or off and a weight, in the user's order (doc 10, 3.5).
public struct ToneSettings: Sendable, Hashable, Codable {
    public struct Entry: Sendable, Hashable, Codable {
        public var tone: UUID
        public var enabled: Bool
        /// 0...2, 1 is the tone's own share.
        public var weight: Double

        public init(tone: UUID, enabled: Bool = true, weight: Double = 1) {
            self.tone = tone
            self.enabled = enabled
            self.weight = weight
        }
    }

    /// The order is the user's order. A tone not listed is on, weight 1, after the listed ones in palette order.
    public var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    /// Every tone on, weight 1, in the given order.
    public init(order: [UUID]) {
        self.init(entries: order.map { Entry(tone: $0) })
    }

    public func entry(for tone: UUID) -> Entry {
        entries.first { $0.tone == tone } ?? Entry(tone: tone)
    }

    /// The ids ordered: listed first, the rest after in their given order.
    public func ordered(_ ids: [UUID]) -> [UUID] {
        let present = Set(ids)
        let listed = entries.map(\.tone).filter(present.contains)
        let seen = Set(listed)
        return listed + ids.filter { !seen.contains($0) }
    }

    public func validated() -> ToneSettings {
        var seen = Set<UUID>()
        var out = [Entry]()
        for e in entries where seen.insert(e.tone).inserted {
            var e = e
            e.weight = WallpaperRange.clamp(e.weight, WallpaperRange.weight, or: 1)
            out.append(e)
        }
        return ToneSettings(entries: out)
    }
}

import Foundation
import KoppsaColor

/// An ordered set of 1 to 12 tones (doc 02, 2).
public struct Palette: Sendable, Hashable, Codable, Identifiable {
    public static let toneRange = 1...12

    public var id: UUID
    public var name: String
    public var tones: [Tone]
    public var source: Source
    /// Mood dial state. The tones are always the base tones; `displayed` applies the dials.
    public var dials: DialState

    public enum ModelError: Error, Sendable, Hashable, Codable {
        case toneCount(Int)
    }

    /// Throws `ModelError.toneCount` when the number of tones is outside 1...12.
    public init(id: UUID = UUID(), name: String, tones: [Tone], source: Source, dials: DialState = .neutral) throws {
        guard Palette.toneRange.contains(tones.count) else { throw ModelError.toneCount(tones.count) }
        self.id = id
        self.name = name
        self.tones = tones
        self.source = source
        self.dials = dials
    }

    enum CodingKeys: String, CodingKey {
        case id, name, tones, source, dials
    }

    /// Decodes and checks the tone count; throws `ModelError.toneCount` outside 1...12.
    /// A missing "dials" key (older files) decodes as neutral dials.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: c.decode(UUID.self, forKey: .id),
            name: c.decode(String.self, forKey: .name),
            tones: c.decode([Tone].self, forKey: .tones),
            source: c.decode(Source.self, forKey: .source),
            dials: c.decodeIfPresent(DialState.self, forKey: .dials) ?? .neutral
        )
        // Tones are found by ID everywhere (selection, the track, roles): a file with two alike is refused.
        guard Set(tones.map(\.id)).count == tones.count else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "two tones share an ID"))
        }
    }

    /// Derived from the tones and their weights; never stored or encoded.
    public var signature: MoodSignature {
        MoodSignature(tones: tones.map(\.color), weights: tones.map(\.weight))
    }

    /// A copy whose weights sum to 1. An all-zero set becomes equal weights.
    public func normalisedWeights() -> Palette {
        var copy = self
        let total = tones.reduce(0) { $0 + $1.weight }
        for i in copy.tones.indices {
            copy.tones[i].weight = total > 0 ? tones[i].weight / total : 1 / Double(tones.count)
        }
        return copy
    }

    public var lockedTones: [Tone] {
        tones.filter(\.locked)
    }
}

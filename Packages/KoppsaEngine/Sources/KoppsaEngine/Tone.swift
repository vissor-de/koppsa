import Foundation
import KoppsaColor

/// One colour in a palette, with its relationships (doc 01, 4; doc 02, 2).
public struct Tone: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var color: OKLCH
    /// Display name, for example "Snow".
    public var name: String?
    /// Share of the source it covers, 0...1.
    public var weight: Double
    /// How much it draws the eye, 0...1.
    public var salience: Double
    public var role: Role?
    /// Protected from shuffles and dials.
    public var locked: Bool
    public var origin: Origin

    public init(
        id: UUID = UUID(),
        color: OKLCH,
        name: String? = nil,
        weight: Double,
        salience: Double = 0,
        role: Role? = nil,
        locked: Bool = false,
        origin: Origin = .manual
    ) {
        self.id = id
        self.color = color
        self.name = name
        self.weight = weight
        self.salience = salience
        self.role = role
        self.locked = locked
        self.origin = origin
    }

    /// "#RRGGBB" of the colour gamut-mapped to sRGB.
    public var hex: String {
        color.mapped(to: .sRGB).hex
    }
}

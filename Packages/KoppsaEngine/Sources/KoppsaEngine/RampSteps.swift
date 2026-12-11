import Foundation

/// Ramp step sets (doc 02, 11.1; 9 and 13 steps from the ramp settings, doc 07 screen 66).
public enum RampSteps: Int, Sendable, Hashable, Codable, CaseIterable {
    case nine = 9, eleven = 11, thirteen = 13

    static let elevenNames = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
    static let elevenTargets = [0.975, 0.945, 0.895, 0.830, 0.750, 0.660, 0.570, 0.480, 0.390, 0.300, 0.235]

    public var names: [Int] {
        switch self {
        case .nine: Array(Self.elevenNames.dropFirst().dropLast())
        case .eleven: Self.elevenNames
        case .thirteen: [25] + Self.elevenNames + [975]
        }
    }

    /// Target L per step, lightest first.
    public var targets: [Double] {
        switch self {
        case .nine: Array(Self.elevenTargets.dropFirst().dropLast())
        case .eleven: Self.elevenTargets
        case .thirteen: [0.990] + Self.elevenTargets + [0.180]
        }
    }
}

import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// Crash sweep: a token file that does not hold together is refused on decode instead of trapping later.
struct TokenCrashSweepTests {
    typealias F = TokenFixtures

    static func roundTrip<T: Codable>(_ value: T, as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONEncoder().encode(value))
    }

    @Test func validSystemStillDecodes() throws {
        let system = F.build(F.example)
        #expect(system.consistencyProblem == nil)
        #expect(try Self.roundTrip(system, as: TokenSystem.self) == system)
    }

    @Test func semanticRefToAMissingRampIsRefused() throws {
        var system = F.build(F.example)
        system.semantic[0].light = StepRef(rampID: "no-such-ramp", step: 0)
        #expect(system.consistencyProblem != nil)
        #expect(throws: DecodingError.self) { try Self.roundTrip(system, as: TokenSystem.self) }
    }

    @Test func semanticRefPastTheLastStepIsRefused() throws {
        var system = F.build(F.example)
        system.semantic[0].dark = StepRef(rampID: system.ramps[0].id, step: 99)
        #expect(throws: DecodingError.self) { try Self.roundTrip(system, as: TokenSystem.self) }
    }

    @Test func duplicateTokenIDsAreRefused() throws {
        var system = F.build(F.example)
        system.semantic.append(system.semantic[0])
        #expect(throws: DecodingError.self) { try Self.roundTrip(system, as: TokenSystem.self) }
    }

    @Test func rampWithTooFewStepsIsRefused() throws {
        var ramp = F.build(F.example).ramps[0]
        ramp.steps.removeLast()
        #expect(throws: DecodingError.self) { try Self.roundTrip(ramp, as: Ramp.self) }
    }

    @Test func rampWithAnOverrideOutOfRangeIsRefused() throws {
        var ramp = F.build(F.example).ramps[0]
        ramp.overrides[42] = OKLCH(L: 0.5, C: 0.1, h: 30)
        #expect(throws: DecodingError.self) { try Self.roundTrip(ramp, as: Ramp.self) }
    }

    @Test func duplicateSemanticIDsDoNotTrapTheExporters() {
        var system = F.build(F.example)
        system.semantic.append(system.semantic[0])
        _ = system.enforcement()
        _ = system.matrix(mode: .light)
    }
}

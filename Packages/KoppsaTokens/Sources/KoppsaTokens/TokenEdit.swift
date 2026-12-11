import Foundation
import KoppsaColor
import KoppsaEngine

/// One designer edit of a token system, as a value, so history can record and replay it.
public enum TokenEdit: Sendable, Hashable, Codable {
    case repoint(tokenID: String, mode: Mode, to: StepRef)
    case setPinned(tokenID: String, Bool)
    case renameRamp(rampID: String, to: String)
    case renameToken(tokenID: String, to: String)
    case addToken(name: String, light: StepRef, dark: StepRef, target: Double?, measuredAgainst: [String])
    case setOverride(rampID: String, step: Int, OKLCH)
    case clearOverride(rampID: String, step: Int)
    case applySuggestion(tokenID: String, mode: Mode, option: SuggestionOption)
    case setRampSteps(rampID: String, RampSteps)
    case setRampStepNames(rampID: String, StepNames)
    case setRampChromaInLights(rampID: String, Double)
    case setRampWarmDarks(rampID: String, Double)
    case setTarget(tokenID: String, Double?)
    case setMeasuredAgainst(tokenID: String, [String])
    case setDarkRule(DarkRule, Bool)
}

extension TokenSystem {
    /// Applies the edit with the matching editing function; throws what that function throws.
    public func applying(_ edit: TokenEdit) throws -> TokenSystem {
        switch edit {
        case let .repoint(tokenID, mode, ref): try repoint(tokenID: tokenID, mode: mode, to: ref)
        case let .setPinned(tokenID, pinned): try setPinned(tokenID: tokenID, pinned)
        case let .renameRamp(rampID, name): try rename(rampID: rampID, to: name)
        case let .renameToken(tokenID, name): try renameToken(tokenID: tokenID, to: name)
        case let .addToken(name, light, dark, target, against):
            try addToken(name: name, light: light, dark: dark, target: target, measuredAgainst: against)
        case let .setOverride(rampID, step, colour): try setOverride(rampID: rampID, step: step, colour)
        case let .clearOverride(rampID, step): try clearOverride(rampID: rampID, step: step)
        case let .applySuggestion(tokenID, mode, option): try applySuggestion(option, to: tokenID, mode: mode)
        case let .setRampSteps(rampID, steps): try setRampSteps(rampID: rampID, steps)
        case let .setRampStepNames(rampID, names): try setRampStepNames(rampID: rampID, names)
        case let .setRampChromaInLights(rampID, amount): try setRampChromaInLights(rampID: rampID, amount)
        case let .setRampWarmDarks(rampID, amount): try setRampWarmDarks(rampID: rampID, amount)
        case let .setTarget(tokenID, target): try setTarget(tokenID: tokenID, target)
        case let .setMeasuredAgainst(tokenID, ids): try setMeasuredAgainst(tokenID: tokenID, ids)
        case let .setDarkRule(rule, on): setDarkRule(rule, on)
        }
    }
}

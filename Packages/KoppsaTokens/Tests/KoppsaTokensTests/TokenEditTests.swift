import Foundation
import Testing
import KoppsaColor
@testable import KoppsaTokens

@Suite struct TokenEditTests {
    typealias F = TokenFixtures

    @Test func everyEditCallsItsFunction() throws {
        let s = F.build([F.white, F.rust])
        let n8 = StepRef(rampID: "neutral", step: 8), r = StepRef(rampID: "ramp-1", step: 7)
        let colour = s.ramps[0].color(at: 3)
        let option = SuggestionOption(step: n8, forRatio: 9, ownWorstRatio: 9, level: "AAA")
        let cases: [(TokenEdit, TokenSystem)] = [
            (.repoint(tokenID: "text.muted", mode: .dark, to: n8), try s.repoint(tokenID: "text.muted", mode: .dark, to: n8)),
            (.setPinned(tokenID: "text.muted", true), try s.setPinned(tokenID: "text.muted", true)),
            (.renameRamp(rampID: "ramp-1", to: "clay"), try s.rename(rampID: "ramp-1", to: "clay")),
            (.renameToken(tokenID: "bg", to: "page.bg"), try s.renameToken(tokenID: "bg", to: "page.bg")),
            (.addToken(name: "chart.one", light: r, dark: n8, target: 3, measuredAgainst: ["bg"]),
             try s.addToken(name: "chart.one", light: r, dark: n8, target: 3, measuredAgainst: ["bg"])),
            (.setOverride(rampID: "ramp-1", step: 3, colour), try s.setOverride(rampID: "ramp-1", step: 3, colour)),
            (.applySuggestion(tokenID: "text.secondary", mode: .light, option: option),
             try s.applySuggestion(option, to: "text.secondary", mode: .light)),
        ]
        for (edit, expected) in cases {
            #expect(try s.applying(edit) == expected)
            let data = try JSONEncoder().encode(edit)
            #expect(try JSONDecoder().decode(TokenEdit.self, from: data) == edit)
        }
        let edited = try s.applying(.setOverride(rampID: "ramp-1", step: 3, colour))
        #expect(try edited.applying(.clearOverride(rampID: "ramp-1", step: 3)) == edited.clearOverride(rampID: "ramp-1", step: 3))
        #expect(throws: TokenError.unknownToken("nope")) { try s.applying(.setPinned(tokenID: "nope", true)) }
        #expect(throws: TokenError.noOverride(rampID: "ramp-1", step: 3)) { try s.applying(.clearOverride(rampID: "ramp-1", step: 3)) }
    }
}

import Testing
import KoppsaColor

/// Doc 02, 15: the max chroma table builds in under 2 seconds (release build).
/// Release only (the budget is for release builds). Run with: swift test -c release --filter Performance
@Suite struct PerformanceTests {
    #if !DEBUG
    @Test(arguments: Gamut.allCases)
    func maxChromaTableBuild(_ gamut: Gamut) {
        let clock = ContinuousClock()
        var table: MaxChromaTable?
        let elapsed = clock.measure { table = MaxChromaTable.build(gamut) }
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        print("MaxChromaTable.build(.\(gamut)): \(seconds) s")
        #expect(table?.gamut == gamut)
        #expect(seconds < 2.0)
    }
    #endif
}

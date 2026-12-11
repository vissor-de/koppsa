#if !DEBUG
import Foundation
import Testing
@testable import KoppsaStore

/// Release-only timing. Run with `swift test -c release --no-parallel --filter Performance`.
@Suite struct ExportPerformanceTests {
    typealias F = StoreFixtures
    typealias S = ExportSetup

    // l) exportAgain of all four formats for an 8-tone system: nothing changed, and with changes.
    @Test func exportAgain() async throws {
        var s = try await S(content: F.eightTones())
        defer { s.cleanUp() }
        try await s.firstExport()

        var slowest = 0.0
        for _ in 0..<5 {
            let t0 = DispatchTime.now().uptimeNanoseconds
            let r = try await s.exportAgain()
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
            #expect(r.result?.written == [])
        }
        print(String(format: "exportAgain, 4 formats, 8 tones, nothing changed: slowest of 5 %.3f ms", slowest))
        #expect(slowest < 50)

        slowest = 0
        for run in 0..<5 {
            try await s.changePalette("Eight \(run)")      // untimed: every file changes
            let t0 = DispatchTime.now().uptimeNanoseconds
            let r = try await s.exportAgain()
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
            #expect(r.result?.written == S.names)
        }
        print(String(format: "exportAgain, 4 formats, 8 tones, every file changed: slowest of 5 %.3f ms", slowest))
        #expect(slowest < 50)
    }
}
#endif

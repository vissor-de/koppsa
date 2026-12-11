#if !DEBUG
import Foundation
import Testing
@testable import KoppsaEngine

/// Audit 6, S17: the photo extraction's speed, guarded here and not in the app suite, where it shared the cores
/// with every other suite. What `ExtractionService.extract` does for fuji.jpg (1800 x 1125): read the file, decode
/// it (the Lab image and the thumbnail), cluster and select 5 tones. Best of 7, so machine load does not fail it;
/// over 80 ms fails (the recorded baseline is 52 ms). Release only, serial, when KOPPSA_SPEED is set.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter ExtractionBenchmark
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct ExtractionBenchmarkTests {
    static let limit = 80.0
    static let baseline = 52.0

    @Test func fujiExtractionBestOfSeven() throws {
        let url = try #require(Bundle.module.url(forResource: "fuji", withExtension: "jpg", subdirectory: "Resources"))
        func extract() throws -> Int {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let decoded = try ImageDecoder.decode(data)
            let clusters = Extraction.clusters(decoded.image, seed: 42)
            return Extraction.select(clusters, count: 5, imageID: UUID()).count
        }
        #expect(try extract() == 5)  // warm up
        let clock = ContinuousClock()
        var times = [Double]()
        for _ in 0..<7 {
            let t = try clock.measure { _ = try extract() }
            times.append(Double(t.components.seconds) * 1000 + Double(t.components.attoseconds) / 1e15)
        }
        let best = times.min()!
        print(String(format: "SPEED extraction fuji.jpg read, decode, cluster, select 5: best %.1f ms of 7 "
                     + "(baseline %.0f, limit %.0f); all %@", best, Self.baseline, Self.limit,
                     times.map { String(format: "%.1f", $0) }.joined(separator: " ")))
        #expect(best < Self.limit)
    }
}
#endif

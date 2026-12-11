import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Crash sweep: a palette file with two tones of one ID is refused on decode (tones are found by ID everywhere).
struct EngineCrashSweepTests {
    @Test func duplicateToneIDsAreRefused() throws {
        let p = Fixtures.fujiDawn
        var twin = p
        twin.tones[1].id = twin.tones[0].id
        let data = try JSONEncoder().encode(twin)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Palette.self, from: data) }
        #expect(try JSONDecoder().decode(Palette.self, from: JSONEncoder().encode(p)) == p)
    }
}

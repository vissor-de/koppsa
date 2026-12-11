import Foundation
import Testing
@testable import KoppsaEngine

/// Audit 1, S28: the 40-character rule for every name Koppsa makes.
struct AuditNameClipTests {
    /// A name the rule accepts: within 40 characters, no space or punctuation at either end.
    static func tidy(_ name: String) -> Bool {
        guard let first = name.first, let last = name.last else { return false }
        return name.count <= 40 && !first.isWhitespace && !last.isWhitespace && !last.isPunctuation
    }

    @Test func longMultiWordNamesAreCutAtAWordBoundary() {
        let raw = "The quiet harbour at dawn with fishing boats and gulls"
        let name = NameClip.clip(raw)
        #expect(name == "The quiet harbour at dawn with fishing")
        #expect(Self.tidy(name) && raw.hasPrefix(name))
        // A boundary right after the 40th character keeps all 40.
        let exact = String(repeating: "abcd ", count: 7) + "abcd efgh"   // 39 characters, then " efgh"
        #expect(NameClip.clip(exact) == String(exact.prefix(39)))
    }

    @Test func noSpaceNamesAreCutAtForty() {
        let name = NameClip.clip(String(repeating: "a", count: 60))
        #expect(name == String(repeating: "a", count: 40))
        // One long word after a short one: the boundary would keep under half, so the cut is at 40.
        let mixed = NameClip.clip("Fuji " + String(repeating: "x", count: 50))
        #expect(mixed.count == 40 && mixed.hasPrefix("Fuji x"))
    }

    @Test func emojiAreNeverSplit() {
        let all = NameClip.clip(String(repeating: "🌅", count: 50))
        #expect(all == String(repeating: "🌅", count: 40) && all.unicodeScalars.allSatisfy { $0 == "🌅" })
        let family = NameClip.clip(String(repeating: "👨‍👩‍👧 ", count: 30))
        #expect(Self.tidy(family) && family.split(separator: " ").allSatisfy { $0 == "👨‍👩‍👧" })
        let flags = NameClip.clip("Sunset " + String(repeating: "🇯🇵", count: 40))
        #expect(flags.count == 40 && flags.hasSuffix("🇯🇵"))
    }

    @Test func noTrailingSpaceOrPunctuation() {
        let name = NameClip.clip("Harbour, dawn, boats, gulls, wind, salt, rope, nets")
        #expect(name == "Harbour, dawn, boats, gulls, wind, salt" && Self.tidy(name))
        #expect(NameClip.clip("  Fuji   dawn \n") == "Fuji dawn")
        #expect(NameClip.clip("Short and sweet!") == "Short and sweet!", "a name within the limit is kept as it is")
    }

    @Test func imageFileNamesLoseTheirExtensionAndSeparators() {
        #expect(NameClip.fromFileName("fuji_dawn-2024.jpg") == "fuji dawn 2024")
        #expect(NameClip.fromFileName("IMG_0042.HEIC") == "IMG 0042")
        #expect(NameClip.fromFileName("photo.final.jpeg") == "photo.final")
        let long = NameClip.fromFileName("the_quiet_harbour_at_dawn-with-fishing-boats-and-gulls.png")
        #expect(long == "the quiet harbour at dawn with fishing" && Self.tidy(long))
        #expect(NameClip.fromFileName(String(repeating: "z", count: 80) + ".png").count == 40)
        #expect(NameClip.fromFileName("🌅_" + String(repeating: "🌊", count: 50) + ".png").count <= 40)
        #expect(NameClip.fromFileName("___.png") == "Image")
    }
}

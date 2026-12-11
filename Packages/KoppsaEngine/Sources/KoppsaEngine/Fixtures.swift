import Foundation
import KoppsaColor

/// Fixed content for tests and for the app's Start screen: the Fuji dawn palette as the design tuned it by hand.
/// Doc 07, 4 quotes what fuji.jpg really gives (build step I3); this fixture keeps the designed tones as a fixed
/// input, so the numbers the unit tests check (16.33, 7.44, 3.55 and the rest) stay put.
public enum Fixtures: Sendable, Hashable {
    // Safe: constant fixture literals, checked by tests.
    public static let fujiDawnImageID = UUID(uuidString: "6C1F0B2E-4D3A-4E8B-9A71-2F5C3D8E0A11")!

    /// Fixed palette ID, so every call returns an identical palette.
    // Safe: constant fixture literals, checked by tests.
    public static let fujiDawnPaletteID = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!

    /// Fuji dawn as designed: Snow, Sunrise, Reed, Fuji, Night with coverage 2, 5, 9, 46 and 38 %. Not what the
    /// engine extracts from fuji.jpg (see ExtractionTuningTests.extracted).
    public static var fujiDawn: Palette {
        let tones: [(String, String, Double)] = [
            ("Snow", "#efeeff", 0.02),
            ("Sunrise", "#fdaa24", 0.05),
            ("Reed", "#c85c2e", 0.09),
            ("Fuji", "#1f40b6", 0.46),
            ("Night", "#050d39", 0.38),
        ]
        let built = tones.enumerated().map { i, t in
            Tone(
                // Safe: constant fixture literals (i < 9), checked by tests.
                id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(i + 1)")!,
                color: OKLCH(hex: t.1)!,
                name: t.0,
                weight: t.2,
                salience: 0,
                role: nil,
                locked: false,
                origin: .image(imageID: fujiDawnImageID)
            )
        }
        // Five tones is always inside 1...12.
        // Safe: a constant fixture palette, checked by tests.
        return try! Palette(
            id: fujiDawnPaletteID,
            name: "Fuji dawn",
            tones: built,
            source: .image(imageID: fujiDawnImageID, fileName: "fuji.jpg")
        )
    }
}

import Testing
@testable import KoppsaColor

@Suite struct MoodSignatureTests {
    /// Fuji dawn, in the order Snow, Sunrise, Reed, Fuji, Night.
    static let fujiHex = ["#efeeff", "#fdaa24", "#c85c2e", "#1f40b6", "#050d39"]
    static let fujiWeights = [0.02, 0.05, 0.09, 0.46, 0.38]

    static func fuji() throws -> MoodSignature {
        let tones = try fujiHex.map { try #require(OKLCH(hex: $0)) }
        return MoodSignature(tones: tones, weights: fujiWeights)
    }

    @Test func fujiDawnSignature() throws {
        let s = try Self.fuji()
        print("Fuji dawn signature: \(s)")
        #expect(abs(s.Lmin - 0.189534) <= 0.0005, "Lmin \(s.Lmin)")
        #expect(abs(s.Lmax - 0.954872) <= 0.0005, "Lmax \(s.Lmax)")
        #expect(abs(s.Lmean - 0.383675) <= 0.0005, "Lmean \(s.Lmean)")
        #expect(abs(s.Cmean - 0.141881) <= 0.0005, "Cmean \(s.Cmean)")
        #expect(abs(s.temperature - -0.574232) <= 0.0005, "temperature \(s.temperature)")
        #expect(abs(s.hueCentre - 272.9496) <= 0.05, "hueCentre \(s.hueCentre)")
        #expect(abs(s.hueSpread - 0.271790) <= 0.0005, "hueSpread \(s.hueSpread)")
        #expect(abs(s.contrast - 0.765339) <= 0.0005, "contrast \(s.contrast)")
    }

    @Test func distanceToItselfIsZero() throws {
        let s = try Self.fuji()
        #expect(s.distance(to: s) == 0)
    }

    @Test func distanceIsSymmetric() throws {
        let a = try Self.fuji()
        let b = MoodSignature(tones: [OKLCH(L: 0.3, C: 0.1, h: 30), OKLCH(L: 0.8, C: 0.05, h: 200)], weights: [3, 1])
        #expect(a.distance(to: b) == b.distance(to: a))
        #expect(a.distance(to: b) > 0)
    }

    @Test func greyscaleIsNeutral() throws {
        let tones = try ["#111111", "#808080", "#EEEEEE"].map { try #require(OKLCH(hex: $0)) }
        let s = MoodSignature(tones: tones, weights: [1, 1, 1])
        #expect(s.temperature == 0)
        #expect(s.hueSpread == 0)
    }

    @Test func weightsAreNormalised() {
        let tones = [OKLCH(L: 0.2, C: 0.1, h: 40), OKLCH(L: 0.6, C: 0.2, h: 250)]
        let a = MoodSignature(tones: tones, weights: [1, 3])
        let b = MoodSignature(tones: tones, weights: [0.25, 0.75])
        #expect(abs(a.Lmean - b.Lmean) <= 1e-15)
        #expect(abs(a.Lmean - 0.5) <= 1e-12)
    }
}

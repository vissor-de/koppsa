import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct FixtureTests {
    @Test func fujiDawnTones() {
        let p = Fixtures.fujiDawn
        #expect(p.name == "Fuji dawn")
        #expect(p.tones.count == 5)
        #expect(p.tones.map(\.name) == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        #expect(p.tones.map(\.weight) == [0.02, 0.05, 0.09, 0.46, 0.38])
        #expect(p.source == .image(imageID: Fixtures.fujiDawnImageID, fileName: "fuji.jpg"))
        for (i, tone) in p.tones.enumerated() {
            #expect(tone.id == UUID(uuidString: "00000000-0000-0000-0000-00000000000\(i + 1)"))
            #expect(tone.origin == .image(imageID: Fixtures.fujiDawnImageID))
            #expect(tone.salience == 0)
            #expect(tone.role == nil)
            #expect(tone.locked == false)
        }
    }

    @Test func hexMatchesSource() {
        let expected = ["#EFEEFF", "#FDAA24", "#C85C2E", "#1F40B6", "#050D39"]
        #expect(Fixtures.fujiDawn.tones.map(\.hex) == expected)
    }

    @Test func fixtureIsStable() {
        #expect(Fixtures.fujiDawn == Fixtures.fujiDawn)
        #expect(Fixtures.fujiDawnImageID == UUID(uuidString: "6C1F0B2E-4D3A-4E8B-9A71-2F5C3D8E0A11"))
    }

    @Test func signatureMatchesB3() {
        let s = Fixtures.fujiDawn.signature
        #expect(abs(s.Lmin - 0.189534) <= 0.0005, "Lmin \(s.Lmin)")
        #expect(abs(s.Lmax - 0.954872) <= 0.0005, "Lmax \(s.Lmax)")
        #expect(abs(s.Lmean - 0.383675) <= 0.0005, "Lmean \(s.Lmean)")
        #expect(abs(s.Cmean - 0.141881) <= 0.0005, "Cmean \(s.Cmean)")
        #expect(abs(s.temperature - -0.574232) <= 0.0005, "temperature \(s.temperature)")
        #expect(abs(s.hueCentre - 272.9496) <= 0.05, "hueCentre \(s.hueCentre)")
        #expect(abs(s.hueSpread - 0.271790) <= 0.0005, "hueSpread \(s.hueSpread)")
        #expect(abs(s.contrast - 0.765339) <= 0.0005, "contrast \(s.contrast)")
    }
}

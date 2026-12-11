import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct ReplayTests {
    static let snow = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let sunrise = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    static let reed = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let fuji = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    static let night = UUID(uuidString: "00000000-0000-0000-0000-000000000005")!

    /// Fuji dawn with Night locked.
    static var base: Palette {
        var p = Fixtures.fujiDawn
        p.tones[4].locked = true
        return p
    }

    static var replayable: [(String, OperationKind)] {
        let suggestion = WhatsMissing.suggestions(for: Fixtures.fujiDawn)[0]
        return [
            ("shuffleTone", firstChanging { .shuffleTone(toneID: reed, strength: 0.35, seed: $0) }),
            ("shufflePalette keepMood", firstChanging { .shufflePalette(mode: .keepMood, strength: 0.35, seed: $0) }),
            ("shufflePalette keepFamily", firstChanging { .shufflePalette(mode: .keepFamily, strength: 0.5, seed: $0) }),
            ("shufflePalette free", firstChanging { .shufflePalette(mode: .free, strength: 0.35, seed: $0) }),
            ("shufflePalette topic", firstChanging {
                .shufflePalette(mode: .topic(target: Fixtures.fujiDawn.signature), strength: 0.35, seed: $0)
            }),
            ("shufflePalette library", firstChanging {
                .shufflePalette(mode: .library(tones: ["#2a6f97", "#e9c46a", "#f4a261", "#264653"].map { OKLCH(hex: $0)! }),
                                strength: 0.35, seed: $0)
            }),
            ("setDials", .setDials(DialState(temperature: 0.4, chroma: -0.3, contrast: 0.2, fade: 0.5))),
            ("split lightness", .split(toneID: fuji, mode: .lightness)),
            ("split hue", .split(toneID: reed, mode: .hue)),
            ("split chroma", .split(toneID: sunrise, mode: .chroma)),
            ("merge", .merge(reed, sunrise)),
            ("remove", .remove(toneID: reed)),
            ("addSuggestion", .addSuggestion(suggestion)),
            ("setColor", .setColor(toneID: fuji, color: OKLCH(hex: "#2a4fc0")!)),
            ("setLock", .setLock(toneID: night, locked: false)),
            ("reorder", .reorder([night, fuji, reed, sunrise, snow])),
            ("rename", .rename("Fuji at noon")),
        ]
    }

    /// The first seed from 1 that gives a changed palette, so every shuffle test has a real change.
    static func firstChanging(_ make: (UInt64) -> OperationKind) -> OperationKind {
        for seed in UInt64(1)...50 {
            let kind = make(seed)
            if (try? Operations.apply(kind, to: base)) != nil { return kind }
        }
        return make(1)
    }

    @Test func everyReplayableKindReplaysExactly() throws {
        for (label, kind) in Self.replayable {
            let before = Self.base
            let after = try Operations.apply(kind, to: before)
            let op = Operation(kind: kind, date: Date(), before: before, after: after)
            let replayed = try Operations.replay(op)
            let lockedKept = replayed.tones.first { $0.id == Self.night }.map { $0.color == before.tones[4].color } ?? false
            print("replay \(label): equal \(replayed == op.after), tones \(after.tones.count), "
                + "Night bit-identical \(lockedKept), \(after.tones.map(\.hex).joined(separator: " "))")
            #expect(after != before, "\(label) changed nothing")
            #expect(replayed == op.after, "\(label)")
            // A second replay, from a decoded copy, gives the same result.
            let decoded = try JSONDecoder().decode(Operation.self, from: JSONEncoder().encode(op))
            #expect(try Operations.replay(decoded) == op.after, "\(label) after Codable")
            // The locked tone stays bit-identical (and in place of its colour) through every kind.
            let night = try #require(replayed.tones.first { $0.id == Self.night }, "\(label)")
            #expect(night.color == before.tones[4].color, "\(label)")
        }
    }

    @Test func extractAndRestoreReturnTheStoredAfter() throws {
        var stored = Fixtures.fujiDawn
        stored.name = "stored"
        for kind in [OperationKind.extract(imageID: Fixtures.fujiDawnImageID, count: 5, seed: 42), .restore(nodeID: UUID())] {
            let op = Operation(kind: kind, date: Date(), before: Self.base, after: stored)
            #expect(try Operations.replay(op) == stored)
            #expect(throws: OperationError.notReplayable) { try Operations.apply(kind, to: Self.base) }
            print("replay \(kind): returns stored after \(try Operations.replay(op) == stored)")
        }
    }

    @Test func lockedToneRefusesColourAndEdits() {
        let p = Self.base
        #expect(throws: EditError.locked) { try Operations.apply(.setColor(toneID: Self.night, color: OKLCH(L: 0.5, C: 0, h: 0)), to: p) }
        #expect(throws: EditError.locked) { try Operations.apply(.split(toneID: Self.night, mode: .lightness), to: p) }
        #expect(throws: EditError.locked) { try Operations.apply(.remove(toneID: Self.night), to: p) }
        #expect(throws: EditError.unknownTone) { try Operations.apply(.setColor(toneID: UUID(), color: OKLCH(L: 0.5, C: 0, h: 0)), to: p) }
        #expect(throws: EditError.unknownTone) { try Operations.apply(.setLock(toneID: UUID(), locked: true), to: p) }
        #expect(throws: EditError.unknownTone) { try Operations.apply(.reorder([Self.snow]), to: p) }
        #expect(throws: OperationError.noChange) { try Operations.apply(.shuffleTone(toneID: Self.night, strength: 0.35, seed: 1), to: p) }
    }
}

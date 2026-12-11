import Foundation
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Describe it: never silent. Each way a Return can end (applied, the model unavailable, a failure, nothing usable,
/// past the deadline) leaves the right state and line, and the field usable again. Fake models only: no window, no
/// on-device model, and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct DescribeNeverSilentTests {
    typealias W = WallpaperTests
    typealias D = WallpaperDescribeTests

    /// Words the built-in vocabulary does not know: only a model could read them.
    static let unknownWords = "the lake by the pier"

    struct Failing: WallpaperIntentModel {
        struct Broken: Error {}
        func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
            throw Broken()
        }
    }

    /// Never answers and ignores cancellation for a long while.
    struct Stuck: WallpaperDescriber {
        var engine: WallpaperDescribeEngine { .model }
        func interpret(_ text: String, tones: [IntentTone]) async -> WallpaperIntent {
            for _ in 0 ..< 600 { try? await Task.sleep(for: .milliseconds(100)) }
            return WallpaperIntent()
        }
    }

    /// Return with `text`; the state after the request is over.
    private static func run(_ d: WallpaperDescribeModel, _ text: String) async {
        d.open()
        await D.type(d, text)
        let focus = d.focusRequest
        d.submit()
        #expect(d.running, "the busy state while it works")
        await d.settle()
        #expect(!d.running, "the field is usable again")
        #expect(d.focusRequest > focus, "and takes the keys back")
    }

    @Test func success() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        d.describer = WallpaperHybridDescriber(model: D.FakeModel(fields: WallpaperModelFields(form: "aurora")))
        await Self.run(d, Self.unknownWords)
        #expect(d.failure == nil && d.applied != nil && editor.recipe.form == .aurora)
    }

    @Test func theModelUnavailable() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let before = editor.recipe
        d.modelUnavailable = true
        await Self.run(d, Self.unknownWords)
        #expect(d.failure == .unavailable && d.applied == nil && editor.recipe == before)
        #expect(d.failure?.message == "Describe it needs Apple Intelligence, which isn’t available on this Mac right now.")
        // The built-in words still work without the model.
        d.close()
        await Self.run(d, "calm grainy waves")
        #expect(d.failure == nil && d.applied != nil)
    }

    @Test func aFailure() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let before = editor.recipe
        d.describer = WallpaperHybridDescriber(model: Failing())
        await Self.run(d, Self.unknownWords)
        #expect(d.failure == .nothing && d.applied == nil && editor.recipe == before)
        #expect(d.failure?.message == "Couldn’t make a wallpaper from that. Try other words.")
    }

    @Test func anEmptyResult() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let before = editor.recipe
        d.describer = WallpaperHybridDescriber(model: D.FakeModel())
        await Self.run(d, Self.unknownWords)
        #expect(d.failure == .nothing && d.applied == nil && editor.recipe == before)
        // A Return on an empty field says so too.
        d.close()
        d.open()
        await D.type(d, "   ")
        d.submit()
        #expect(d.failure == .nothing && !d.running)
    }

    @Test func pastTheDeadline() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let before = editor.recipe
        #expect(KMetrics.Wallpaper.describeTimeout == 30)
        d.describer = Stuck()
        d.timeout = 0.2
        let start = Date()
        await Self.run(d, "calm grainy")
        #expect(Date().timeIntervalSince(start) < 5, "cancelled at the deadline, not when the model gives up")
        #expect(d.failure == .nothing && d.applied == nil && editor.recipe == before)
        // The next key clears the line.
        await D.type(d, "calm grainy waves")
        #expect(d.failure == nil)
    }

    @Test func theLineAndTheFieldSayIt() throws {
        let view = try String(contentsOf: AppSource.root.appendingPathComponent("App/Wallpapers/WallpaperDescribeView.swift"),
                              encoding: .utf8)
        #expect(view.contains("Text(failure.message).foregroundStyle(KColor.textSecondary)"))
        #expect(view.contains("field.isEnabled = !describe.running"))
        #expect(view.contains("ProgressView().controlSize(.mini)"), "the existing busy state")
        // The model's reply is bounded, and it has time for its first, slow request.
        #expect(WallpaperHybridDescriber.defaultTimeout > 3.3 && WallpaperHybridDescriber.defaultTimeout < 30)
    }
}

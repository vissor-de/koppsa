import Foundation
import KoppsaColor
import KoppsaEngine

/// A Mood dial turn in progress: the dial and the measured value asked for so far.
struct DialRun: Sendable, Hashable {
    let dial: DialState.Dial
    var wanted: Double
}

/// The four Mood dials on Iterate (build step H8b; doc 07 6.3, screens 13, 45 and 56). Temperature, Chroma and
/// Contrast show the displayed palette's own mood signature (temperature, Cmean, contrast; doc 02, 6), as the
/// design's numbers do; turning one moves the engine's dial offset so the measured value follows the pointer,
/// and stops where the offset reaches its end. Fade shows the engine's fade amount.
///
/// Each drag, scroll gesture or key run previews while it moves and is one change when it ends.
extension PaletteSession {
    /// The scale each dial's arc is drawn on: temperature -1 ... 1, Cmean 0 ... 0.15, contrast and fade 0 ... 1
    /// (screens 13 and 56: +0.09 at 0.544, 0.122 at 0.815, 0.77 at 0.765, 0.00 at 0).
    static func dialScale(_ dial: DialState.Dial) -> ClosedRange<Double> {
        switch dial {
        case .temperature: -1...1
        case .chroma: 0...0.15
        case .contrast, .fade: 0...1
        }
    }

    /// A value's place on the dial's arc, 0 ... 1.
    static func fraction(_ value: Double, dial: DialState.Dial) -> Double {
        let s = dialScale(dial)
        return min(max((value - s.lowerBound) / (s.upperBound - s.lowerBound), 0), 1)
    }

    /// The number a dial shows; the scale's low end with no palette open (the dials are only drawn with one).
    func dialValue(_ dial: DialState.Dial) -> Double {
        palette.map { DialInverse.measured(dial, of: $0) } ?? Self.dialScale(dial).lowerBound
    }

    func dialFraction(_ dial: DialState.Dial) -> Double { Self.fraction(dialValue(dial), dial: dial) }

    /// A drag, scroll gesture or key run starts.
    func dialBegin(_ dial: DialState.Dial) {
        if let run = dialRun, run.dial != dial { dialEnd(run.dial) }
        dialRun = DialRun(dial: dial, wanted: dialValue(dial))
    }

    /// Moves the asked-for value by `delta` (in the dial's own units) and previews the offset that measures
    /// closest to it. At the end of the offset's range the dial stops: the asked-for value is pulled back to
    /// what is measured, so turning back moves it at once.
    func dialMove(_ dial: DialState.Dial, by delta: Double) {
        guard document != nil, let current = palette else { return }
        if dialRun?.dial != dial { dialBegin(dial) }
        guard var run = dialRun else { return }
        run.wanted += delta
        var dials = current.dials
        dials[dial] = DialInverse.offset(for: run.wanted, dial: dial, palette: current)
        preview(.setDials(dials))
        let now = dialValue(dial)
        let span = Self.dialScale(dial).upperBound - Self.dialScale(dial).lowerBound
        if abs(now - run.wanted) > span * 1e-4 { run.wanted = now }
        dialRun = run
    }

    /// One scroll or key step: 1% of the dial's scale per step.
    func dialStep(_ dial: DialState.Dial, steps: Double) {
        let s = Self.dialScale(dial)
        dialMove(dial, by: steps * (s.upperBound - s.lowerBound) / 100)
    }

    /// The drag, scroll gesture or key run ends: one change, if the dials moved.
    func dialEnd(_ dial: DialState.Dial) {
        guard dialRun?.dial == dial else { return }
        dialRun = nil
        guard let doc = document, let shown = previewPalette else { return }
        if shown.dials != doc.palette.dials {
            commit(.setDials(shown.dials))
        } else if historyPreviewID == nil {
            previewPalette = nil
        }
    }

    /// Double-click: the dial's offset back to zero, as one change.
    func dialReset(_ dial: DialState.Dial) {
        if let run = dialRun { dialEnd(run.dial) }
        guard var dials = document?.palette.dials, dials[dial] != dial.neutral else { return }
        dials[dial] = dial.neutral
        apply(.setDials(dials))
    }
}

import Foundation

/// A continuous value with a range, a zero point and a step: the logic shared by dials, rulers and steppers, kept
/// apart from the views so it can be tested.
///
/// Input comes in runs (a drag, a held arrow key, a scroll gesture). Every change inside a run reports `.change`
/// with the live value; the end of a run reports one `.commit` with the final value, and only when the run moved
/// the value. Values are clamped to the range.
struct KValueModel: Sendable, Hashable {
    enum Input: Sendable, Hashable {
        case dragBegan
        /// Relative movement as a fraction of the range (circular drag on a dial).
        case dragBy(fraction: Double)
        /// Absolute position as a fraction of the range (dragging along a ruler or a track).
        case dragTo(fraction: Double)
        case dragEnded
        /// One arrow-key press or repeat: steps up (positive) or down.
        case keyStep(Int)
        /// The arrow key was released.
        case keyRunEnded
        /// Scroll movement in steps (fractional for trackpads).
        case scroll(steps: Double)
        case scrollEnded
        /// A single adjustment that is its own run (a stepper button, VoiceOver increment).
        case step(Int)
        /// Double-click: back to the zero point.
        case reset
    }

    enum Event: Sendable, Hashable {
        case change(Double)
        case commit(Double)
    }

    let range: ClosedRange<Double>
    let zero: Double
    let step: Double
    private(set) var value: Double
    private(set) var isRunning = false
    private var runStart: Double

    init(value: Double, range: ClosedRange<Double>, zero: Double, step: Double) {
        self.range = range
        self.zero = zero
        self.step = step
        let v = min(max(value, range.lowerBound), range.upperBound)
        self.value = v
        self.runStart = v
    }

    var span: Double { range.upperBound - range.lowerBound }

    /// The value's place along the range, 0 ... 1.
    var fraction: Double { span > 0 ? (value - range.lowerBound) / span : 0 }

    func clamp(_ v: Double) -> Double { min(max(v, range.lowerBound), range.upperBound) }

    /// Takes a value from outside (the binding changed) without reporting anything.
    mutating func sync(_ v: Double) {
        value = clamp(v)
        if !isRunning { runStart = value }
    }

    mutating func handle(_ input: Input) -> [Event] {
        switch input {
        case .dragBegan:
            return begin()
        case .dragBy(let f):
            return begin() + set(value + f * span)
        case .dragTo(let f):
            return begin() + set(range.lowerBound + min(max(f, 0), 1) * span)
        case .keyStep(let n):
            return begin() + set(value + Double(n) * step)
        case .scroll(let steps):
            return begin() + set(value + steps * step)
        case .dragEnded, .keyRunEnded, .scrollEnded:
            return end()
        case .step(let n):
            return end() + begin() + set(value + Double(n) * step) + end()
        case .reset:
            return end() + begin() + set(zero) + end()
        }
    }

    private mutating func begin() -> [Event] {
        guard !isRunning else { return [] }
        isRunning = true
        runStart = value
        return []
    }

    private mutating func set(_ v: Double) -> [Event] {
        let c = clamp(v)
        guard c != value else { return [] }
        value = c
        return [.change(c)]
    }

    private mutating func end() -> [Event] {
        guard isRunning else { return [] }
        isRunning = false
        defer { runStart = value }
        return value != runStart ? [.commit(value)] : []
    }
}

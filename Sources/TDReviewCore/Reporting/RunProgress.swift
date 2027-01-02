/// E156: the lines that say which step a run is at.
public struct RunProgress: Sendable {
    private let clock: RunClock
    private let start: Double

    /// The run begins now.
    public init(clock: RunClock = .monotonic) {
        self.clock = clock
        start = clock.now()
    }

    /// What the run does now, after the whole seconds since it began.
    public func line(_ step: RunStep) -> String {
        let time = String(Int(clock.elapsed(since: start)))
        return String(repeating: " ", count: max(0, 4 - time.count)) + "\(time) s  \(step.text)"
    }
}

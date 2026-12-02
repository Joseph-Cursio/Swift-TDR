import Foundation

/// Counts a property body's calls and times them. swift-property-based stops its trial loop at the
/// first failing trial, so every call after the first failure is a shrink candidate, except the
/// last, which re-runs the shrunk input to record its issues. Accepted shrink steps are therefore
/// the failing calls minus two (the first failure and that final run).
final class ShrinkMeter {
    let name: String
    private let clock = ContinuousClock()
    private let start: ContinuousClock.Instant
    private var calls = 0
    private var failingCalls = 0
    private var firstFailureCall: Int?
    private var firstFailureAt: Duration?

    init(_ name: String) {
        self.name = name
        start = clock.now
    }

    /// Records one body call whose property `holds` (or not) and returns `holds`.
    func note(_ holds: Bool) -> Bool {
        calls += 1
        if !holds {
            failingCalls += 1
            if firstFailureCall == nil {
                firstFailureCall = calls
                firstFailureAt = clock.now - start
            }
        }
        return holds
    }

    /// One line on stdout, read by measure.py.
    func report() {
        let total = clock.now - start
        let first = firstFailureCall.map(String.init) ?? "none"
        let firstAt = firstFailureAt.map { Self.seconds($0) } ?? "none"
        print(
            "SHRINKPROBE name=\(name) calls=\(calls) failing_calls=\(failingCalls) "
                + "first_failure_call=\(first) first_failure_s=\(firstAt) total_s=\(Self.seconds(total))"
        )
    }

    private static func seconds(_ duration: Duration) -> String {
        let (whole, atto) = duration.components
        return String(format: "%.3f", Double(whole) + Double(atto) / 1e18)
    }
}

import RevidCore

/// What one channel's run of an arm produced, after EX-9's isolated reruns.
struct ChannelPhase {
    var tests: [TestRunResult] = []
    var warnings: [String] = []
    var reruns = 0
    /// A process crashed and no test crashed alone (CR1).
    var unreproducedCrash = false

    /// Adds another channel's or batch's results.
    mutating func absorb(_ other: Self) {
        tests += other.tests
        warnings += other.warnings
        reruns += other.reruns
        unreproducedCrash = unreproducedCrash || other.unreproducedCrash
    }
}

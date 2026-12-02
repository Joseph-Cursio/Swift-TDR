/// SW-20, EX-9, NFR-7 (E95): the clock process supervision measures inactivity, the grace period
/// and its scan interval on. ``awake`` is `SuspendingClock`, which stops while the machine sleeps
/// (`CLOCK_UPTIME_RAW` on Darwin, `CLOCK_MONOTONIC` on Linux), so a command frozen with the machine
/// has not been silent for the time it slept; tests inject a clock that stalls.
public struct SupervisionClock: Sendable {
    /// Seconds since an arbitrary origin; never decreases.
    public let now: @Sendable () -> Double

    public init(now: @escaping @Sendable () -> Double) {
        self.now = now
    }

    /// `SuspendingClock`: monotonic, and it does not count the time the machine sleeps.
    public static let awake: Self = {
        let origin = SuspendingClock.now
        return Self { RunClock.seconds(origin.duration(to: SuspendingClock.now)) }
    }()
}

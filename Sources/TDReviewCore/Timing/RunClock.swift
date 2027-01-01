/// NFR-1, NFR-15, SM-8 (E94): the monotonic clock `td-review pr` times its phases with. Its readings
/// go only into ``RunTiming``, the report's separate timing block, never into a structure the
/// byte-identical report is built from; tests inject a fixed clock.
public struct RunClock: Sendable {
    /// A reading of both clocks, for ``suspendedSeconds(since:)``.
    public struct Mark: Sendable {
        /// ``RunClock/now``'s reading.
        public var now: Double
        /// ``RunClock/awake``'s reading, if the clock has one.
        public var awake: Double?
    }

    /// E95: a run whose two clocks differ by no more than this did not sleep (their difference is
    /// the time the machine slept, and the block prints tenths of a second).
    public static let suspensionThreshold = 1.0

    /// Seconds since an arbitrary origin; never decreases.
    public let now: @Sendable () -> Double
    /// E95: seconds on a clock that stops while the machine sleeps, read beside ``now`` so the block
    /// can say how long the run slept; `nil` for a clock without one (the tests' fixed clocks).
    public let awake: (@Sendable () -> Double)?

    public init(now: @escaping @Sendable () -> Double, awake: (@Sendable () -> Double)? = nil) {
        self.now = now
        self.awake = awake
    }

    /// `ContinuousClock`: monotonic, and it keeps counting while the machine sleeps, as the
    /// wall-clock figures NFR-15 compares do. Its ``awake`` reading is `SuspendingClock`, which
    /// does not (``SupervisionClock/awake``, E95).
    public static let monotonic: Self = {
        let origin = ContinuousClock.now
        return Self(now: { seconds(origin.duration(to: ContinuousClock.now)) }, awake: SupervisionClock.awake.now)
    }()

    /// `duration` in seconds.
    public static func seconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return Double(seconds) + Double(attoseconds) / 1e18
    }

    /// The seconds since `start`, a reading of this clock (never negative).
    public func elapsed(since start: Double) -> Double {
        max(0, now() - start)
    }

    /// Both clocks now.
    public func mark() -> Mark {
        Mark(now: now(), awake: awake?())
    }

    /// E95: the seconds the machine slept since `mark`: how much more ``now`` advanced than
    /// ``awake``, when that is more than ``suspensionThreshold``; `nil` otherwise or without an
    /// awake clock.
    public func suspendedSeconds(since mark: Mark) -> Double? {
        guard let awake, let start = mark.awake else {
            return nil
        }
        let awakeElapsed = max(0, awake() - start)
        let suspended = elapsed(since: mark.now) - awakeElapsed
        return suspended > Self.suspensionThreshold ? suspended : nil
    }
}

/// NFR-1, NFR-15, SM-8 (E94): the run's timing block. NFR-1 puts timing in a separate block, so this
/// is the only part of a report that differs between two runs of the same commits: the renderers
/// print it last and the JSON document writes it as its own top-level `timing` object, absent when
/// nothing was measured (a report built outside the pipeline, such as Appendix A's golden).
public struct RunTiming: Hashable, Sendable, Codable {
    /// From the start of the run to the finished report (the workspaces' removal afterwards is not
    /// included).
    public var totalSeconds: Double
    /// Reading both revisions and classifying the tests (§6.4).
    public var classificationSeconds: Double
    /// CL-7's hunks, WL-1's linkage and the findings engine (§7.6–§7.8).
    public var findingsSeconds: Double
    /// The tier's arms, in arm order.
    public var arms: [ArmTiming]
    /// SM-8's denominator: R11's ``ArmTiming/buildAndTestSeconds``; `nil` when R11 did not build
    /// and run its tests, since a head that does not build has no build+test to compare with.
    public var headBuildTestSeconds: Double?
    /// E95: the seconds the machine slept inside ``totalSeconds`` (the continuous clock's elapsed
    /// time less the suspending clock's), when more than ``RunClock/suspensionThreshold``. The
    /// phases running then count it, as the total does; the watchdog does not (SW-20).
    public var suspendedSeconds: Double?

    public init(
        totalSeconds: Double,
        classificationSeconds: Double,
        findingsSeconds: Double,
        arms: [ArmTiming],
        headBuildTestSeconds: Double?,
        suspendedSeconds: Double? = nil
    ) {
        self.totalSeconds = totalSeconds
        self.classificationSeconds = classificationSeconds
        self.findingsSeconds = findingsSeconds
        self.arms = arms.sorted { $0.arm < $1.arm }
        self.headBuildTestSeconds = headBuildTestSeconds
        self.suspendedSeconds = suspendedSeconds
    }

    /// SM-8's cost multiplier (NFR-15): the total ÷ the head build+test; `nil` without one.
    public var multiplier: Double? {
        guard let headBuildTestSeconds, headBuildTestSeconds > 0 else {
            return nil
        }
        return totalSeconds / headBuildTestSeconds
    }

    /// What no phase accounts for: the toolchain and locale probes, keying and scrubbing the arms, the
    /// repeat requests and building the report.
    public var otherSeconds: Double {
        max(0, totalSeconds - classificationSeconds - findingsSeconds - arms.reduce(0) { $0 + $1.seconds })
    }
}

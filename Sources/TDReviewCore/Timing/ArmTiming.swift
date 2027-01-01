/// NFR-15, SM-8 (E94): where one arm's wall time went. Each phase is booked to the arm whose test
/// tree it served: a pure arm's swap back and re-entry build for its hybrid partner's selection
/// (EX-6) or for EX-5's repeats are the pure arm's.
public struct ArmTiming: Hashable, Sendable, Codable {
    public var arm: Arm
    /// Writing the production revision's workspace from its commit (a pure arm, NFR-4).
    public var export = PhaseTime()
    /// EX-10's cutoff resolution, for a production revision with no committed lock file.
    public var resolution = PhaseTime()
    /// SW-8: putting the arm's test tree on disk (a hybrid's overlay, or a pure arm's tree written
    /// back), without the build that follows; `times` counts the swaps.
    public var swap = PhaseTime()
    /// The arm's first build of its test tree, compile repair's rounds included (EX-4); `times`
    /// counts the build processes.
    public var build = PhaseTime()
    /// EX-4: the repair rounds that excluded files in that build.
    public var repairRounds = 0
    /// The re-entry builds after a swap back (EX-6's selection run, EX-5's repeats).
    public var rebuild = PhaseTime()
    /// The arm's own test run per channel: the whole tree for a pure arm, its selection for a
    /// hybrid (EX-2); `times` counts the test invocations.
    public var tests: [String: PhaseTime] = [:]
    /// EX-6: a pure arm's runs of its hybrid partner's selection, per channel.
    public var selectionTests: [String: PhaseTime] = [:]
    /// EX-9: the isolated reruns, one process each, and the rerun of the rest together.
    public var reruns = PhaseTime()
    /// EX-5 phase 2: the repeats, one process each.
    public var repeats = PhaseTime()

    public init(arm: Arm) {
        self.arm = arm
    }

    /// The channels' phases in channel order (NFR-1's sort, so the block reads the same way each run).
    public static func ordered(_ channels: [String: PhaseTime]) -> [(channel: String, time: PhaseTime)] {
        channels.keys.sorted().map { ($0, channels[$0] ?? PhaseTime()) }
    }

    /// Every phase's seconds.
    public var seconds: Double {
        let phases = [export, resolution, swap, build, rebuild, reruns, repeats]
            + Self.ordered(tests).map(\.time) + Self.ordered(selectionTests).map(\.time)
        return phases.reduce(0) { $0 + $1.seconds }
    }

    /// SM-8's head build+test, read from R11: its resolution, its first build in a fresh build
    /// directory and its own test run; not its export, reruns, selection runs, re-entry builds or
    /// repeats, which a plain `build` + `test` of the head would not do.
    public var buildAndTestSeconds: Double {
        Self.ordered(tests).reduce(resolution.seconds + build.seconds) { $0 + $1.time.seconds }
    }

    /// Nothing was timed for the arm (a hybrid skipped or not run).
    public var isEmpty: Bool {
        [export, resolution, swap, build, rebuild, reruns, repeats].allSatisfy(\.isEmpty)
            && tests.values.allSatisfy(\.isEmpty) && selectionTests.values.allSatisfy(\.isEmpty)
    }
}

import TDReviewCore

/// How `td-review pr` runs arms (SW-20, SW-21, EX-5, EX-9, EX-10).
public struct ArmSettings: Hashable, Sendable {
    /// SW-20: seconds a command may show no activity (E16, E110) before the watchdog fires (default 120).
    public var watchdog: Double
    /// Seconds a build may print nothing before it is stopped.
    public var buildInactivity: Double
    /// EX-5: runs per repeated cell, the first included (default 3).
    public var repetitions: Int
    /// EX-9 (E101): at most this many rerun processes per run of an arm's Swift Testing tests (per
    /// batch for XCTest); what they do not reach reads UNATTRIBUTED, unless overtime reaches it (E121).
    public var rerunProcessLimit: Int
    /// E101: a crashed group of more suspects is halved before tests run alone. A half costs one
    /// process; with one trap, halving n suspects costs about 2·log2(n/8) + 8 processes against n
    /// alone.
    public var rerunSplitAbove: Int
    /// E121: at most this many rerun processes more per run of an arm, only after a run that was stopped or wrote no
    /// results: for tests ``rerunProcessLimit`` did not reach, and to find tests that hang only together.
    public var overtimeProcessLimit: Int
    /// E121: those reruns end once the watchdog has stopped this many of them.
    public var overtimeStopLimit: Int
    /// Where workspaces, homes and logs go; removed afterwards unless ``keepWorkspaces``.
    public var scratchRoot: String
    public var keepWorkspaces: Bool
    /// EX-5: runs per repeated hybrid cell (`--repeat-hybrid`, default the same as ``repetitions``).
    public var hybridRepetitions: Int
    /// EX-4: repair rounds per test target (default 5).
    public var repairRounds: Int
    /// EX-2: `--hybrid-full` runs the hybrids on the whole test tree.
    public var hybridFull: Bool
    /// EX-11, CF-1 (E61): variables `.td-review.yml` pins in every test process, beside the profile's.
    public var pinned: [String: String]
    /// NFR-13 (E116): `--pass-env`, the names of the variables every build and test process gets beside TD-Review's
    /// lists.
    public var passedVariables: [String]
    /// EX-10, SW-9: `--resolution-cutoff`, the day a revision with no committed `Package.resolved`
    /// resolves under (default: the run date, UTC).
    public var resolutionCutoff: ResolutionCutoff
    /// EX-10, E102: how td-review pr starts the locale probe; .notConfigured in in-process callers.
    public var localeProbe: LocaleProbeLaunch

    public init(
        scratchRoot: String,
        watchdog: Double = 120,
        buildInactivity: Double = 900,
        repetitions: Int = 3,
        rerunProcessLimit: Int = 100,
        rerunSplitAbove: Int = 8,
        overtimeProcessLimit: Int = 300,
        overtimeStopLimit: Int = 10,
        keepWorkspaces: Bool = false,
        hybridRepetitions: Int? = nil,
        repairRounds: Int = 5,
        hybridFull: Bool = false,
        pinned: [String: String] = [:],
        passedVariables: [String] = [],
        resolutionCutoff: ResolutionCutoff = .runDate(),
        localeProbe: LocaleProbeLaunch = .notConfigured
    ) {
        self.watchdog = watchdog
        self.buildInactivity = buildInactivity
        self.repetitions = repetitions
        self.rerunProcessLimit = rerunProcessLimit
        self.rerunSplitAbove = rerunSplitAbove
        self.overtimeProcessLimit = overtimeProcessLimit
        self.overtimeStopLimit = overtimeStopLimit
        self.scratchRoot = scratchRoot
        self.keepWorkspaces = keepWorkspaces
        self.hybridRepetitions = hybridRepetitions ?? repetitions
        self.repairRounds = repairRounds
        self.hybridFull = hybridFull
        self.pinned = pinned
        self.passedVariables = passedVariables
        self.resolutionCutoff = resolutionCutoff
        self.localeProbe = localeProbe
    }

    /// E121: the overtime one ``SwiftArmRunner/run(selection:preassigned:)`` call starts with.
    var overtime: RerunOvertime { RerunOvertime(processes: overtimeProcessLimit, stops: overtimeStopLimit) }

    /// CF-1, NFR-13: what every test process gets beside TD-Review's own variables.
    var testVariables: [String: String] {
        SwiftBuildEnvironment.testVariables(pinned: pinned, requested: passedVariables)
    }

    /// EX-10, EX-11: the same variables as the report states them, a passed one without its value.
    var describedVariables: [String: String] {
        SwiftBuildEnvironment.describedVariables(pinned: pinned, requested: passedVariables)
    }
}

/// CF-1's core keys as one `.td-review.yml` sets them (E57). Every key is optional; what the file
/// leaves out falls to the profile's default (CF-3).
public struct TDReviewConfig: Hashable, Sendable {
    /// Target names that are test support whatever SW-10 infers (OQ-2).
    public var testSupport: [String]
    /// Paths that are snapshots (IN-6's resource/snapshot class) wherever they sit (CL-2).
    public var snapshots: [GlobPattern]
    /// CF-2: tests whose transitions are notes, as the report prints their keys.
    public var knownFlaky: [String]
    /// EX-1: the tier, 0–2.
    public var tier: Int?
    /// EX-5's k: runs of each repeated cell, the first included.
    public var repetitions: Int?
    /// SW-20: seconds a test run may print nothing before it is stopped.
    public var watchdog: Double?
    /// EX-11: variables pinned in every test process, on top of the profile's own.
    public var pinned: [String: String]
    /// The line each of ``pinned``'s names is on, for an error the profile finds (E61). Empty for a
    /// configuration no file gave.
    public internal(set) var pinnedLines: [String: Int] = [:]

    /// The keys a file may set, sorted. Any other key is an error (CF-1).
    public static let keys = ["known_flaky", "pinned", "repeat", "snapshots", "test_support", "tier", "watchdog"]

    public init(
        testSupport: [String] = [],
        snapshots: [GlobPattern] = [],
        knownFlaky: [String] = [],
        tier: Int? = nil,
        repetitions: Int? = nil,
        watchdog: Double? = nil,
        pinned: [String: String] = [:]
    ) {
        self.testSupport = testSupport
        self.snapshots = snapshots
        self.knownFlaky = knownFlaky
        self.tier = tier
        self.repetitions = repetitions
        self.watchdog = watchdog
        self.pinned = pinned
    }

    /// The classification's part of the file (IN-6, SW-10, CL-2).
    public var declarations: ClassificationDeclarations {
        ClassificationDeclarations(testSupport: testSupport, snapshots: snapshots)
    }
}

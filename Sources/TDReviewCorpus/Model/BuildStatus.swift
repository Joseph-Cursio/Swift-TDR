/// One drawn pull request's buildability (§16 M0) as `corpus build` records it from `td-review pr --tier 0`:
/// R00 builds the base, R11 the head.
public enum BuildStatus: String, CaseIterable, Codable, Hashable, Sendable {
    /// Not built: not screened, no clone, or not reached yet.
    case notRun = "not-run"
    /// Both sides built without compile repair.
    case builds
    /// Both sides built, at least one after EX-4's compile repair (SW-11) excluded a file or gave up a
    /// test target. The repaired side keeps a cause (docs/m0-real-repo-run.md counted the case built).
    case buildsWithRepair = "builds-with-repair"
    /// R00 is `build-failed`, R11 built.
    case baseBroken = "base-broken"
    /// R11 is `build-failed` (E100), R00 built.
    case headBroken = "head-broken"
    /// R00 and R11 are both `build-failed`.
    case bothBroken = "both-broken"
    /// TD-Review exited 3: an arm could not be built or read for a reason outside the code (E13).
    case infra
    /// TD-Review exited 2, exited otherwise unexpectedly, or wrote a report that does not read.
    case toolError = "tool-error"

    /// Whether the pull request's buildability was read: a built or broken side, never `not-run`,
    /// `infra` or `tool-error`. An evaluation draw never rebuilds a settled pull request.
    public var isSettled: Bool {
        switch self {
        case .builds, .buildsWithRepair, .baseBroken, .headBroken, .bothBroken: true
        case .notRun, .infra, .toolError: false
        }
    }
}

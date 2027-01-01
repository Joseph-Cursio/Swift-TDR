/// How far an arm got (RP-1's arm status).
public enum ArmStatus: String, CaseIterable, Hashable, Sendable, Codable {
    /// Built (after any compile repair, EX-4), and its tests ran.
    case ran
    /// The production code did not build: every cell without a cell of its own is DNC(target).
    case buildFailed = "build-failed"
    /// A hybrid arm that cannot be built for structural reasons (EX-3, SW-9): its cells are
    /// HARNESS-INCOMPATIBLE with the status detail as the reason.
    case harnessIncompatible = "harness-incompatible"
    /// The arm could not be built or read for a reason outside the code: its cells are INFRA.
    case infra
    /// Not run: outside the tier, or skipped (the status detail says why).
    case notRun = "not-run"
}

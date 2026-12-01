/// How far an arm got (RP-1's arm status).
public enum ArmStatus: String, Hashable, Sendable, Codable {
    /// Built, and its tests ran.
    case ran
    /// The build failed: every cell of the arm is DNC(target) (EX-4's repair is not built).
    case buildFailed = "build-failed"
    /// The arm could not be built or read for a reason outside the code: its cells are INFRA.
    case infra
    /// Not part of the tier that ran.
    case notRun = "not-run"
}

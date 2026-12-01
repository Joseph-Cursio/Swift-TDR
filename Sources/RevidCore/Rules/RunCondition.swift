/// The condition of a run-level rule (E47).
public enum RunCondition: String, Hashable, Sendable, Codable {
    /// C2: no production diff, yet a test outcome moved.
    case testOnlyOutcomeMoved = "test-only-outcome-moved"
    /// C3: no production diff.
    case testOnly = "test-only"
    /// C4 (static arm): flips outside the touched modules, above a threshold.
    case flipsOutsideTouchedModules = "flips-outside-touched-modules"
    /// CR1: a process crash that no isolated rerun reproduces.
    case unreproducedCrash = "unreproduced-crash"
}

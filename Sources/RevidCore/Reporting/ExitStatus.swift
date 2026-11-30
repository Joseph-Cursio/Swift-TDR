/// Process exit codes (RP-8). Findings alone never give a non-zero exit.
public enum ExitStatus: Int32, Sendable {
    case completed = 0
    case usageOrConfigError = 2
    /// Budget exhausted, infrastructure failure, or `--strict-providers`.
    case partial = 3
    /// An opt-in `--fail-on` gate tripped.
    case gateTripped = 4
}

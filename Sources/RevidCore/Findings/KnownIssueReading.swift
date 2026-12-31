/// How a rule reads an XFAIL cell (E127).
public enum KnownIssueReading: String, Hashable, Sendable {
    /// The test passed: no cell the row reads is PASS or XPASS.
    case pass
    /// It passed, with a known issue not seen on the old code (R11 only, `MatrixRow.hasNewKnownIssue`).
    /// A rule milder than `verify` doesn't take it for a pass.
    case newCodeOnly = "new code only"
    /// The row also passes without its known issue, or the channel can't report one.
    case mixed
}

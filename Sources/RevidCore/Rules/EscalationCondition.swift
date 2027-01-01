/// The cross-row facts that raise a rule's level (§7.7, E46).
public enum EscalationCondition: String, Hashable, Sendable, Codable {
    /// N3: the row links a changed hunk that no N1, N6, M3, M5 or M10 row links.
    case linksUnclaimedHunk = "links-unclaimed-hunk"
    /// X2: the PR has no production diff.
    case testOnlyPR = "test-only-pr"
    /// X2 (E141): the test is still there and plainly switched off, whatever else the PR changes.
    case switchedOff = "switched-off"
    /// X3: the R10 diagnostics name changed hunks, and no new or modified row links any of them.
    case diagnosticHunksUnlinked = "diagnostic-hunks-unlinked"
}

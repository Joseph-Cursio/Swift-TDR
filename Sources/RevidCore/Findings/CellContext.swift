/// What a cell view needs beside the cell: the tier, the arms' notes and the channel's
/// failure-site capability (E39, E40), and how the row's known issues read (E127).
public struct CellContext: Hashable, Sendable {
    public var tier: Tier
    public var assertionSite: Bool
    /// Arm → why it did not run, for arms whose status is `notRun`.
    public var notRunDetails: [Arm: String]
    /// The row's XFAIL cells read as passes (`MatrixRow.knownIssuePasses`).
    public var knownIssuePasses: Bool
    /// R11 has a known issue not seen on the old code (`MatrixRow.hasNewKnownIssue`).
    public var hasNewKnownIssue: Bool

    public init(
        tier: Tier,
        assertionSite: Bool,
        notRunDetails: [Arm: String] = [:],
        knownIssuePasses: Bool = false,
        hasNewKnownIssue: Bool = false
    ) {
        self.tier = tier
        self.assertionSite = assertionSite
        self.notRunDetails = notRunDetails
        self.knownIssuePasses = knownIssuePasses
        self.hasNewKnownIssue = hasNewKnownIssue
    }

    func knownIssueReading(_ arm: Arm) -> KnownIssueReading {
        guard knownIssuePasses else {
            return .mixed
        }
        return arm == .r11 && hasNewKnownIssue ? .newCodeOnly : .pass
    }

    func armDetail(_ arm: Arm) -> String? {
        notRunDetails[arm]
    }
}

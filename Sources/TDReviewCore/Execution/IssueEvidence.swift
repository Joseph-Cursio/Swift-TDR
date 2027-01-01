/// One recorded failure behind a red, declared or XPASS cell (NO-2).
public struct IssueEvidence: Hashable, Sendable, Codable {
    /// How a detail line begins that says ``location`` is the test's declaration, as the runner gave none (NO-2, E77).
    public static let declarationNote = "location: the test's declaration; "

    /// Where the runner says the issue happened, else the test's declaration for a red issue (NO-2,
    /// E77); `nil` when neither is known.
    public var location: IssueLocation?
    /// The runner's headline for the issue, verbatim (it is evidence, not an outcome: NO-1).
    public var message: String
    /// Further lines the runner attached, such as sub-expression values (`double(2) → 4`).
    public var details: [String]
    /// Where the issue sits relative to the test body (NO-3); `nil` for declared issues.
    public var site: FailureSite?
    /// Stack frames, only where the channel's `stack_frames` capability is true (§11.2).
    public var stackFrames: [String]?
    public var provenance: Provenance

    public init(
        location: IssueLocation?,
        message: String,
        details: [String] = [],
        site: FailureSite? = nil,
        stackFrames: [String]? = nil,
        provenance: Provenance = .author
    ) {
        self.location = location
        self.message = message
        self.details = details
        self.site = site
        self.stackFrames = stackFrames
        self.provenance = provenance
    }

    /// NFR-1: issues of one test sort by location, then message, whatever order the
    /// parallel runner recorded them in.
    public static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        switch (lhs.location, rhs.location) {
        case let (left?, right?) where left != right:
            return left < right

        case (nil, .some):
            return false

        case (.some, nil):
            return true

        default:
            if lhs.message != rhs.message { return lhs.message < rhs.message }
            return lhs.details.lexicographicallyPrecedes(rhs.details)
        }
    }
}

/// One row of a draw's run sheet (`sheet.tsv`). Static-screen and build columns are filled by the
/// screen and build steps; the key columns are the human labellers' (VA-7: labels independent of
/// the matrix, so no matrix rows or findings ever appear here). They start empty, and a regenerated
/// sheet keeps what the labellers wrote.
public struct SheetRow: Hashable, Sendable {
    /// `owner/name#N`.
    public var pullRequest: String
    /// The pull request's web address.
    public var url: String
    /// The UTC merge day.
    public var mergedDay: String
    /// The draw's split.
    public var split: String
    /// The inferred merge method.
    public var mergeMethod = ""
    /// The landed pair's base.
    public var landedBase = ""
    /// The landed pair's head.
    public var landedHead = ""
    /// The static-screen strata.
    public var strata: [String] = []
    /// Rows per change class, `U=212 N=12 ...`.
    public var classes = ""
    /// VA-9 (a): rows flagged randomised inputs that the pull request adds or modifies.
    public var randomisedChangedRows = ""
    /// Whether a test declaration or inherited package-level field differs.
    public var testDeclarationDiff = ""
    /// The buildability status.
    public var buildStatus = ""
    /// The base side's buildability cause.
    public var causeBase = ""
    /// The head side's buildability cause.
    public var causeHead = ""
    /// The key columns, `va7_pr_type_labeller_1`, `va7_pr_type_labeller_2`, `va7_pr_type_adjudicated`
    /// and `notes`, as the labellers and the adjudicator wrote them (docs/corpus/labelling-guide.md).
    public var keys = ["", "", "", ""]

    /// A row for a drawn pull request that has not been screened or built yet.
    public init(drawn: DrawnPullRequest, split: CorpusSplit) {
        pullRequest = drawn.id
        url = drawn.url
        mergedDay = drawn.mergedDay.description
        self.split = split.rawValue
    }
}

/// What a run says about a test's known issues (E127), beside the cell's evidence, which on a red cell is the
/// failure's: where they happened in the tests' own files, and whether one was expected and didn't.
public struct KnownIssueRecord: Hashable, Sendable, Codable {
    /// Where known issues happened, sorted (NFR-1). Only places in test files: R01 and R11 run the same ones, while a
    /// line of production code, where a helper may record an issue, can move between the two.
    public var happened: [IssueLocation]
    /// The runner recorded that a known issue didn't happen.
    public var notRecorded: Bool

    public init(happened: [IssueLocation], notRecorded: Bool = false) {
        self.happened = Array(Set(happened)).sorted()
        self.notRecorded = notRecorded
    }
}

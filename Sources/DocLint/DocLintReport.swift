/// The result of linting a repository.
public struct DocLintReport: Sendable {
    /// Every violation, sorted by path, line and message (NFR-1).
    public let violations: [DocLintViolation]
    /// How many files were read.
    public let fileCount: Int
    /// How many IDs were checked, ranges and lists expanded.
    public let referenceCount: Int
    /// How many quoted acceptance strings were checked against an Appendix A golden.
    public let quoteCount: Int

    /// Creates a report.
    public init(violations: [DocLintViolation], fileCount: Int, referenceCount: Int, quoteCount: Int = 0) {
        self.violations = violations
        self.fileCount = fileCount
        self.referenceCount = referenceCount
        self.quoteCount = quoteCount
    }

    /// One line for the end of the run.
    public var summary: String {
        if violations.isEmpty {
            return "doc-lint: \(referenceCount) references in \(fileCount) files resolve to their definitions"
                + (quoteCount == 0 ? "" : "; \(quoteCount) quoted acceptance strings match their goldens")
        }
        let files = Set(violations.map(\.path)).count
        let noun = violations.count == 1 ? "violation" : "violations"
        return "doc-lint: \(violations.count) \(noun) in \(files) of \(fileCount) files"
    }
}

/// The result of linting a repository.
public struct DocLintReport: Sendable {
    /// Every violation, sorted by path, line and message (NFR-1).
    public let violations: [DocLintViolation]
    /// How many files were read.
    public let fileCount: Int
    /// How many IDs were checked, ranges and lists expanded.
    public let referenceCount: Int

    /// One line for the end of the run.
    public var summary: String {
        if violations.isEmpty {
            return "doc-lint: \(referenceCount) references in \(fileCount) files resolve to their definitions"
        }
        let files = Set(violations.map(\.path)).count
        let noun = violations.count == 1 ? "violation" : "violations"
        return "doc-lint: \(violations.count) \(noun) in \(files) of \(fileCount) files"
    }
}

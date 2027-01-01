/// An issue in TD-Review's report: an arm's `build_diagnostics` item or a cell's issue (NO-2).
struct TDReviewIssue: Decodable, Hashable, Sendable {
    var location: TDReviewIssueLocation?
    var message: String
    var details: [String]?

    /// The issue as a compiler line, `path:line:column: error: message`; the message alone when it
    /// has no location.
    var compilerLine: String {
        guard let location else {
            return message
        }
        let column = location.column.map { ":\($0)" } ?? ""
        return "\(location.path):\(location.line)\(column): error: \(message)"
    }
}

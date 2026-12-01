/// E7: an issue recorded against an enclosing suite, with where that suite is declared.
struct SuiteIssue: Sendable {
    var recorded: RecordedIssue
    var suiteLocation: StreamSourceLocation?
}

import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// X3's diagnostic hunks (E46): quoted names in R10 DNC(unit) diagnostics against base symbols.
@Suite("Diagnostic names: R10 DNC(unit) messages name changed base symbols (X3, E46)")
struct SwiftDiagnosticNamesTests {
    /// The located errors as `BuildDiagnostics` records them from a Swift 6.4 build log.
    private static let issues = [
        IssueEvidence(
            location: IssueLocation(path: "Tests/LedgerTests/MoneyTests.swift", line: 22, column: 18),
            message: "cannot find 'truncated' in scope"
        ),
        IssueEvidence(
            location: IssueLocation(path: "Tests/LedgerTests/MoneyTests.swift", line: 30, column: 9),
            message: "value of type 'Ledger.Money' has no member 'convert(_:rate:)'"
        ),
        IssueEvidence(
            location: IssueLocation(path: "Tests/LedgerTests/MoneyTests.swift", line: 31, column: 9),
            message: "incorrect argument label in call (have 'rate:', expected 'at:')",
            details: ["[#ArgumentLabels]"]
        ),
    ]

    private static func hunk(start: Int, base: [String], head: [String]) -> ProductionHunk {
        func symbols(_ names: [String]) -> [ChangedSymbol] {
            names.map { ChangedSymbol(name: $0, container: "Money", display: "\($0)()", kind: "function") }
        }
        return ProductionHunk(
            id: HunkID(path: "Sources/Ledger/Money.swift", start: start, end: start + 2),
            path: "Sources/Ledger/Money.swift",
            module: "Ledger",
            change: .modified,
            spans: HunkSpans(
                preImage: LineSpan(start: start, end: start),
                postImage: LineSpan(start: start, end: start + 2)
            ),
            symbols: HunkSymbols(base: symbols(base), head: symbols(head))
        )
    }

    @Test("Quoted declarations are read from the messages; a member keeps its type; labels and types are not")
    func references() {
        #expect(SwiftDiagnosticNames.references(in: Self.issues) == [
            SwiftDiagnosticReference(name: "convert", container: "Money"),
            SwiftDiagnosticReference(name: "truncated", container: nil),
        ])
        #expect(SwiftDiagnosticNames.references(in: [IssueEvidence(location: nil, message: "the link failed")])
            .isEmpty)
    }

    @Test("Names match base symbols only; every input row gets an entry, merged by key")
    func diagnosticHunks() {
        let truncated = Self.hunk(start: 10, base: ["truncated"], head: [])
        let headOnly = Self.hunk(start: 40, base: [], head: ["convert"])
        let unrelated = Self.hunk(start: 60, base: ["rounded"], head: ["rounded"])
        let dropped = TestKey(module: "LedgerTests", suitePath: ["MoneyTests"], name: "truncates()")
        let silenced = TestKey(module: "LedgerTests", suitePath: ["MoneyTests"], name: "converts()")
        let unknown = IssueEvidence(location: nil, message: "cannot find 'x' in scope")
        let result = SwiftLinkage.diagnosticHunks(
            [
                SwiftDiagnosticInput(row: RowIdentity(key: silenced), issues: [unknown]),
                SwiftDiagnosticInput(row: RowIdentity(key: dropped), issues: [Self.issues[1]]),
                SwiftDiagnosticInput(row: RowIdentity(key: dropped), issues: [Self.issues[0]]),
            ],
            hunks: [truncated, headOnly, unrelated]
        )
        #expect(result == [
            RowDiagnosticHunks(key: silenced, hunks: []),
            RowDiagnosticHunks(key: dropped, hunks: [truncated.id]),
        ])
    }
}

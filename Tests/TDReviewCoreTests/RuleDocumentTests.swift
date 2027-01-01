import Foundation
@testable import TDReviewCore
import Testing

/// FI-5, NZ-4 (E50): `docs/rules.md` is the generated rule document, byte for byte.
@Suite("Rules: the rule document")
struct RuleDocumentTests {
    static let path = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "docs/rules.md")

    @Test("docs/rules.md is current (rewrite with TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument)")
    func current() throws {
        let table = try RuleTable.standard()
        let text = RuleDocument.markdown(table: table, enumeration: try EnumerationCache.report())
        if ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_RULES_DOC"] == "1" {
            try Data(text.utf8).write(to: Self.path)
        }
        let committed = try String(contentsOf: Self.path, encoding: .utf8)
        #expect(committed == text, "rules.md is stale: TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument")
    }
}

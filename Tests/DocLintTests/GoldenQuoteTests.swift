@testable import DocLint
import Foundation
import Testing

@Suite("Quoted acceptance strings occur in the golden they name (§16 M0)")
struct GoldenQuoteTests {
    /// A PRD with one acceptance `cell` and a small Appendix A.
    private static func linter(_ cell: String, m1Golden: String? = "Test quality: 1 of 4") -> GoldenQuoteLinter {
        let text = """
            | ID | Requirement | P | Acceptance criteria |
            |---|---|---|---|
            | TQ-3 | Not read: Appendix A prints "nowhere" | P1 | \(cell) |

            ## Appendix A: Worked example

            ### A.1 Terminal output

            ```text
            3 of 4 execute
              a changed line
            ```

            ### A.4 Commit review

            An older version printed "commits: 4".

            ```text
            history curated (4 commits)
            ```

            ## Appendix B: Adjacent work

            elsewhere
            """
        return GoldenQuoteLinter(
            specification: SourceText(path: "docs/spec.md", text: text, role: .specification), m1Golden: m1Golden
        )
    }

    @Test("A string its golden prints passes, wrapped lines included", arguments: [
        #"Appendix A golden: "3 of 4 execute a changed line""#,
        #"Appendix A.4 prints "history curated (4 commits)""#,
        #"The view reproduces A.1's hunk ("3 of 4 execute")"#,
        #"Appendix A golden (M1 variant): "1 of 4""#,
    ])
    func found(cell: String) {
        let linter = Self.linter(cell)
        #expect(linter.quotes().count == 1)
        #expect(linter.violations().isEmpty)
    }

    @Test("A string the named golden does not print is a violation at the row's line")
    func missing() {
        #expect(Self.linter(#"Appendix A golden: "4 of 4 execute a changed line""#).violations().map(\.description) == [
            #"docs/spec.md:3: TQ-3's acceptance: "4 of 4 execute a changed line" is not in "#
                + "the fenced blocks of Appendix A",
        ])
    }

    @Test("Only the named part counts: another subsection, Appendix B and the full example do not")
    func otherGolden() {
        #expect(Self.linter(#"Appendix A.1 prints "history curated""#).violations().count == 1)
        #expect(Self.linter(#"Appendix A prints "elsewhere""#).violations().count == 1)
        #expect(Self.linter(#"Appendix A golden (M1 variant): "3 of 4 execute""#).violations().count == 1)
    }

    @Test("A string that only the appendix's prose holds is a violation")
    func prose() {
        #expect(Self.linter(#"Appendix A.4 prints "commits: 4""#).violations().count == 1)
        #expect(Self.linter(#"Appendix A prints "commits: 4""#).violations().count == 1)
    }

    @Test("A quote in a sentence that names no golden is not read", arguments: [
        #"Golden headline on Appendix A. Without coverage the line reads "held: n""#,
        #"A fixture prints "PR view first". Appendix A.4"#,
        #"A fixture prints "see Appendix A""#,
        #"Matches Appendix A.<br>A mutation fixture shows "4 of 6""#,
    ])
    func unbound(cell: String) {
        #expect(Self.linter(cell).quotes().isEmpty)
    }

    @Test("A golden that is not there is a violation, not a pass")
    func missingGolden() {
        let linter = Self.linter(#"Appendix A golden (M1 variant): "1 of 4""#, m1Golden: nil)
        #expect(linter.violations().map(\.message) == [
            "TQ-3's acceptance: names docs/conformance/ledger-pr42-m1.txt, which is missing",
        ])
        #expect(Self.linter(#"Appendix A.5 prints "x""#).violations().count == 1)
    }

    @Test("The PRD's own strings are read: TQ-1, TQ-3, TK-7, CM-3, CM-12, CM-15 and UC-5a")
    func repository() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(RepositoryLayout.specification), encoding: .utf8)
        let golden = try String(contentsOf: root.appendingPathComponent(RepositoryLayout.m1Golden), encoding: .utf8)
        let linter = GoldenQuoteLinter(
            specification: SourceText(path: RepositoryLayout.specification, text: text, role: .specification),
            m1Golden: golden
        )
        #expect(Set(linter.quotes().map(\.requirement)) == [
            "CM-3", "CM-12", "CM-15", "TK-7", "TQ-1", "TQ-3", "UC-5a",
        ])
        #expect(linter.violations().isEmpty)
    }
}

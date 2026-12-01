@testable import DocLint

/// A small PRD and decision record for unit tests. Every ID in them is a real one, so this file
/// passes the repository lint; the tests' "unknown" IDs are real IDs this fixture leaves out.
enum SyntheticSpec {
    static let specificationPath = "docs/spec.md"
    static let decisionsPath = "docs/decisions.md"

    static let specification = """
        # Spec

        ## 7. Behavior matrix

        ### 7.4 Execution

        | ID | Requirement | Priority |
        |---|---|---|
        | EX-1 | Tiers | P0 |
        | **EX-2** | Selection | P0 |
        | EX-3 | Swap | P0 |

        ### 12.4 Change detection

        - **SW-13 (P0)** Body hash.
        - **SW-16a (P0) Control-flow weakening.**
        **SW-16b (P1) Property-test harness literals** (CL-3).

        ## Appendix A: Worked example

        ### A.1 Terminal output

        ```text
        | EX-8 | inside a fence: not a definition |
        ## 9. Not a heading inside a fence
        ```

        ## Revision notes (v0.1 → v0.2)

        - **FI-10's headline has a membership rule** (a mention, not a definition)
        | SM-7 study | a first cell that is not the ID alone |
        """

    static let decisions = """
        # Execution decisions

        **E1. Outcome mapping (SW-1).** Text.

        **E2. A thrown error.** Text.

        **D3. A classification letter** in an execution record is not a definition.

        A bold **E4** in the middle of a line is not one either.
        """

    static var definitions: Definitions {
        Definitions.parse(
            specification: SourceText(path: specificationPath, text: specification, role: .specification),
            decisionRecords: [
                DecisionRecord(
                    source: SourceText(path: decisionsPath, text: decisions, role: .decisionRecord),
                    letter: "E"
                ),
            ]
        )
    }

    /// The violations `text` gets as a Swift file (every reference kind) against this spec.
    static func violations(
        in text: String,
        role: FileRole = .swiftSource,
        path: String = "Sources/Example.swift",
        allowlist: [AllowlistEntry] = []
    ) -> [String] {
        DocLinter(definitions: definitions, allowlist: allowlist)
            .check(SourceText(path: path, text: text, role: role))
            .violations
            .map(\.description)
    }

    /// The IDs `ReferenceScanner` reads from `text`, ranges and lists expanded.
    static func ids(_ text: String, kinds: Set<ReferenceKind> = Set(ReferenceKind.allCases)) -> [String] {
        ReferenceScanner(kinds: kinds).scan(text).references.map(\.id)
    }
}

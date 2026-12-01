@testable import DocLint
import Testing

@Suite("Doc-lint allowlist")
struct AllowlistTests {
    private static let notes = """
        # Notes

        ## Revision notes (v0.1 → v0.2)

        - EX-8 was removed.

        ## Requirements

        EX-8 is still cited here.
        """

    private static let entry = AllowlistEntry(
        file: "docs/notes.md",
        id: "EX-8",
        heading: "## Revision notes",
        reason: "the change log names the requirement it removed"
    )

    @Test("An entry covers its ID in its file under its heading, and nowhere else")
    func coversOnlyUnderItsHeading() {
        let violations = SyntheticSpec.violations(
            in: Self.notes, role: .document, path: "docs/notes.md", allowlist: [Self.entry]
        )
        #expect(violations == ["docs/notes.md:9: unknown requirement EX-8"])
    }

    @Test("An entry covers nothing in another file")
    func otherFile() {
        let violations = SyntheticSpec.violations(
            in: Self.notes, role: .document, path: "docs/other.md", allowlist: [Self.entry]
        )
        #expect(violations.count == 2)
    }

    @Test("An entry that matches nothing is itself a violation, at its declaration")
    func unusedEntry() {
        let linter = DocLinter(definitions: SyntheticSpec.definitions, allowlist: [Self.entry])
        let used = linter.lint([SourceText(path: "docs/notes.md", text: Self.notes, role: .document)])
        #expect(used.violations.map(\.message) == ["unknown requirement EX-8"])

        let unused = linter.lint([SourceText(path: "docs/notes.md", text: "nothing", role: .document)])
        #expect(unused.violations.map(\.message) == ["allowlist entry for EX-8 in docs/notes.md matches no reference"])
        #expect(unused.violations.first?.path == "Sources/DocLintTests/AllowlistTests.swift")
    }

    @Test("The repository's entries are few, and each names a change-log heading and a reason")
    func repositoryEntries() {
        #expect(Allowlist.entries.count <= 3)
        for declared in Allowlist.entries {
            #expect(declared.file == RepositoryLayout.specification)
            #expect(declared.heading?.hasPrefix("## Revision notes") == true)
            #expect(!declared.reason.isEmpty)
        }
    }
}

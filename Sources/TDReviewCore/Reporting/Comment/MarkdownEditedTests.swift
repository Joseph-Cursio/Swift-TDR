/// E143 in the comment: below a table of findings, a list of the edited tests in it, each with its place and what was
/// edited. All of that is the repository's text, so it stands in code spans (NFR-14).
enum MarkdownEditedTests {
    /// Ends up as a list in Markdown, so it needs a blank line before and after.
    static func lines(_ entries: [FindingTableEntry]) -> [String] {
        let (edits, hidden) = EditedTest.shown(in: entries)
        guard !edits.isEmpty else {
            return []
        }
        let lines = edits.map { edit in
            let more = edit.more > 0 ? ["and \(edit.more) more"] : []
            let reasons = (edit.reasons.map(MarkdownText.code) + more).joined(separator: "; ")
            return "- \(MarkdownText.code(edit.key.description)) (\(MarkdownText.code(edit.place))): \(reasons)"
        }
        let rest = hidden > 0 ? ["- … \(hidden) more edited: \(MarkdownFindingTable.allHint)"] : []
        return ["**Edited tests**", ""] + lines + rest
    }
}

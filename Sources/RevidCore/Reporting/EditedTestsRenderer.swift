/// E143 in the terminal: below the table, a line for each edited test in it. A finding such as "Possibly weakened" asks
/// the reader to look at the edit; this says what it was and where. Values and names are the repository's, so a line
/// with a character that a terminal wouldn't show as it is, is quoted (D22).
enum EditedTestsRenderer {
    static let heading = "Edited tests:"

    static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        let (edits, hidden) = EditedTest.shown(in: FindingTableRenderer.shown(report, all: all).entries)
        guard !edits.isEmpty else {
            return []
        }
        let lines = edits.map { edit in
            let more = edit.more > 0 ? ["and \(edit.more) more"] : []
            let reasons = (edit.reasons.map(ClassificationTextQuoting.quotedLine) + more).joined(separator: "; ")
            let quoted = ClassificationTextQuoting.quotedLine
            return "  \(quoted(edit.key.description)) (\(quoted(edit.place))): \(reasons)"
        }
        return [heading] + lines + (hidden > 0 ? ["  … \(hidden) more edited (--all)"] : [])
    }
}

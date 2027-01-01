/// E145 in the comment: below a collapsed table of findings, why the cells that did not compile didn't. The main
/// table's findings have it in their own details (``MarkdownWhyDetails``). All of it is the repository's text, so it
/// stands in code spans (NFR-14).
enum MarkdownCompilerMessages {
    /// Ends up as a list in Markdown, so it needs a blank line before and after.
    static func lines(_ entries: [FindingTableEntry]) -> [String] {
        let lines = entries.flatMap { entry -> [String] in
            let row = entry.lead
            return row.cells.flatMap { armCell in
                armCell.cell.issues.prefix(MarkdownWhyDetails.issueCap).compactMap { issue in
                    let messages = MatrixRenderer.compilerLines(issue, of: armCell.cell)
                    guard !messages.isEmpty else {
                        return nil
                    }
                    return "- \(MarkdownText.code(row.key.description)) \(armCell.arm.rawValue): "
                        + messages.map(MarkdownText.code).joined(separator: "; ")
                }
            }
        }
        return lines.isEmpty ? [] : ["**Compiler messages**", ""] + lines
    }
}

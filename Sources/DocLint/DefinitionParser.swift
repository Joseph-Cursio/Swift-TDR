import Foundation

/// Reads definitions from the PRD and the decision records, line by line, outside code fences.
///
/// - A requirement is defined by a table row whose first cell is the ID alone (`| EX-8 |`,
///   `| **EX-8** |`), or by a bold lead followed by its priority (`- **SW-13 (P0)** ...`,
///   `**SW-16a (P0) ...**`). A bold ID without the priority (the revision notes'
///   `- **FI-10's headline ...**`) mentions a requirement; it does not define one.
/// - A section is defined by a numbered heading (`## 12. ...`, `### 12.6 ...`), an appendix
///   heading (`## Appendix A: ...` gives `§A`) or an appendix subsection (`### A.1 ...`).
/// - A decision is defined by a paragraph's bold lead (`**E62. ...**`).
public enum DefinitionParser {
    /// Requirement IDs defined in `source`.
    public static func requirements(in source: SourceText) -> [String: DefinitionSite] {
        collect(in: source, patterns: [requirementRow, requirementLead]) { $0 }
    }

    /// Numbered sections defined in `source`, with the `§`.
    public static func sections(in source: SourceText) -> [String: DefinitionSite] {
        collect(in: source, patterns: [numberedHeading, appendixHeading, appendixSubsection]) { "§" + $0 }
    }

    /// Decisions carrying `letter` defined in `source`.
    public static func decisions(in source: SourceText, letter: Character) -> [String: DefinitionSite] {
        let pattern = regex(#"^\*\*(\#(letter)\d+)\."#)
        return collect(in: source, patterns: [pattern]) { $0 }
    }

    // MARK: - Patterns

    private static let requirementRow = regex(
        #"^\|\s*(?:\*\*)?((?:\#(RequirementFamilies.alternation))-\d+[a-z]?)(?:\*\*)?\s*\|"#
    )
    private static let requirementLead = regex(
        #"^\s*(?:[-*+]\s+|\d+\.\s+)?\*\*((?:\#(RequirementFamilies.alternation))-\d+[a-z]?)\s+\("#
    )
    private static let numberedHeading = regex(#"^#{1,6}\s+(\d+(?:\.\d+)*)\.?\s"#)
    private static let appendixHeading = regex(#"^#{1,6}\s+Appendix\s+([A-Z])\b"#)
    private static let appendixSubsection = regex(#"^#{1,6}\s+([A-Z](?:\.\d+)+)\s"#)

    static func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("doc-lint pattern does not compile: \(pattern) (\(error))")
        }
    }

    // MARK: - Reading

    /// Applies each pattern to every line outside a code fence; group 1, through `key`, is the ID.
    private static func collect(
        in source: SourceText,
        patterns: [NSRegularExpression],
        key: (String) -> String
    ) -> [String: DefinitionSite] {
        var sites: [String: DefinitionSite] = [:]
        for (number, line) in proseLines(of: source.text) {
            let range = NSRange(line.startIndex..., in: line)
            for pattern in patterns {
                guard let match = pattern.firstMatch(in: line, range: range),
                      let idRange = Range(match.range(at: 1), in: line) else { continue }
                let id = key(String(line[idRange]))
                sites[id, default: DefinitionSite(path: source.path, lines: [])].lines.append(number)
                break
            }
        }
        return sites
    }

    /// Numbered lines (1-based) outside fenced code blocks.
    static func proseLines(of text: String) -> [(Int, String)] {
        var result: [(Int, String)] = []
        var inFence = false
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let trimmed = line.drop { $0 == " " || $0 == "\t" }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                continue
            }
            if !inFence {
                result.append((index + 1, String(line)))
            }
        }
        return result
    }
}

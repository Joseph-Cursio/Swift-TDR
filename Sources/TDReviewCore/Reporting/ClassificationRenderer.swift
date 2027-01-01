import Foundation

/// Renders a ``ClassificationResult`` as text or JSON for `td-review classify`.
///
/// RP-9: the class is always written as a word, never only as colour or a symbol.
/// NFR-1: the same inputs always give byte-identical output. FI-9: templates carry no
/// bill-of-health wording; tests run the whole output through ``DenyList``.
public enum ClassificationRenderer {
    /// The text report.
    ///
    /// Layout: header lines (tool and profile versions, base, head, package; RP-1), each
    /// disclosure as `· <line>`, each warning as `warning: <line>`, the changed paths with
    /// their IN-6 class, the class counts, then the rows by class with support-affected rows
    /// collapsed per test target (D24, ``ClassificationRowLayout``). `all` lists support-affected
    /// rows one by one and adds Unchanged rows; otherwise hidden Unchanged rows are counted on
    /// the last line. The IN-6 warning names only its first three paths (D24); the JSON keeps
    /// every warning whole.
    ///
    /// Paths, keys, reasons, warnings and disclosures holding a control character are
    /// C-quoted (``ClassificationTextQuoting``), so each stays on its line (finding 22). Warnings in `alreadyQuoted`
    /// hold quoted names and are printed as they are.
    public static func text(
        result: ClassificationResult, header: ClassificationHeader, all: Bool, alreadyQuoted: Set<String> = []
    ) -> String {
        var lines: [String] = [
            header.versionLine,
            "base: \(header.base) (\(quoted(header.baseSelection)))",
            "head: \(header.head) (\(quoted(header.headSelection)))",
            "package: \(quoted(header.packagePath))",
        ]
        lines += result.disclosures.map { "· \(quoted($0))" }
        lines += result.warnings.map { warning in
            "warning: " + (alreadyQuoted.contains(warning) ? warning : quoted(textWarning(warning, result: result)))
        }

        lines.append("")
        lines.append("Changed paths (\(result.changedPaths.count)):")
        lines += table(result.changedPaths.map { [$0.pathClass.rawValue, $0.change.rawValue, quoted($0.path)] })

        lines.append("")
        lines.append(testsLine(result))
        let layout = ClassificationRowLayout(result: result, all: all)
        lines += layout.lines

        if layout.collapsedRows {
            lines.append("support-affected rows collapsed per test target (--all lists them)")
        }
        let hidden = layout.hiddenUnchanged
        if hidden > 0 {
            lines.append("\(hidden) unchanged \(hidden == 1 ? "row" : "rows") hidden (--all shows them)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The JSON report: pretty-printed with sorted keys and unescaped slashes, top level
    /// `{"schema_version": "0.1", "header": ..., "result": ...}` (``ClassificationReport``).
    public static func json(result: ClassificationResult, header: ClassificationHeader) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(ClassificationReport(header: header, result: result))
    }

    /// `Tests: N (a <class> · b <class> ...)`, in ``ClassificationResult/classCounts`` order.
    private static func testsLine(_ result: ClassificationResult) -> String {
        let counts = result.classCounts.map { "\($0.1) \($0.0.rawValue)" }
        return "Tests: \(result.rows.count)" + (counts.isEmpty ? "" : " (\(counts.joined(separator: " · ")))")
    }

    /// D24: the IN-6 warning, when it is the one built from the result's `other` paths, names
    /// only the first three; every other warning is printed whole.
    private static func textWarning(_ warning: String, result: ClassificationResult) -> String {
        ClassificationDisclosures.shownWarning(
            warning, changedPaths: result.changedPaths, outsidePaths: result.outsidePaths,
            whereListed: ClassificationDisclosures.listedUnderChangedPaths
        )
    }

    private static func quoted(_ text: String) -> String {
        ClassificationTextQuoting.quoted(text)
    }

    /// Rows indented by two spaces, columns separated by two spaces and padded to the
    /// widest cell; the last cell of a row is never padded, so no line has trailing spaces.
    private static func table(_ rows: [[String]]) -> [String] {
        let columnCount = rows.map(\.count).max() ?? 0
        let widths = (0..<columnCount).map { column in
            rows.compactMap { column < $0.count - 1 ? $0[column].count : nil }.max() ?? 0
        }
        return rows.map { cells in
            let padded = cells.enumerated().map { column, cell in
                column == cells.count - 1 ? cell : cell.padding(toLength: widths[column], withPad: " ", startingAt: 0)
            }
            return "  " + padded.joined(separator: "  ")
        }
    }
}

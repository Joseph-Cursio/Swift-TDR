import Foundation

/// A draw's run sheet as tab-separated values: one header row, then one row per pull request in
/// draw order, ending with the empty key columns. Every field has its tabs, carriage returns and
/// line feeds replaced by a space, since repository names and paths are third-party text (in
/// NFR-14's spirit), and a field holding a `"` is quoted as spreadsheets quote it (wrapped in `"`,
/// inner quotes doubled), so a labeller's quote survives a spreadsheet's round trip.
public enum RunSheet {
    /// The header row's columns.
    public static let columns = [
        "pr", "url", "merged_day", "split", "merge_method", "landed_base", "landed_head", "strata", "classes",
        "randomised_changed_rows", "test_declaration_diff", "build_status", "cause_base", "cause_head",
        "va7_pr_type_labeller_1", "va7_pr_type_labeller_2", "va7_pr_type_adjudicated", "notes",
    ]

    /// The key columns, last in every row.
    public static let keyColumns = [
        "va7_pr_type_labeller_1", "va7_pr_type_labeller_2", "va7_pr_type_adjudicated", "notes",
    ]

    /// The sheet's text.
    public static func tsv(_ rows: [SheetRow]) -> String {
        var lines = [columns.joined(separator: "\t")]
        for row in rows {
            let fields = [
                row.pullRequest, row.url, row.mergedDay, row.split, row.mergeMethod, row.landedBase,
                row.landedHead, row.strata.joined(separator: ","), row.classes, row.randomisedChangedRows,
                row.testDeclarationDiff, row.buildStatus, row.causeBase, row.causeHead,
            ] + (0..<keyColumns.count).map { row.keys.indices.contains($0) ? row.keys[$0] : "" }
            lines.append(fields.map { quoted(sanitised($0)) }.joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// A sheet's bytes as text: UTF-8 (a byte-order mark is dropped), or UTF-16 when it starts with a
    /// UTF-16 byte-order mark (a spreadsheet's "Unicode Text"). Anything else throws
    /// ``CorpusError/invalidInput(_:)`` naming `path`, since its key columns would otherwise be lost.
    public static func text(of bytes: Data, path: String) throws -> String {
        if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]),
           let text = String(bytes: bytes, encoding: .utf16) {
            return text
        }
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            throw CorpusError.invalidInput(
                "\(path) is not UTF-8 text; re-save it as UTF-8 tab-separated text (its key columns would otherwise "
                    + "be lost)"
            )
        }
        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    /// The key columns of a sheet's text by pull request, so a regenerated sheet keeps them; rows
    /// whose key columns are all empty give nothing, and so does a text with no line. The text is read
    /// as spreadsheets write it (``TSVRecords``): a quoted cell may hold tabs and line breaks, which
    /// become spaces in the key, and `""` reads as `"`; an unquoted field keeps any other separator
    /// character. A text whose first line is not the header or lacks a key column, a quoted field left
    /// open, or a data row whose first field is not a pull-request id (`owner/name#N`) throws
    /// ``CorpusError/invalidInput(_:)`` naming `path`, so no key is dropped silently.
    public static func keys(fromTSV text: String, path: String = "sheet.tsv") throws -> [String: [String]] {
        let records = try TSVRecords.parse(text, path: path)
        guard let header = records.first else {
            return [:]
        }
        let missing = ([columns[0]] + keyColumns).filter { !header.contains($0) }
        guard header.first == columns.first, missing.isEmpty else {
            let named = missing.isEmpty ? "its first column is not pr" : "it lacks " + missing.joined(separator: ", ")
            throw CorpusError.invalidInput(
                "\(path) does not start with the run sheet's header (\(named)); its key columns cannot be kept"
            )
        }
        let positions = keyColumns.map { header.firstIndex(of: $0) }
        var keys: [String: [String]] = [:]
        for (offset, fields) in records.enumerated().dropFirst() {
            guard fields.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else {
                continue
            }
            guard let pullRequest = fields.first, isPullRequestID(pullRequest) else {
                throw CorpusError.invalidInput(
                    "\(path) has a row (record \(offset + 1)) whose first field is not a pull request (owner/name#N); "
                        + "its key columns cannot be kept"
                )
            }
            let values = positions.map { position in
                sanitised(position.flatMap { fields.indices.contains($0) ? fields[$0] : nil } ?? "")
            }
            if values.contains(where: { !$0.isEmpty }) {
                keys[pullRequest] = values
            }
        }
        return keys
    }

    /// Whether `field` reads `owner/name#N`.
    static func isPullRequestID(_ field: String) -> Bool {
        guard let hash = field.lastIndex(of: "#"), let slash = field.firstIndex(of: "/"), slash < hash else {
            return false
        }
        let number = field[field.index(after: hash)...]
        let owner = field[..<slash]
        let name = field[field.index(after: slash)..<hash]
        return !owner.isEmpty && !name.isEmpty && !name.contains("/") && !number.isEmpty
            && number.allSatisfy(\.isASCII) && number.allSatisfy(\.isNumber)
            && !field.contains(where: \.isWhitespace)
    }

    /// `field` quoted as spreadsheets quote it when it holds a `"`: wrapped in `"`, inner quotes
    /// doubled. A field without one is unchanged.
    static func quoted(_ field: String) -> String {
        field.contains("\"") ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : field
    }

    /// `field` with every tab, carriage return and line feed replaced by a space.
    public static func sanitised(_ field: String) -> String {
        String(field.unicodeScalars.map { ["\t", "\r", "\n"].contains($0) ? " " : Character($0) })
    }
}

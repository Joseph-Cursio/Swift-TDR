import Foundation

/// E143: one edited test of the report's table: where it is, and what the classifier read of the edit (CL-3).
struct EditedTest {
    /// At most this many reasons are shown for one test; `td-review classify` and the JSON have every one.
    static let reasonCap = 5
    /// At most this many scalars of a reason, or of each side of its arrow.
    static let lengthCap = 160, sideCap = 80
    /// What two long values keep of what they begin with alike.
    private static let sharedLead = 10

    private static let arrow = " → "

    var key: TestKey
    /// `Tests/LibTests/PriceTests.swift:12`, the line on which the test starts.
    var place: String
    /// What changed, shortened; "restructured" when that is all that was read.
    var reasons: [String]
    /// How many more reasons there are.
    var more: Int

    /// `nil` for a test that wasn't edited.
    init?(_ row: MatrixRow) {
        guard [.modifiedAssertive, .modifiedInput, .modifiedStructural].contains(row.changeClass) else {
            return nil
        }
        key = row.key
        place = row.line.map { "\(row.file):\($0)" } ?? row.file
        let all = row.facts.reasons.isEmpty ? ["restructured"] : row.facts.reasons
        reasons = all.prefix(Self.reasonCap).map(Self.shortened)
        more = all.count - reasons.count
    }

    /// The edits of `entries`: of each row, and of a group's first rows, since each of them was edited in its own way.
    /// `hidden` counts the edited tests of groups that have more.
    static func shown(in entries: [FindingTableEntry]) -> (edits: [Self], hidden: Int) {
        let all = entries.map { $0.editedRows.compactMap(Self.init) }
        let shown = all.map { $0.prefix(FindingTableEntry.editedRowCap) }
        return (shown.flatMap(\.self), all.reduce(0) { $0 + $1.count } - shown.reduce(0) { $0 + $1.count })
    }

    /// `reason` at a length that a line can hold. Of an old and a new value it keeps both, from where they begin to
    /// differ: two long texts can be the same for a page. Of anything else it keeps the start and the end.
    static func shortened(_ reason: String) -> String {
        guard let (before, new) = sides(of: reason) else {
            let scalars = reason.unicodeScalars
            return scalars.count <= lengthCap ? reason
                : String(scalars.prefix(sideCap)) + "…" + String(scalars.suffix(lengthCap - sideCap - 1))
        }
        // The words before the old value: `expected`, `case`, or nothing.
        let label = before.firstIndex(of: " ").map { String(before[...$0]) } ?? ""
        var (old, head) = (String(before.dropFirst(label.count)), new)
        if max(old.unicodeScalars.count, head.unicodeScalars.count) > sideCap {
            let alike = zip(old.unicodeScalars, head.unicodeScalars).prefix { $0 == $1 }.count
            if alike > sharedLead {
                old = "…" + String(old.unicodeScalars.dropFirst(alike - sharedLead))
                head = "…" + String(head.unicodeScalars.dropFirst(alike - sharedLead))
            }
        }
        return label + old.shortened(to: sideCap) + arrow + head.shortened(to: sideCap)
    }

    /// What stands before and after the one arrow of `reason` that isn't in a string, or `nil` without such a one.
    private static func sides(of reason: String) -> (old: String, new: String)? {
        var parts = [""]
        var inString = false
        for (index, piece) in reason.components(separatedBy: arrow).enumerated() {
            if index > 0, inString {
                parts[parts.count - 1] += arrow + piece
            } else if index > 0 {
                parts.append(piece)
            } else {
                parts[0] = piece
            }
            var isEscaped = false
            for scalar in piece.unicodeScalars {
                if scalar == "\"", !isEscaped { inString.toggle() }
                isEscaped = scalar == "\\" && !isEscaped
            }
        }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }
}

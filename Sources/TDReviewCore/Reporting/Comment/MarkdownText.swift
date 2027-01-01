import Foundation

/// NFR-14 (E56): what a test, runner or repository supplies reaches the comment only inside a code
/// span, a `<code>` element or a fenced block, never as Markdown or HTML; TD-Review's own texts are
/// escaped as prose.
enum MarkdownText {
    /// A code span that holds `text` literally: its fence is one backtick longer than the longest
    /// backtick run inside, and a line break reads as a space.
    static func code(_ text: String) -> String {
        let flat = singleLine(text)
        guard !flat.isEmpty else {
            return "` `"
        }
        let fence = String(repeating: "`", count: longestRun(of: "`", in: flat) + 1)
        // CommonMark strips one space from each side when both are there, and a backtick next to
        // the fence would lengthen it, so either case gets a space of padding.
        let edgeTick = flat.unicodeScalars.first == "`" || flat.unicodeScalars.last == "`"
        let spaced = flat.hasPrefix(" ") && flat.hasSuffix(" ")
        let pad = edgeTick || spaced ? " " : ""
        return fence + pad + flat + pad + fence
    }

    /// TD-Review's own text as prose: ASCII punctuation Markdown or HTML would act on is
    /// backslash-escaped. A `|` is left to ``cell(_:)``, which escapes it where it matters.
    static func prose(_ text: String) -> String {
        var escaped = ""
        for character in singleLine(text) {
            if proseSpecials.contains(character) {
                escaped.append("\\")
            }
            escaped.append(character)
        }
        return escaped
    }

    /// A rule text (§7.7's verbatim wording, TD-Review's own): its backtick-quoted parts as code spans,
    /// the rest as prose. An unpaired backtick reads as prose.
    static func ruleText(_ text: String) -> String {
        let parts = text.split(separator: "`", omittingEmptySubsequences: false).map(String.init)
        guard !parts.count.isMultiple(of: 2) else {
            return prose(text)
        }
        let rendered = parts.enumerated().map { index, part in
            index.isMultiple(of: 2) ? prose(part) : code(part)
        }
        return rendered.joined()
    }

    /// Text inside an HTML element (`<summary>`, `<code>`): the characters HTML acts on as entities.
    static func html(_ text: String) -> String {
        singleLine(text)
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// A `<code>` element for user text inside HTML, where Markdown's code spans do not apply.
    static func htmlCode(_ text: String) -> String {
        "<code>\(html(text))</code>"
    }

    /// A table cell: GFM ends a cell at any unescaped `|`, even inside a code span.
    static func cell(_ markdown: String) -> String {
        markdown.replacingOccurrences(of: "|", with: "\\|")
    }

    /// A GFM table: the header row, the delimiter row, then one row per entry, every cell escaped.
    static func table(header: [String], rows: [[String]]) -> [String] {
        let line = { (cells: [String]) in "| " + cells.map(cell).joined(separator: " | ") + " |" }
        return [line(header), "|" + String(repeating: "---|", count: header.count)] + rows.map(line)
    }

    /// A fenced `text` block holding `lines` literally: the fence is longer than any backtick run
    /// inside, so no line can close it.
    static func fenced(_ lines: [String]) -> [String] {
        let flat = lines.map(singleLine)
        let run = flat.map { longestRun(of: "`", in: $0) }.max() ?? 0
        let fence = String(repeating: "`", count: max(3, run + 1))
        return [fence + "text"] + flat + [fence]
    }

    /// `lines` joined by CommonMark hard breaks (a trailing backslash), so each prints on its own
    /// line inside one paragraph.
    static func hardBreaks(_ lines: [String]) -> [String] {
        lines.enumerated().map { index, line in index == lines.count - 1 ? line : line + "\\" }
    }

    /// `text` on one line, with a bidirectional control, which could reorder what a reader sees, as `\u{202e}` (E143).
    static func singleLine(_ text: String) -> String {
        let flat = String(text.map { $0.isNewline ? " " : $0 })
        guard flat.unicodeScalars.contains(where: ClassificationTextQuoting.isBidirectional) else {
            return flat
        }
        let shown = flat.unicodeScalars.map { scalar in
            ClassificationTextQuoting.isBidirectional(scalar)
                ? "\\u{\(String(scalar.value, radix: 16))}" : String(scalar)
        }
        return shown.joined()
    }

    /// By scalars: a backtick with a combining mark is another `Character`, and still a backtick to Markdown.
    static func longestRun(of character: Unicode.Scalar, in text: String) -> Int {
        var longest = 0
        var current = 0
        for each in text.unicodeScalars {
            current = each == character ? current + 1 : 0
            longest = max(longest, current)
        }
        return longest
    }

    private static let proseSpecials: Set<Character> = [
        "\\", "`", "*", "_", "[", "]", "<", ">", "&", "#", "~", "!",
    ]
}

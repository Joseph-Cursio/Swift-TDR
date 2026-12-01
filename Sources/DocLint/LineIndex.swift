import Foundation

/// Maps UTF-16 offsets in a file to 1-based line numbers and, for Markdown, to the nearest
/// level-1 or level-2 heading above them (the allowlist's context).
struct LineIndex {
    /// UTF-16 offset where each line starts; `lineStarts[0] == 0`.
    private let lineStarts: [Int]
    /// `(line, heading text)` for each `#` / `##` heading outside code fences, ascending.
    private let headings: [(line: Int, text: String)]

    init(text: String, markdown: Bool) {
        var starts = [0]
        var offset = 0
        for unit in text.utf16 {
            offset += 1
            if unit == 0x0A { starts.append(offset) }
        }
        lineStarts = starts
        headings = markdown ? DefinitionParser.proseLines(of: text).compactMap { number, line in
            guard line.hasPrefix("# ") || line.hasPrefix("## ") else { return nil }
            return (number, line.trimmingCharacters(in: .whitespaces))
        } : []
    }

    /// The 1-based line holding `offset`.
    func line(at offset: Int) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }

    /// The nearest `#` / `##` heading at or above `line`, with its hashes (`## Revision notes ...`).
    func heading(above line: Int) -> String? {
        headings.last { $0.line <= line }?.text
    }
}

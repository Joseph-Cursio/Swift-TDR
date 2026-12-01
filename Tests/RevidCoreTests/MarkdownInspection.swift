import Foundation

/// Reads a rendered comment the way GFM would, closely enough for the RP-4 tests: table rows, cell
/// boundaries, and what is left outside fenced blocks, code spans and `<code>` elements.
enum MarkdownInspection {
    /// The comment's lines outside fenced blocks.
    static func outsideFences(_ text: String) -> [String] {
        var lines: [String] = []
        var fence: String?
        for line in text.components(separatedBy: "\n") {
            let ticks = String(line.prefix { $0 == "`" })
            if let open = fence {
                if ticks.count >= open.count, line.allSatisfy({ $0 == "`" }) {
                    fence = nil
                }
                continue
            }
            if ticks.count >= 3 {
                fence = ticks
                continue
            }
            lines.append(line)
        }
        return lines
    }

    /// `line` with its code spans removed (a backtick run closes only on a run of the same length;
    /// a backslash-escaped backtick opens none) and its `<code>` elements removed. HTML still
    /// parses tags inside `<code>`, so an element holding a raw `<` or `>` is left in place.
    static func withoutCode(_ line: String) -> String {
        var result = ""
        let characters = Array(line)
        var index = 0
        while index < characters.count {
            if characters[index] == "\\", index + 1 < characters.count {
                result.append(characters[index])
                result.append(characters[index + 1])
                index += 2
                continue
            }
            guard characters[index] == "`" else {
                result.append(characters[index])
                index += 1
                continue
            }
            let run = runLength(characters, from: index)
            if let close = closing(characters, from: index + run, length: run) {
                index = close + run
            } else {
                result += String(repeating: "`", count: run)
                index += run
            }
        }
        return result.replacingOccurrences(of: "<code>[^<>]*</code>", with: "", options: .regularExpression)
    }

    /// The pipes GFM would split a table row on: those no backslash escapes.
    static func unescapedPipes(_ line: String) -> Int {
        var count = 0
        var escaped = false
        for character in line {
            if character == "|", !escaped {
                count += 1
            }
            escaped = character == "\\" && !escaped
        }
        return count
    }

    /// Table rows (header, delimiter and body) outside fenced blocks.
    static func tableLines(_ text: String) -> [String] {
        outsideFences(text).filter { $0.hasPrefix("|") }
    }

    /// Body rows of every table: neither the header nor the delimiter.
    static func bodyRows(_ text: String) -> [String] {
        tableLines(text).filter { !$0.hasPrefix("| Level |") && !$0.hasPrefix("|---") }
    }

    /// A body row's first cell.
    static func firstCell(_ row: String) -> String {
        String(row.dropFirst(2).prefix { $0 != "|" }).trimmingCharacters(in: .whitespaces)
    }

    private static func runLength(_ characters: [Character], from start: Int) -> Int {
        var end = start
        while end < characters.count, characters[end] == "`" {
            end += 1
        }
        return end - start
    }

    private static func closing(_ characters: [Character], from start: Int, length: Int) -> Int? {
        var index = start
        while index < characters.count {
            guard characters[index] == "`" else {
                index += 1
                continue
            }
            let run = runLength(characters, from: index)
            if run == length {
                return index
            }
            index += run
        }
        return nil
    }
}

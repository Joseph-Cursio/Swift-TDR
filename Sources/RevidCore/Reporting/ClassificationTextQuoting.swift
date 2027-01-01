/// C-style quoting for strings in the text report, like git's `core.quotePath` (finding 22, D22).
///
/// A string with no control character, quote, backslash or bidirectional control is returned
/// as is. Otherwise it is wrapped in double quotes, with `\a \b \t \n \v \f \r` for those
/// characters, `\"` and `\\` for a quote and a backslash, and three-digit octal escapes of the
/// UTF-8 bytes for every other control character (C0, DEL, C1), the Unicode line and paragraph
/// separators, and the bidirectional controls (U+200E, U+200F, U+202A–U+202E, U+2066–U+2069).
/// So one path, key or warning always stays on one line, its quoted form is unambiguous (a
/// literal `"a\nb"` and a name with a newline quote differently), a pull request cannot
/// visually reorder a line, and other non-ASCII text stays readable.
enum ClassificationTextQuoting {
    /// Characters with a short escape inside quotes.
    private static let namedEscapes: [Unicode.Scalar: String] = [
        "\u{07}": "\\a", "\u{08}": "\\b", "\t": "\\t", "\n": "\\n", "\u{0B}": "\\v", "\u{0C}": "\\f",
        "\r": "\\r", "\"": "\\\"", "\\": "\\\\",
    ]

    /// `text`, quoted when it holds a character that needs an escape.
    static func quoted(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: needsEscape) else { return text }
        var result = "\""
        for scalar in text.unicodeScalars {
            if let escape = namedEscapes[scalar] {
                result += escape
            } else if needsEscape(scalar) {
                result += String(scalar).utf8.map { "\\" + octal($0) }.joined()
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }

    /// `text`, a line that may name paths and may have quoted some of them itself: quoted only when it still holds a
    /// character that a terminal or a reader wouldn't show as it is.
    static func quotedLine(_ text: String) -> String {
        text.unicodeScalars.contains { needsEscape($0) && $0 != "\"" && $0 != "\\" } ? quoted(text) : text
    }

    /// D22: C0 controls, DEL, C1 controls, U+2028 / U+2029, `"`, `\`, and the bidirectional
    /// controls U+200E, U+200F, U+202A–U+202E and U+2066–U+2069.
    private static func needsEscape(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return value < 0x20
            || (0x7F...0x9F).contains(value)
            || value == 0x2028 || value == 0x2029
            || scalar == "\"" || scalar == "\\"
            || isBidirectional(scalar)
    }

    static func isBidirectional(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return value == 0x200E || value == 0x200F
            || (0x202A...0x202E).contains(value) || (0x2066...0x2069).contains(value)
    }

    /// `byte` as exactly three octal digits.
    private static func octal(_ byte: UInt8) -> String {
        let digits = String(byte, radix: 8)
        return String(repeating: "0", count: 3 - digits.count) + digits
    }
}

/// How a value reads in a report (E143). The comparator keeps values as tokens joined by single spaces, which shows
/// `"a"` as `" a "`, a string with other content.
enum SpelledValue {
    /// `text` without the spaces that stand between its tokens and not in the source: `( 200 , " a " )` reads
    /// `(200, "a")`. Literals, calls, tuples and lists read as usually written; an operator keeps its spaces. In a
    /// string, a character that can't be seen is written as an escape.
    ///
    /// `text` as it is when the end of a string isn't plain: one with an interpolation, or a regex with a quote.
    static func of(_ text: String) -> String {
        guard let tokens = tokens(of: text) else {
            return text
        }
        var result = ""
        for (index, token) in tokens.enumerated() {
            let last = index > 0 ? tokens[index - 1] : nil
            let isSign = last == "-" && (index < 2 || ["(", "[", ",", ":"].contains(tokens[index - 2]))
            result += last.map { isSign || isJoined($0, token) } ?? true ? token : " " + token
        }
        return result
    }

    /// The tokens, each string literal as one, or `nil` when one isn't plain. By scalars, as a quote and a mark make
    /// one `Character`.
    private static func tokens(of text: String) -> [String]? {
        var tokens: [String] = []
        var rest = text.unicodeScalars[...]
        while let first = rest.first {
            if first == " " {
                rest.removeFirst()
            } else if rest.starts(with: "\" ".unicodeScalars) {
                guard let content = stringContent(&rest) else {
                    return nil
                }
                tokens.append("\"" + content + "\"")
            } else {
                let token = rest.prefix { $0 != " " }
                guard !token.contains("\"") else {
                    return nil
                }
                tokens.append(String(token))
                rest = rest[token.endIndex...]
            }
        }
        return tokens
    }

    /// Takes the string that `rest` starts with, `" text "`, and returns its content. `nil` unless every quote and
    /// backslash in it is escaped and it ends in a quote of its own.
    private static func stringContent(_ rest: inout Substring.UnicodeScalarView) -> String? {
        rest.removeFirst(2)
        var content = String.UnicodeScalarView()
        while let scalar = rest.popFirst() {
            switch scalar {
            case "\\":
                // The comparator writes an interpolation as `\ ( x )`.
                guard let escaped = rest.popFirst(), escaped != " " else {
                    return nil
                }
                content.append(contentsOf: [scalar, escaped])

            case "\"":
                guard content.last == " ", rest.first.map({ $0 == " " }) ?? true else {
                    return nil
                }
                return visible(content.dropLast())

            default:
                content.append(scalar)
            }
        }
        return nil
    }

    /// `content` with each character that can't be seen, or looks like a plain space, as `\u{a0}`. The joiner inside an
    /// emoji stays.
    private static func visible(_ content: Substring.UnicodeScalarView) -> String {
        var result = ""
        for index in content.indices {
            let scalar = content[index]
            let next = content[content.index(after: index)...].first
            let joinsEmoji = scalar.value == 0x200D && next?.properties.isEmoji == true
            let isUnseen = switch scalar.properties.generalCategory {
            case .format, .control, .spaceSeparator, .lineSeparator, .paragraphSeparator: scalar != " "
            default: false
            }
            result += isUnseen && !joinsEmoji ? "\\u{\(String(scalar.value, radix: 16))}" : String(scalar)
        }
        return result
    }

    private static let spacedKeywords: Set<String> = ["as", "await", "in", "is", "return", "try"]

    /// Whether `next` is usually written right after `token`.
    private static func isJoined(_ token: String, _ next: String) -> Bool {
        if ["(", "[", "."].contains(token) || [")", "]", ",", ":"].contains(next) {
            return true
        }
        let endsValue = token.last.map { $0.isLetter || $0.isNumber || "_)]\"`".contains($0) } ?? false
        return endsValue && ["(", "[", "."].contains(next) && !spacedKeywords.contains(token)
    }
}

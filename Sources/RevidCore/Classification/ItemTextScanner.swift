/// Tells code from data in a support item's text, which is token text joined by single spaces: the words of a string
/// are data, those of an interpolation in it are code.
///
/// Two spellings cannot be told apart in such text, so nothing after one counts as code: a `/`, which starts a regex
/// or divides, and a raw string, whose words can be quotes of their own.
struct ItemTextScanner {
    private enum Context {
        case string(quote: String)
        case interpolation(openParentheses: Int)
    }

    /// The strings and interpolations around the next token, outermost first.
    private var contexts: [Context] = []
    private var previous = ""
    private var isUnsure = false

    /// Whether `token`, the next of the text, is surely code.
    mutating func isCode(_ token: String) -> Bool {
        defer { previous = token }
        if case .string(let quote) = contexts.last {
            if token == quote {
                contexts.removeLast()
            } else if previous == "\\", token == "(" {
                contexts.append(.interpolation(openParentheses: 1))
            }
            return false
        }
        if token == "\"" || token == "\"\"\"" {
            contexts.append(.string(quote: token))
            isUnsure = isUnsure || previous.hasSuffix("#")
        } else if token == "/" {
            isUnsure = true
        } else if case .interpolation(let count) = contexts.last, token == "(" || token == ")" {
            let open = count + (token == "(" ? 1 : -1)
            contexts[contexts.count - 1] = .interpolation(openParentheses: open)
            if open == 0 { contexts.removeLast() }
        }
        return !isUnsure
    }
}

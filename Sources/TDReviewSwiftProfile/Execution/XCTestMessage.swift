/// SW-3, E152: how far an XCTest failure's message goes. It can have more than one line, and what the test prints after
/// it follows without a mark.
enum XCTestMessage {
    /// The lines of `issue` after the first that belong to its message. One that ends in the author's text may go on,
    /// so all up to a log line count; one that ends in a value ends where the value does.
    static func rest(of issue: ConsoleIndex.Issue) -> [String] {
        var text = issue.message
        var rest: [String] = []
        for line in issue.continuation {
            guard !endsInValue(text), !isLogged(line) else {
                break
            }
            rest.append(line)
            text += "\n" + line
        }
        return rest
    }

    /// Whether NSLog wrote `line`: `2026-12-16 03:38:13.576 xctest[123:456] …`.
    private static func isLogged(_ line: String) -> Bool {
        line.prefixMatch(of: /\d{4}-\d\d-\d\d \d\d:\d\d:\d\d[.\d+-]* \S.*?\[\d+[:\]]/) != nil
    }

    /// `… failed: ("3") is not equal to ("2")`, `… failed: "3"`, also with Linux's empty text, ` - `, behind it.
    private static func endsInValue(_ text: String) -> Bool {
        guard let start = text.firstRange(of: " failed: ") else {
            return text.hasSuffix(" failed") || text.hasSuffix(" failed - ")
        }
        let values = text[start.upperBound...]
        let hasText = values.contains(" - ") && !values.hasSuffix(" - ")
        let whole = values.hasSuffix(" - ") ? values.dropLast(3) : values
        if values.hasPrefix("(\"") {
            return values.contains("\") is ") && whole.hasSuffix("\")")
        }
        // `"3"`, `threw error "…"`, or `did not throw an error`.
        let quotes = whole.count { $0 == "\"" }
        return quotes == 0 ? !hasText : quotes > 1 && whole.hasSuffix("\"")
    }
}

import Foundation

/// NO-2 (E152): what the report and the comment print below a failure's message: the author's own text and the values
/// the runner gave. ``IssueEvidence/details`` keeps every line, and so does the JSON.
///
/// A runner writes the values as `expression → value`, the whole check first. With the value `false` that line only
/// repeats the message. After it come the parts of the check, and below a structured value its members. A member's
/// name alone doesn't say whose it is, and the line above has its value, so only parts of the check itself are shown.
enum IssueDetailLines {
    /// Lines of each kind, the author's and the values, shown for one failure.
    static let cap = 5
    /// Unicode scalars shown of a line.
    static let lengthLimit = 200
    /// Of them, for the expression before a value: the message has it whole.
    static let expressionLimit = 80
    /// Of a message: an XCTest one holds both values.
    static let messageLimit = 500
    /// What two long values share stays visible only this far before they begin to differ.
    private static let sharedLead = 20

    /// Arrows looked at in one line: an expression can hold one itself, in a text say.
    private static let arrowLimit = 4

    private static let arrow = " → "
    /// Values that say nothing: a part that the check never reached, and a part without a value.
    private static let emptyValues: Set<String> = ["<not evaluated>", "()"]

    static func lines(_ issue: IssueEvidence) -> [String] {
        let details = issue.details.filter { !$0.hasPrefix(IssueEvidence.declarationNote) }
        let check = checkText(issue.message)
        guard let check, let whole = details.firstIndex(where: { $0.hasPrefix(check + arrow) }) else {
            return capped(textLines(withoutUnevaluatedCheck(details)))
        }
        let result = (expression: check, value: String(details[whole].dropFirst(check.count + arrow.count)))
        // The members of a structured value follow it, each under its name alone, which can also be a variable's.
        var members = CheckText.labels(in: result.value)
        var values = result.value == "false" ? [] : [result]
        for detail in details[(whole + 1)...] {
            if let found = part(detail, of: check), !members.contains(found.expression) {
                values.append(found)
                members.formUnion(CheckText.labels(in: found.value))
            }
        }
        return capped(textLines(Array(details[..<whole]))) + valueLines(values)
    }

    /// The message as shown: of a long one the start and the end.
    static func message(_ issue: IssueEvidence) -> String {
        let scalars = issue.message.unicodeScalars
        return scalars.count <= messageLimit ? issue.message
            : String(scalars.prefix(messageLimit / 2)) + " … " + String(scalars.suffix(messageLimit / 2 - 3))
    }

    /// The check as the message has it, after the runner's own words: `total(2) == 4` in `Expectation failed: …`.
    private static func checkText(_ message: String) -> String? {
        message.range(of: ": ").map { String(message[$0.upperBound...]) }
    }

    /// A part of `check` and its value, when `detail` gives one that tells something.
    private static func part(_ detail: String, of check: String) -> (expression: String, value: String)? {
        var start = detail.startIndex
        for _ in 0..<arrowLimit {
            guard let found = detail.range(of: arrow, range: start..<detail.endIndex) else {
                return nil
            }
            let expression = String(detail[..<found.lowerBound])
            if CheckText.isPart(expression, of: check) {
                let value = String(detail[found.upperBound...])
                return emptyValues.contains(value) ? nil : (expression, value)
            }
            start = found.upperBound
        }
        return nil
    }

    /// A check that the message puts in words (`an error was thrown when none was expected`) ends in lines that only
    /// name it: `Never.self → false`, then parts that were never evaluated.
    private static func withoutUnevaluatedCheck(_ details: [String]) -> [String] {
        let parts = details.reversed().prefix { $0.hasSuffix(" → <not evaluated>") }.count
        let rest = details.dropLast(parts)
        return Array(parts > 0 && rest.last?.hasSuffix(" → false") == true ? rest.dropLast() : rest)
    }

    /// The author's text, or the rest of a message over more than one line, without its empty lines.
    private static func textLines(_ details: [String]) -> [String] {
        details
            .flatMap { $0.split(whereSeparator: \.isNewline).map(String.init) }
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .map { shown($0.replacingOccurrences(of: "\t", with: "    ")) }
    }

    private static func valueLines(_ values: [(expression: String, value: String)]) -> [String] {
        var shown = values.map { (expression: joined($0.expression).shortened(to: expressionLimit), value: $0.value) }
        func isCut(_ index: Int) -> Bool {
            shown[index].value.unicodeScalars.count > lengthLimit - shown[index].expression.unicodeScalars.count
        }
        // Two long values can be the same for a page: both start where they begin to differ.
        let long = shown.indices.filter(isCut)
        if let first = long.first, long.count > 1 {
            let shared = long.dropFirst().map { index in
                let pairs = zip(shown[first].value.unicodeScalars, shown[index].value.unicodeScalars)
                return pairs.prefix { $0 == $1 }.count
            }
            if let alike = shared.min(), alike > sharedLead {
                for index in long {
                    shown[index].value = "…"
                        + String(shown[index].value.unicodeScalars.dropFirst(alike - sharedLead))
                }
            }
        }
        let lines = shown.map { oneLine($0.expression + arrow + $0.value) }
        let more = lines.count - cap
        return more > 0 ? Array(lines.prefix(cap)) + ["and \(more) more \(more == 1 ? "line" : "lines")"] : lines
    }

    /// An expression written over more than one line, on one.
    private static func joined(_ expression: String) -> String {
        expression
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
    }

    /// `text` with its line breaks as `\n` and `\r`; quoted when it has another character that a line can't show.
    private static func oneLine(_ text: String) -> String {
        let breaks: [Unicode.Scalar: String] = ["\n": "\\n", "\r": "\\r"]
        let whole = text.unicodeScalars.map { breaks[$0] ?? String($0) }.joined()
        let line = whole.shortened(to: lengthLimit)
        return ClassificationTextQuoting.quotedLine(line) == line ? line : quoted(text)
    }

    /// `text` in quotes, with as much of it as has room once it is quoted.
    private static func quoted(_ text: String) -> String {
        var limit = lengthLimit
        while true {
            let line = ClassificationTextQuoting.quoted(text.shortened(to: limit))
            guard line.unicodeScalars.count > lengthLimit, limit > 1 else {
                return line
            }
            limit = limit * 3 / 4
        }
    }

    private static func shown(_ line: String) -> String {
        let short = line.shortened(to: lengthLimit)
        return ClassificationTextQuoting.quotedLine(short) == short ? short : quoted(line)
    }

    /// The first lines and the last two: a text that XCTest put behind two long values is at the end.
    private static func capped(_ lines: [String]) -> [String] {
        let last = 2
        let more = lines.count - cap
        return more > 1 ? lines.prefix(cap - last) + ["… \(more) more lines"] + lines.suffix(last) : lines
    }
}

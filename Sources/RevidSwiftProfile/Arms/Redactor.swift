import Foundation

/// NFR-13 (E116): blanks every ``Redaction`` in one pass, so a run's many messages compile one
/// expression, and a placeholder stays as it is where its name holds another variable's value:
/// evidence is scrubbed when it is read and again with its arm.
struct Redactor: Sendable {
    let redactions: [Redaction]
    private let expression: NSRegularExpression?

    init(_ redactions: [Redaction]) {
        self.redactions = redactions
        guard !redactions.isEmpty else {
            expression = nil
            return
        }
        let kept = Set(redactions.map(\.placeholder)).sorted().map(NSRegularExpression.escapedPattern)
        let pattern = kept + redactions.map { "(\($0.pattern))" }
        expression = try? NSRegularExpression(pattern: pattern.joined(separator: "|"))
    }

    /// `text` with each value replaced by its placeholder.
    func redact(_ text: String) -> String {
        guard let expression else {
            return text
        }
        var result = ""
        var rest = text.startIndex
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let index = redactions.indices.first { match.range(at: $0 + 1).location != NSNotFound }
            guard let index, let range = Range(match.range, in: text) else {
                continue
            }
            result += text[rest..<range.lowerBound] + redactions[index].placeholder
            rest = range.upperBound
        }
        return rest == text.startIndex ? text : result + text[rest...]
    }

    /// `text` with the values back in place of their placeholders; a value of several lines stays blanked.
    func restore(_ text: String) -> String {
        redactions.filter { !$0.text.contains(where: \.isNewline) }.reduce(text) {
            $0.replacingOccurrences(of: $1.placeholder, with: $1.text)
        }
    }
}

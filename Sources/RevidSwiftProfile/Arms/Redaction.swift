import Foundation

/// NFR-13 (E116): the value of a variable `--pass-env` names, which no report may repeat, and the
/// placeholder it reads as.
struct Redaction: Hashable, Sendable {
    /// A shorter value is an ordinary word or number, and replacing it would garble the report.
    static let shortest = 8

    let text: String
    let placeholder: String
    /// Holds no capture group, which ``Redactor`` counts on.
    let pattern: String

    init(text: String, placeholder: String) {
        self.text = text
        self.placeholder = placeholder
        pattern = text.unicodeScalars.map(Self.pattern).joined()
    }

    /// The redactions for `name`'s `value`: the whole of it, and each of its lines, since a runner's
    /// output is read line by line and a key file has many. Empty for a short value.
    static func all(name: String, value: String) -> [Self] {
        let whole = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = whole.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let texts = Set([whole] + lines).filter { $0.count >= shortest }
        return texts.map { Self(text: $0, placeholder: "<\(name)>") }
    }

    /// The longest first, so a value inside another leaves no rest of it; then in a fixed order (NFR-1).
    static func sorted(_ redactions: [Self]) -> [Self] {
        redactions.sorted {
            ($1.text.count, $0.placeholder, $0.text) < ($0.text.count, $1.placeholder, $1.text)
        }
    }

    /// One character as itself, with the backslash of a string literal or JSON, or as any URL
    /// encoder writes it: which characters they encode differs, so each may be either.
    private static func pattern(_ scalar: Unicode.Scalar) -> String {
        let encoded = String(scalar).utf8.map { byte in
            let digits = String(byte, radix: 16).map { $0.isLetter ? "[\($0)\($0.uppercased())]" : String($0) }
            return "%" + (digits.count == 1 ? "0" : "") + digits.joined()
        }
        .joined()
        let escaped = switch scalar {
        case "\n": "|\\\\n"
        case "\r": "|\\\\r"
        case "\t": "|\\\\t"
        case " ": "|\\+"
        default: ""
        }
        return "(?:\\\\?" + NSRegularExpression.escapedPattern(for: String(scalar)) + "|" + encoded + escaped + ")"
    }
}

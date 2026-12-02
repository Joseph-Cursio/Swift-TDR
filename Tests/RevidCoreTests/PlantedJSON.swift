/// A JSON value with its keys in a fixed order, written the way the committed planted catalogue is
/// (E96): two-space indentation, `"key": value`, one element per line, non-ASCII text unescaped,
/// and a final newline, so the generated file is byte-identical on every run (NFR-1).
indirect enum PlantedJSON {
    case string(String)
    case int(Int)
    case array([Self])
    case object([(key: String, value: Self)])

    /// An array of strings.
    static func strings(_ values: [String]) -> Self {
        .array(values.map(Self.string))
    }

    /// The document text, with a final newline.
    var document: String {
        rendered(depth: 0) + "\n"
    }

    private func rendered(depth: Int) -> String {
        let inner = String(repeating: "  ", count: depth + 1)
        let outer = String(repeating: "  ", count: depth)
        switch self {
        case let .string(text):
            return Self.quoted(text)

        case let .int(number):
            return String(number)

        case let .array(values):
            guard !values.isEmpty else {
                return "[]"
            }
            let lines = values.map { inner + $0.rendered(depth: depth + 1) }
            return "[\n" + lines.joined(separator: ",\n") + "\n" + outer + "]"

        case let .object(members):
            guard !members.isEmpty else {
                return "{}"
            }
            let lines = members.map { inner + Self.quoted($0.key) + ": " + $0.value.rendered(depth: depth + 1) }
            return "{\n" + lines.joined(separator: ",\n") + "\n" + outer + "}"
        }
    }

    /// A JSON string: quotes, backslashes and control characters escaped, everything else as is.
    private static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"

            case _ where scalar.value < 0x20:
                let hex = String(scalar.value, radix: 16)
                out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex

            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

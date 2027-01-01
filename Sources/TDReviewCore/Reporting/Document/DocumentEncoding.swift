import Foundation

/// RP-5 (E53): how the PR report document is written. Keys are snake_case; a key that starts with
/// an upper-case letter (an arm, `R00`) is kept as is. Keys are sorted, so two runs of the same
/// report write the same bytes (NFR-1).
public enum DocumentEncoding {
    /// The encoder for ``PRReportDocument``.
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.keyEncodingStrategy = .custom { path in
            DocumentKey(stringValue: snakeCase(path.last?.stringValue ?? ""))
        }
        return encoder
    }

    /// `suitePath` → `suite_path`; `R00` stays `R00`.
    public static func snakeCase(_ key: String) -> String {
        guard let first = key.first, first.isLowercase else {
            return key
        }
        var text = ""
        for character in key {
            if character.isUppercase {
                text += "_" + character.lowercased()
            } else {
                text.append(character)
            }
        }
        return text
    }
}

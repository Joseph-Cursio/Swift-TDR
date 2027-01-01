import Foundation

/// Makes a deciding line fit for `build.json` (NFR-1): terminal escape sequences removed, every
/// absolute path cut to `<abs>/` plus its last component, one TD-Review already writes under `<home>` (E114)
/// included (its run directory stays `<run>` and the temporary root `<tmp>`), and the line kept to
/// ``limit`` characters.
public enum EvidenceScrubber {
    /// The most characters an evidence line keeps.
    public static let limit = 300

    /// `line` scrubbed.
    public static func scrub(_ line: String) -> String {
        let plain = withoutAbsolutePaths(withoutEscapes(line)).trimmingCharacters(in: .whitespaces)
        guard plain.count > limit else {
            return plain
        }
        return String(plain.prefix(limit - 3)) + "..."
    }

    /// `text` without ANSI colour sequences.
    public static func withoutEscapes(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
    }

    /// `text` with each absolute path (a `/` at the start or after a space, quote, bracket, comma or
    /// `=`, not part of `//`, or after `<home>` there) written `<abs>/<last component>`.
    public static func withoutAbsolutePaths(_ text: String) -> String {
        let pattern = #"(?<=^|[\s'"`(\[=,])(?:<home>)?/(?!/)[^\s'"`:,()\[\]]*"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        var result = ""
        var cursor = text.startIndex
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else {
                continue
            }
            result += text[cursor..<range.lowerBound]
            result += "<abs>/" + (text[range].split(separator: "/").last.map(String.init) ?? "")
            cursor = range.upperBound
        }
        result += text[cursor...]
        return result
    }
}

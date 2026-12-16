import Foundation

/// NZ-1: a failure message with run paths, source locations and addresses removed, so one
/// cause in many tests reads alike.
public enum MessageNormaliser {
    /// NZ-1: `message` with run paths, locations and addresses replaced by `·`, whitespace collapsed.
    public static func normalise(_ message: String) -> String {
        var text = message
        let patterns = [
            #"<run>/\S*"#, #"(/[^\s:]+)+:\d+(:\d+)?"#, #"\b[\w.-]+\.[A-Za-z]\w*:\d+(:\d+)?"#, #"0x[0-9a-fA-F]+"#,
            #"(?<=unknown context at )\$[0-9a-fA-F]+"#,
        ]
        for pattern in patterns {
            text = text.replacingOccurrences(of: pattern, with: "·", options: .regularExpression)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

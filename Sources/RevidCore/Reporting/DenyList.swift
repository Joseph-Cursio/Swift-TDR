import Foundation

/// FI-9: never imply a bill of health.
///
/// Every output template and generated string is checked against this list.
/// Phrases match as whole words or phrases, case-insensitively, so
/// `provenance` never trips the `proven` guard.
public enum DenyList {
    /// Bill-of-health words (FI-9, TQ-5).
    public static let billOfHealth: [String] = [
        "clean", "safe", "LGTM", "all good", "no issues", "looks good",
        "well-tested", "high-quality tests", "trustworthy",
    ]

    /// Property and robustness claims (FI-9's phrase-level guards).
    public static let robustnessClaims: [String] = [
        "property holds", "verified property", "proven", "crash-free", "no crashes"
    ]

    /// Every deny-listed phrase.
    public static var phrases: [String] { billOfHealth + robustnessClaims }

    /// The deny-listed phrases found in `text`, in list order.
    public static func violations(in text: String) -> [String] {
        phrases.filter { phrase in
            text.range(of: pattern(for: phrase), options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    /// A phrase bounded by non-word characters. Letters and digits are word
    /// characters; spaces inside a phrase match any run of whitespace.
    private static func pattern(for phrase: String) -> String {
        let body = phrase
            .split(separator: " ")
            .map { NSRegularExpression.escapedPattern(for: String($0)) }
            .joined(separator: "\\s+")
        return "(?<![\\p{L}\\p{N}])" + body + "(?![\\p{L}\\p{N}])"
    }
}

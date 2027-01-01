import SwiftSyntax
import TDReviewCore

/// SW-13: body hash = token text with trivia stripped.
///
/// Whitespace, comments and line breaks never change the hash; any token edit does.
enum BodyHasher {
    static func hash(_ node: some SyntaxProtocol) -> String {
        ContentHash.sha256(normalisedText(node))
    }

    /// Tokens joined by single spaces: the canonical form that gets hashed.
    /// The separator keeps `a b` and `ab` apart.
    static func normalisedText(_ node: some SyntaxProtocol) -> String {
        node.tokens(viewMode: .sourceAccurate)
            .map(\.text)
            .joined(separator: " ")
    }

    /// Source text for display: comments dropped and every run of trivia
    /// collapsed to one space, so `.disabled("flaky")` reads as written.
    /// Not for comparison: it keeps the author's spacing choices.
    static func displayText(_ node: some SyntaxProtocol) -> String {
        var text = ""
        var pendingSpace = false
        for token in node.tokens(viewMode: .sourceAccurate) {
            if pendingSpace || (!text.isEmpty && !token.leadingTrivia.isEmpty) {
                text += " "
            }
            text += token.text
            pendingSpace = !token.trailingTrivia.isEmpty
        }
        return text
    }
}

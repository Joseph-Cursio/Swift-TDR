import Foundation

/// GraphQL string literals for values the corpus did not write itself (owner and repository names
/// from the package list, page cursors from GitHub).
enum GraphQLLiteral {
    /// `text` as a quoted GraphQL string, escaped as JSON escapes it (a GraphQL string accepts the
    /// same escapes).
    static func string(_ text: String) -> String {
        guard let data = try? JSONEncoder().encode(text), let literal = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return literal
    }
}

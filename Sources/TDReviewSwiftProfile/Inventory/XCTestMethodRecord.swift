import SwiftSyntax
import TDReviewCore

/// One `test*` method declared on an XCTest class or one of its extensions, kept so every
/// subclass that inherits it gets its own identity (SW-7, D21).
struct XCTestMethodRecord {
    /// The declaring class's dotted type path.
    var classPath: String
    var name: String
    var function: FunctionDeclSyntax
    var body: CodeBlockSyntax
    var file: String
    var span: LineSpan
    /// D4, D7, D15: the `#if` clauses enclosing the declaration, outermost first.
    var enclosingClauses: [EnclosingIfClause]
    /// D15: the declaring scope (or an enclosing one) has `@available`.
    var hasLexicalAvailability: Bool
}

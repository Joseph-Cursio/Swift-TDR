import SwiftSyntax

/// D4, D7, D9: one `#if` clause enclosing a declaration.
///
/// Each clause is named together with the clauses before it in its `#if` block, so `#else`
/// keeps the condition it negates: `#if os(macOS)`, then `#if os(macOS) #else`.
struct EnclosingIfClause: Hashable {
    /// D7: the clause chain as display text, one of the test's traits, so moving a test between
    /// clauses or changing a condition is a trait change.
    var displayText: String
    /// D9: the same as normalised token text, prefixed to support items.
    var supportText: String
    /// D4: the clause can never be active: `#if false`, `#if 0`, or any clause after a
    /// `#if true` / `#if 1` clause (its `#elseif` and `#else`). Marker `compiled-out`.
    var isCompiledOut: Bool

    init(_ clause: IfConfigClauseSyntax) {
        let clauses = clause.parent?.as(IfConfigClauseListSyntax.self).map(Array.init) ?? [clause]
        let upToThis = clauses.prefix { $0.id != clause.id } + [clause]
        displayText = upToThis
            .map { each in Self.text(of: each) { BodyHasher.displayText($0) } }
            .joined(separator: " ")
        supportText = upToThis
            .map { each in Self.text(of: each) { BodyHasher.normalisedText($0) } }
            .joined(separator: " ")
        isCompiledOut = Self.isLiteral(clause, false) || upToThis.dropLast().contains { Self.isLiteral($0, true) }
    }

    /// D4: the marker occurrences these clauses give: one `conditional-compilation` per clause,
    /// plus one `compiled-out` per clause that can never be active.
    static func markers(for clauses: [Self]) -> [SilenceMarker] {
        clauses.flatMap { clause in
            clause.isCompiledOut ? [.conditionalCompilation, .compiledOut] : [.conditionalCompilation]
        }
    }

    private static func text(
        of clause: IfConfigClauseSyntax,
        _ render: (ExprSyntax) -> String
    ) -> String {
        [clause.poundKeyword.text, clause.condition.map(render)]
            .compactMap(\.self)
            .joined(separator: " ")
    }

    /// The clause's condition is the literal `value`: `true` / `1`, or `false` / `0`
    /// (parenthesised or not).
    private static func isLiteral(_ clause: IfConfigClauseSyntax, _ value: Bool) -> Bool {
        guard let condition = clause.condition.map(SyntaxQueries.unwrapParentheses) else {
            return false
        }
        if let boolean = condition.as(BooleanLiteralExprSyntax.self) {
            return boolean.literal.tokenKind == (value ? .keyword(.true) : .keyword(.false))
        }
        return condition.as(IntegerLiteralExprSyntax.self)?.literal.text == (value ? "1" : "0")
    }
}

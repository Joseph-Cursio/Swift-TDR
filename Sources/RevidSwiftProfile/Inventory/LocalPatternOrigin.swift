import SwiftSyntax

/// D12: what a pattern binding stands for: its source and its position in the pattern.
struct LocalPatternOrigin {
    /// What the pattern matches.
    enum Matched {
        /// The error of the `index`-th `catch` clause of its `do` statement.
        case catchClause(index: Int)
        /// A value: `if case … = value`, `switch value`.
        case value(ExprSyntax)
        /// Each element of a sequence: `for case … in seq`.
        case loop(ExprSyntax)
    }

    var matched: Matched
    /// The pattern, or `nil` for a catch clause that binds the whole error (`catch`,
    /// `catch let e`).
    var pattern: PatternSyntax?
    /// The binding's position among the names the pattern binds.
    var position: Int
}

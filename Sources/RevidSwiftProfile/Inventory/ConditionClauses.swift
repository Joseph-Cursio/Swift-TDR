import SwiftSyntax

/// D12: how many *clauses* a condition counts for an assertion's condition depth, so that
/// equivalent spellings agree.
///
/// A clause is one condition element, split further at each top-level `&&`, also inside
/// parentheses: `if a, b`, `if a && b` and `if (a && b)` all count two, like `if a { if b {…} }`.
/// The same rule applies to `if`, `guard` and `while` conditions and to `for … where` and
/// `case … where` clauses. In a `switch`, the k-th case (from 1) counts k, plus its `where`
/// clauses, and `default` counts the cases before it, matching the equivalent `if` / `else if`
/// / `else` chain (where each `else` counts one).
enum ConditionClauses {
    /// Operators that bind more loosely than `&&`: a sequence holding one is not a conjunction at
    /// its top level (`a || b && c` is one clause).
    private static let looserOperators: Set<String> = ["||"]

    /// One per condition element, each split at its top-level `&&`.
    static func count(_ conditions: ConditionElementListSyntax) -> Int {
        conditions.reduce(0) { total, element in
            guard case let .expression(expression) = element.condition else {
                return total + 1
            }
            return total + Self.count(expression)
        }
    }

    /// `expression` split at its top-level `&&` (through parentheses), at least one.
    static func count(_ expression: ExprSyntax) -> Int {
        let unwrapped = SyntaxQueries.unwrapParentheses(expression)
        guard let sequence = unwrapped.as(SequenceExprSyntax.self) else {
            return 1
        }
        let elements = Array(sequence.elements)
        let isConjunction: (ExprSyntax) -> Bool = { element in
            element.as(BinaryOperatorExprSyntax.self)?.operator.text == "&&"
        }
        let bindsLooser = elements.contains { element in
            if let binary = element.as(BinaryOperatorExprSyntax.self) {
                return looserOperators.contains(binary.operator.text)
            }
            return element.is(UnresolvedTernaryExprSyntax.self) || element.is(AssignmentExprSyntax.self)
        }
        guard !bindsLooser, elements.contains(where: isConjunction) else {
            return 1
        }
        var total = 0
        var operand: [ExprSyntax] = []
        for element in elements {
            if isConjunction(element) {
                total += operandCount(operand)
                operand = []
            } else {
                operand.append(element)
            }
        }
        return total + operandCount(operand)
    }

    /// D12: the clauses of a `switch` case: its position among the cases (from 1), plus its
    /// `where` clause; `default` counts the cases before it.
    static func switchCase(_ switchCase: SwitchCaseSyntax) -> Int {
        let before = switchCase.parent?.as(SwitchCaseListSyntax.self).map { list in
            list.prefix { $0.id != switchCase.id }.count { $0.is(SwitchCaseSyntax.self) }
        } ?? 0
        guard case let .case(label) = switchCase.label else {
            return before
        }
        let whereCounts = label.caseItems.map { item in
            item.whereClause.map { count($0.condition) } ?? 0
        }
        let whereClauses = whereCounts.max() ?? 0
        return before + 1 + whereClauses
    }

    /// One operand of a top-level conjunction: a single (possibly parenthesised) expression is
    /// split further; anything longer is one clause.
    private static func operandCount(_ operand: [ExprSyntax]) -> Int {
        operand.count == 1 ? count(operand[0]) : 1
    }
}

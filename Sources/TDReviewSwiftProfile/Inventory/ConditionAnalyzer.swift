import SwiftSyntax

/// The normalised shape of an assertion condition (SW-16, D12): the relation, the literal
/// operands (expected values) and everything else (the subject).
struct ConditionShape {
    var relation: String
    /// Literal operands in source order; each is one expression, or the unfolded elements of
    /// a `"a" + "b"` concatenation.
    var expected: [[ExprSyntax]]
    /// The non-literal operands in source order; each is rendered as its nodes' canonical
    /// text joined by spaces.
    var subject: [[Syntax]]
}

/// Reads `#expect(cond)` / `XCTAssert(cond)` conditions (SW-16, D12).
///
/// The parser leaves infix expressions unfolded (a `SequenceExprSyntax`), so the
/// comparison is found by scanning the sequence: a comparison operator is
/// non-associative and binds tighter than `&&`, `||`, the ternary and assignment, so a
/// sequence with exactly one comparison and none of those splits cleanly at it.
///
/// D12 orientation: when an ordering relation has its only literal operand on the left
/// (`5 < x`, `XCTAssertGreaterThan(5, x)`), the relation is mirrored (`x > 5`), so swapping
/// the operands of an inequality shows as a relation change.
enum ConditionAnalyzer {
    /// The infix operators read as a relation.
    static let comparisonOperators: Set<String> = ["==", "!=", "<", "<=", ">", ">=", "===", "!=="]

    /// D12: an ordering relation and its mirror image.
    static let mirroredRelations: [String: String] = ["<": ">", ">": "<", "<=": ">=", ">=": "<="]

    private static let looserBindingOperators: Set<String> = ["&&", "||"]

    /// SW-16, D12: an infix comparison gives its operator, with literal operands as expected
    /// values; a prefix `!` gives `false`; anything else is `truth` with the whole condition
    /// as subject.
    static func shape(of condition: ExprSyntax) -> ConditionShape {
        let expression = unwrapEffects(SyntaxQueries.unwrapParentheses(condition))
        if let prefix = expression.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "!" {
            // D12: redundant parentheses around a whole subject do not matter (`!(a == b)`).
            let operand = SyntaxQueries.unwrapParentheses(prefix.expression)
            return ConditionShape(relation: "false", expected: [], subject: [[Syntax(operand)]])
        }
        if let sequence = expression.as(SequenceExprSyntax.self), let shape = comparison(in: Array(sequence.elements)) {
            return shape
        }
        let subject = SyntaxQueries.unwrapParentheses(condition)
        return ConditionShape(relation: "truth", expected: [], subject: [[Syntax(subject)]])
    }

    /// D12: the value of an uninitialised local's single assignment, given as the unfolded
    /// elements after `=` (`score`, `>=`, `90`), read like ``shape(of:)``.
    static func shape(ofElements elements: [ExprSyntax]) -> ConditionShape? {
        if elements.count == 1 {
            return shape(of: elements[0])
        }
        return comparison(in: elements)
    }

    /// Operands of a two-operand assertion (`XCTAssertEqual(a, b)`): literals are expected
    /// values, the rest subject. An ordering relation with the literal first is mirrored.
    static func operands(_ operands: [ExprSyntax], relation: String) -> ConditionShape {
        let literal = operands.map { SyntaxQueries.isLiteral($0) }
        return oriented(
            relation: relation,
            sides: operands.map { [$0] },
            literal: literal
        )
    }

    /// `try x == y` and `await x == y` read as `x == y`.
    private static func unwrapEffects(_ expression: ExprSyntax) -> ExprSyntax {
        var current = expression
        while true {
            if let tryExpression = current.as(TryExprSyntax.self), tryExpression.questionOrExclamationMark == nil {
                current = SyntaxQueries.unwrapParentheses(tryExpression.expression)
            } else if let awaitExpression = current.as(AwaitExprSyntax.self) {
                current = SyntaxQueries.unwrapParentheses(awaitExpression.expression)
            } else {
                return current
            }
        }
    }

    private static func comparison(in elements: [ExprSyntax]) -> ConditionShape? {
        var comparisonIndex: Int?
        for (index, element) in elements.enumerated() {
            if element.is(UnresolvedTernaryExprSyntax.self) || element.is(AssignmentExprSyntax.self) {
                return nil
            }
            guard let binary = element.as(BinaryOperatorExprSyntax.self) else {
                continue
            }
            let text = binary.operator.text
            if looserBindingOperators.contains(text) {
                return nil
            }
            if comparisonOperators.contains(text) {
                guard comparisonIndex == nil else {
                    return nil
                }
                comparisonIndex = index
            }
        }
        guard let comparisonIndex else {
            return nil
        }
        let relation = elements[comparisonIndex].as(BinaryOperatorExprSyntax.self)?.operator.text ?? "truth"
        let sides = [Array(elements[..<comparisonIndex]), Array(elements[(comparisonIndex + 1)...])]
        let literal = sides.map { side in
            (side.count == 1 && side.first.map(SyntaxQueries.isLiteral) == true)
                || CanonicalText.isStringConcatenation(side)
        }
        return oriented(relation: relation, sides: sides, literal: literal)
    }

    /// Splits `sides` into expected and subject; mirrors an ordering relation whose only
    /// literal side is the first (D12).
    private static func oriented(relation: String, sides: [[ExprSyntax]], literal: [Bool]) -> ConditionShape {
        var shape = ConditionShape(relation: relation, expected: [], subject: [])
        if literal == [true, false], let mirrored = mirroredRelations[relation] {
            shape.relation = mirrored
        }
        for (side, isLiteral) in zip(sides, literal) {
            if isLiteral {
                shape.expected.append(side)
            } else {
                shape.subject.append(side.map(Syntax.init))
            }
        }
        return shape
    }
}

import TDReviewCore

/// D12: assertions on a local that stands for a comparison or a single literal.
extension LocalBindingPairing {
    /// D12: a truth or `false` assertion whose whole subject is a local standing for a comparison
    /// reads as that comparison, negated for `false`, paired or not: `let ok = a == b;
    /// #expect(ok)` is `#expect(a == b)`, and `#expect(!ok)` is `#expect(!(a == b))`, a `false`
    /// assertion whose subject is the comparison with its literals kept.
    func readingComparisonLocal(_ fact: AssertionFact, side: Side) -> AssertionFact {
        guard fact.relation == "truth" || fact.relation == "false", fact.expected.isEmpty,
              let id = PlaceholderSpelling.loneID(fact.subject),
              let binding = (side == .base ? base : head)[id],
              let comparison = binding.comparison else {
            return fact
        }
        var read = fact
        if fact.relation == "false" {
            read.subject = binding.inlineForm ?? fact.subject
            return read
        }
        read.relation = comparison.relation
        read.subject = comparison.subject
        read.expected = comparison.expected
        return read
    }

    /// D12: in a comparison with no expected literal, an operand that is exactly a local whose
    /// inline form is a single literal becomes that expected value, paired or not. A literal
    /// first operand of an ordering relation mirrors it, as at extraction (`5 < x` reads `x > 5`).
    func promotingLiteralOperands(_ fact: AssertionFact, side: Side) -> AssertionFact {
        guard ConditionAnalyzer.comparisonOperators.contains(fact.relation), fact.expected.isEmpty else {
            return fact
        }
        let separator = " , "
        guard let range = fact.subject.firstRange(of: separator) else {
            return fact
        }
        let left = String(fact.subject[..<range.lowerBound])
        let right = String(fact.subject[range.upperBound...])
        let leftLiteral = literalForm(ofOperand: left, side: side)
        // The first top-level ` , ` separates the operands only when the first operand is a lone
        // placeholder; otherwise find the last one for a lone placeholder second operand.
        if let leftLiteral {
            var promoted = fact
            if let rightLiteral = literalForm(ofOperand: right, side: side) {
                promoted.expected = [leftLiteral, rightLiteral]
                promoted.subject = ""
            } else {
                promoted.expected = [leftLiteral]
                promoted.subject = right
                promoted.relation = ConditionAnalyzer.mirroredRelations[fact.relation] ?? fact.relation
            }
            return promoted
        }
        guard let last = fact.subject.ranges(of: separator).last,
              let rightLiteral = literalForm(ofOperand: String(fact.subject[last.upperBound...]), side: side) else {
            return fact
        }
        var promoted = fact
        promoted.expected = [rightLiteral]
        promoted.subject = String(fact.subject[..<last.lowerBound])
        return promoted
    }

    /// The literal value of `operand` when it is exactly the placeholder of a local of `side`
    /// whose value there is a single literal: a literal local's inline form, or a mutated local's
    /// value after the mutations before that use (``LocalBindingFact/valueLiterals``).
    func literalForm(ofOperand operand: String, side: Side) -> String? {
        guard let placeholder = PlaceholderSpelling(whole: operand), placeholder.closures == 0,
              let binding = (side == .base ? base : head)[placeholder.id] else {
            return nil
        }
        if binding.mutations.isEmpty {
            return binding.isLiteral ? binding.inlineForm : nil
        }
        let index = placeholder.mutations ?? binding.mutations.count
        return index < binding.valueLiterals.count ? binding.valueLiterals[index] : nil
    }
}

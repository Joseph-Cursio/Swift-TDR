import SwiftSyntax

/// D12: the lone references of an assertion condition, which decide how a local there reads.
extension ConditionShape {
    /// The name tokens of the lone-reference operands of a comparison with no literal operand
    /// (`x` in `x == y`): an unpaired literal local there reads as an expected value.
    var wholeOperandReferences: [TokenSyntax] {
        guard ConditionAnalyzer.comparisonOperators.contains(relation), expected.isEmpty else {
            return []
        }
        return subject.compactMap { nodes in
            guard nodes.count == 1, let reference = nodes[0].as(DeclReferenceExprSyntax.self) else {
                return nil
            }
            return reference.baseName
        }
    }

    /// The name token of a truth assertion's whole subject when it is a lone reference (`ok` in
    /// `#expect(ok)`): a comparison local there reads as its comparison, so its expected operands
    /// are not inputs (D12, D13). Under `false` (`#expect(!ok)`) the comparison is the subject,
    /// whose literals are inputs as in `#expect(!(a == 3))`, so it is not recorded.
    var wholeTruthSubjectReference: TokenSyntax? {
        guard relation == "truth", expected.isEmpty, subject.count == 1, subject[0].count == 1,
              let reference = subject[0][0].as(DeclReferenceExprSyntax.self) else {
            return nil
        }
        return reference.baseName
    }
}

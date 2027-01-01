import SwiftSyntax
import TDReviewCore

extension AssertionRecognizer {
    /// Whether `node` is an assertion whose meaning TD-Review knows, so no opaque one.
    static func isRecognisedByForm(_ node: Syntax) -> Bool {
        guard node.is(FunctionCallExprSyntax.self) || node.isProtocol(FreestandingMacroExpansionSyntax.self) else {
            return false
        }
        return recognise(node).map { $0.fact.relation != AssertionPairComparison.opaqueRelation } ?? false
    }

    /// E139: `name(…)`, `self.name(…)` or `Self.name(…)` as a statement of its own, with or without `try` and `await`,
    /// where `name` is one of the test target's functions that hold an assertion. TD-Review doesn't read what the
    /// function checks, so the call's text stands for it. Its literals stay inputs (D13) and a `try?` in it still
    /// counts, as in any call.
    static func helperCall(_ node: Syntax, names: Set<String>, locals: LocalBindingTable) -> RecognisedAssertion? {
        guard let call = node.as(FunctionCallExprSyntax.self), let name = SyntaxQueries.calledName(call),
              names.contains(name), isBare(call.calledExpression), isStatement(Syntax(call)) else {
            return nil
        }
        let text = CanonicalText.of(call, locals: locals)
        // A local of that name is what the call means.
        guard !text.hasPrefix("⟨") else {
            return nil
        }
        let fact = AssertionFact(
            kind: name, strength: .expect, relation: AssertionPairComparison.helperCallRelation, expected: [],
            subject: text, tolerance: nil, isConditional: false, isSwallowed: false
        )
        return RecognisedAssertion(fact: fact, excludedFromInputs: [], argumentRoots: [])
    }

    private static func isBare(_ callee: ExprSyntax) -> Bool {
        if let specialised = callee.as(GenericSpecializationExprSyntax.self) {
            return isBare(specialised.expression)
        }
        guard let member = callee.as(MemberAccessExprSyntax.self) else {
            return callee.is(DeclReferenceExprSyntax.self)
        }
        return ["self", "Self"].contains(member.base?.trimmedDescription ?? "")
    }

    private static func isStatement(_ call: Syntax) -> Bool {
        var current = call
        while let parent = current.parent, parent.is(TryExprSyntax.self) || parent.is(AwaitExprSyntax.self) {
            current = parent
        }
        return current.parent?.is(CodeBlockItemSyntax.self) == true
    }
}

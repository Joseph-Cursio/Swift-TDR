import SwiftSyntax
import TDReviewCore

/// E149: a parameterised test's parameters, and its body with each use of one written as its position.
enum TestParameterReader {
    static func add(_ function: FunctionDeclSyntax, body: CodeBlockSyntax, to facts: inout ArgumentsFacts) {
        let clause = function.signature.parameterClause
        facts.parameters = BodyHasher.normalisedText(clause)
        facts.declared = clause.parameters.map { parameter in
            TestParameter(
                name: plain(parameter.secondName ?? parameter.firstName),
                type: typeTokens(parameter.type),
                spelling: BodyHasher.displayText(parameter.type)
            )
        }
        facts.positionalBody = ContentHash.sha256(positionalText(body, names: facts.declared.map(\.name)))
    }

    /// The body's tokens, as ``BodyHasher`` joins them, with `⟨p0⟩` for each use of the first parameter: two bodies
    /// that differ only by the names of the parameters are the same.
    ///
    /// Where anything else in the body has a parameter's name, a use may mean that instead. The name then stays, and
    /// counts as part of the text, so renaming such a parameter is an edit of the body like any other.
    private static func positionalText(_ body: CodeBlockSyntax, names: [String]) -> String {
        let tokens = Array(body.tokens(viewMode: .sourceAccurate))
        let implicit = tokens.compactMap(implicitName)
        let taken = Set(names.filter { name in
            implicit.contains(name) || tokens.contains { plain($0) == name && declares($0, in: body) }
        })
        let kept = names.enumerated().filter { taken.contains($0.element) }.map { "\($0.element)@\($0.offset)" }
        let text = tokens.map { token in
            let name = plain(token)
            guard isUse(token), !taken.contains(name), let position = names.firstIndex(of: name) else {
                return token.text
            }
            return "⟨p\(position)⟩"
        }
        return (kept + text).joined(separator: " ")
    }

    /// `token`, which has a parameter's name, isn't just a use of it, a member's name or an argument's label.
    private static func declares(_ token: TokenSyntax, in body: CodeBlockSyntax) -> Bool {
        if isUse(token) {
            // A type's own members come before the parameter, which such a type can't even see.
            return SyntaxQueries.hasAncestor(of: token, below: body) { ancestor, _ in
                ancestor.asProtocol((any DeclGroupSyntax).self) != nil
            }
        }
        return token.parent?.is(DeclReferenceExprSyntax.self) != true
            && token.parent?.is(LabeledExprSyntax.self) != true
    }

    /// The name that a `catch` without a pattern or a setter without a parameter declares.
    private static func implicitName(_ token: TokenSyntax) -> String? {
        if let clause = token.parent?.as(CatchClauseSyntax.self), clause.catchItems.isEmpty { return "error" }
        guard let accessor = token.parent?.as(AccessorDeclSyntax.self), accessor.parameters == nil else { return nil }
        switch accessor.accessorSpecifier.text {
        case "set", "willSet":
            return "newValue"

        case "didSet":
            return "oldValue"

        default:
            return nil
        }
    }

    /// Without attributes and the words that say how a value is passed or held: they change no value.
    private static func typeTokens(_ type: TypeSyntax) -> [String] {
        let words: Set<String> = ["any", "sending", "borrowing", "consuming", "__owned", "__shared"]
        let tokens = type.tokens(viewMode: .sourceAccurate).filter { token in
            let isInAttribute = SyntaxQueries.hasAncestor(of: token, below: type) { ancestor, _ in
                ancestor.is(AttributeSyntax.self)
            }
            // `(any P)?` is `P?`.
            let isInParentheses = token.parent?.as(TupleTypeSyntax.self).map { tuple in
                tuple.elements.count == 1 && tuple.elements.first?.firstName == nil
            }
            return !isInAttribute && isInParentheses != true && !words.contains(token.text)
        }
        return tokens.map(\.text)
    }

    private static func isUse(_ token: TokenSyntax) -> Bool {
        if let capture = token.parent?.as(ClosureCaptureSyntax.self) {
            return capture.initializer == nil
        }
        if let reference = token.parent?.as(DeclReferenceExprSyntax.self) {
            return reference.parent?.is(KeyPathPropertyComponentSyntax.self) != true
                && reference.parent?.as(MemberAccessExprSyntax.self)?.declName.id != reference.id
        }
        // `if let a`
        let binding = token.parent?.as(IdentifierPatternSyntax.self)?.parent?.as(OptionalBindingConditionSyntax.self)
        return binding != nil && binding?.initializer == nil
    }

    private static func plain(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }
}

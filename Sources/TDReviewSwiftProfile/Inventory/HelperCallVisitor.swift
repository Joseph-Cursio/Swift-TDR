import SwiftSyntax

/// E106: whether a test refers to a helper name only by calling it directly from its body: a bare
/// `name(…)`, or `self.name(…)`, `Self.name(…)`, `Suite.name(…)` (the suite's own name or its
/// dotted path), whose arguments bind to the helper's parameters (``CallLabelMatcher``: a call
/// they cannot bind to is of another function, an inherited method say). Anything else
/// disqualifies the helper for every caller: a member access on another base (`other.name()`), a
/// call whose arguments do not bind, an unapplied reference passed as a value, `#selector(name)`, a key path,
/// a type named `name`, a use outside the body (a trait, a default argument), or a local declaration
/// named `name` anywhere in the test (a nested function, a variable, a parameter), which by-name
/// reading could not tell from the helper.
final class HelperCallVisitor: SyntaxVisitor {
    private let name: String
    private let signature: FunctionSignatureSyntax
    private let suiteSpellings: Set<String>
    private let bodyRange: Range<AbsolutePosition>
    private let root: SyntaxIdentifier
    private(set) var callsOnlyDirectly = true

    private init(
        name: String, signature: FunctionSignatureSyntax, suitePath: [String], function: FunctionDeclSyntax
    ) {
        self.name = name
        self.signature = signature
        var spellings: Set<String> = ["self", "Self", suitePath.joined(separator: ".")]
        if let last = suitePath.last {
            spellings.insert(last)
        }
        self.suiteSpellings = spellings
        let body = function.body
        self.bodyRange = (body?.position ?? function.endPosition)..<(body?.endPosition ?? function.endPosition)
        self.root = function.id
        super.init(viewMode: .sourceAccurate)
    }

    /// Whether every reference `function` makes to `helper`'s name is a direct call of it from its
    /// body.
    static func callsOnlyDirectly(_ helper: HelperDeclaration, in function: FunctionDeclSyntax) -> Bool {
        let visitor = Self(
            name: helper.name, signature: helper.function.signature, suitePath: helper.suitePath, function: function
        )
        visitor.walk(function)
        return visitor.callsOnlyDirectly
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if Self.plain(node.baseName) == name, !isDirectCall(node) {
            callsOnlyDirectly = false
        }
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.name)
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.name)
    }

    override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.identifier)
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        node.id == root ? .visitChildren : disqualify(if: node.name)
    }

    override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.secondName ?? node.firstName)
    }

    override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.secondName ?? node.firstName)
    }

    override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.name)
    }

    override func visit(_ node: ClosureCaptureSyntax) -> SyntaxVisitorContinueKind {
        disqualify(if: node.name)
    }

    private func disqualify(if token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if Self.plain(token) == name {
            callsOnlyDirectly = false
        }
        return .visitChildren
    }

    /// `name(…)`, `self.name(…)`, `Self.name(…)` or `Suite.name(…)` inside the body, binding to the
    /// helper's parameters.
    private func isDirectCall(_ node: DeclReferenceExprSyntax) -> Bool {
        guard bodyRange.contains(node.position), node.argumentNames == nil else {
            return false
        }
        if let call = node.parent?.as(FunctionCallExprSyntax.self) {
            return call.calledExpression.id == node.id && CallLabelMatcher.matches(call, signature: signature)
        }
        guard let member = node.parent?.as(MemberAccessExprSyntax.self), member.declName.id == node.id,
              let base = member.base, suiteSpellings.contains(Self.spelling(of: base)),
              let call = member.parent?.as(FunctionCallExprSyntax.self) else {
            return false
        }
        return call.calledExpression.id == member.id && CallLabelMatcher.matches(call, signature: signature)
    }

    /// The expression's tokens without trivia or backticks, joined.
    private static func spelling(of expression: ExprSyntax) -> String {
        expression.tokens(viewMode: .sourceAccurate).map(plain).joined()
    }

    private static func plain(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }
}

import SwiftSyntax

/// WL-1, E45: the names one declaration (or statement) references, by line: the base names of
/// `DeclReferenceExpr` (member names of `MemberAccessExpr` included, `T(...)` read as `T`),
/// operators, `subscript` for a subscript call, and `IdentifierType` / `MemberType`
/// names. A use of a local binding or closure
/// parameter of the unit (resolved by ``LocalScopeResolver``), an anonymous `$0` and a name in
/// `excluded` are left out.
final class SwiftNameVisitor: SyntaxVisitor {
    private let converter: SourceLocationConverter
    private let locals: LocalBindingTable?
    private let excluded: Set<String>
    /// Line → the names referenced on it.
    private(set) var references: [Int: Set<String>] = [:]

    init(converter: SourceLocationConverter, locals: LocalBindingTable?, excluded: Set<String>) {
        self.converter = converter
        self.locals = locals
        self.excluded = excluded
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.baseName)
        return .visitChildren
    }

    override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    override func visit(_ node: PrefixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    /// A subscript call references the declaration named `subscript` (``SwiftDeclarationVisitor``).
    override func visit(_ node: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        let line = converter.location(for: node.leftSquare.positionAfterSkippingLeadingTrivia).line
        references[line, default: []].insert("subscript")
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
        return .visitChildren
    }

    private func record(_ token: TokenSyntax) {
        guard token.presence == .present else {
            return
        }
        switch token.tokenKind {
        case .identifier, .binaryOperator, .prefixOperator, .postfixOperator:
            break

        default:
            return
        }
        guard locals?.uses[token.id] == nil else {
            return
        }
        let name = SwiftDeclarationVisitor.plain(token)
        guard !excluded.contains(name) else {
            return
        }
        references[converter.location(for: token.positionAfterSkippingLeadingTrivia).line, default: []].insert(name)
    }
}

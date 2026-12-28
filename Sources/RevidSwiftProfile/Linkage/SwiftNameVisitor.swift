import SwiftSyntax

/// WL-1, E45: the names one declaration (or statement) references, by line: the base names of
/// `DeclReferenceExpr` (member names of `MemberAccessExpr` included, `T(...)` read as `T`),
/// operators, `subscript` for a subscript call, and `IdentifierType` / `MemberType`
/// names. A use of a local binding or closure
/// parameter of the unit (resolved by ``LocalScopeResolver``), an anonymous `$0` and a name in
/// `excluded` are left out. So are they from the calls it collects for ``SwiftCalledTests`` (E123).
///
/// In a type declared in the unit's body it collects only calls on a named type: the bare names and `self` there are
/// that type's, whose members aren't read.
final class SwiftNameVisitor: SyntaxVisitor {
    /// Where the visited code is.
    struct Place {
        /// The types the unit is declared in.
        var scope: SwiftLexicalScope
        var unit: SyntaxIdentifier
        /// A part of the unit to leave out.
        var leftOut: SyntaxIdentifier?
    }

    private let converter: SourceLocationConverter
    private let locals: LocalBindingTable?
    private let excluded: Set<String>
    private let place: Place
    /// How many types declared in the unit's body are around the current node.
    private var localTypes = 0
    /// The names of the types and typealiases declared in the unit's body.
    private var localTypeNames: Set<String> = []
    private var recorded = SwiftLineReferences()

    /// What the code walked so far references. A type of the body comes before one of that name outside.
    var found: SwiftLineReferences {
        var references = recorded
        references.removeCalls(onTypes: localTypeNames)
        return references
    }

    init(converter: SourceLocationConverter, locals: LocalBindingTable?, excluded: Set<String>, place: Place) {
        self.place = place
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

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName {
            recordCall(node, of: name, on: .bare)
        } else if let member = node.calledExpression.as(MemberAccessExprSyntax.self), let base = member.base {
            recordCall(node, of: member.declName.baseName, on: SwiftCallSite.Receiver(base))
        }
        return .visitChildren
    }

    /// A subscript call references the declaration named `subscript` (``SwiftDeclarationVisitor``).
    override func visit(_ node: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        let line = converter.location(for: node.leftSquare.positionAfterSkippingLeadingTrivia).line
        recorded.names[line, default: []].insert("subscript")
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

    override func visit(_ node: AttributeListSyntax) -> SyntaxVisitorContinueKind {
        node.id == place.leftOut ? .skipChildren : .visitChildren
    }

    // MARK: Types declared in the unit's body

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { enter(node.name) }

    override func visitPost(_: StructDeclSyntax) { localTypes -= 1 }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { enter(node.name) }

    override func visitPost(_: ClassDeclSyntax) { localTypes -= 1 }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { enter(node.name) }

    override func visitPost(_: EnumDeclSyntax) { localTypes -= 1 }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { enter(node.name) }

    override func visitPost(_: ActorDeclSyntax) { localTypes -= 1 }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        localTypeNames.insert(SwiftDeclarationVisitor.plain(node.name))
        return .visitChildren
    }

    private func enter(_ name: TokenSyntax) -> SyntaxVisitorContinueKind {
        localTypeNames.insert(SwiftDeclarationVisitor.plain(name))
        localTypes += 1
        return .visitChildren
    }

    // MARK: Recording

    private func recordCall(
        _ call: FunctionCallExprSyntax, of token: TokenSyntax, on receiver: SwiftCallSite.Receiver?
    ) {
        guard let receiver, case .identifier = token.tokenKind, locals?.uses[token.id] == nil else {
            return
        }
        // A local function that calls itself. The unit's own name may be a call of its overload.
        if let function = locals?.selfReferences[token.id], function != place.unit {
            return
        }
        if localTypes > 0, !receiver.isNamedType {
            return
        }
        let name = SwiftDeclarationVisitor.plain(token)
        guard receiver != .bare || !excluded.contains(name) else {
            return
        }
        let line = converter.location(for: token.positionAfterSkippingLeadingTrivia).line
        recorded.calls[line, default: []].insert(
            SwiftCallSite(name: name, receiver: receiver, scope: place.scope, call: BareCall(call))
        )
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
        recorded.names[converter.location(for: token.positionAfterSkippingLeadingTrivia).line, default: []].insert(name)
    }
}

import SwiftSyntax

/// SW-14: collects the names a declaration refers to and the resources it names by literal.
///
/// Names are read as ``SwiftNameVisitor`` reads them (base names of references, member names,
/// type names, operators, `subscript`), but without resolving locals: a local that shares a
/// helper's name reaches the helper too, which only widens the call graph. A resource is the
/// string literal of a `forResource:` argument (`Bundle.module.url(forResource:withExtension:)`,
/// `path(forResource:ofType:)`), joined with the `withExtension:` / `ofType:` literal when
/// there is one. A `forResource:` argument that is not a plain non-empty literal (a parameter,
/// an interpolation, `nil`), a `forResourcesWithExtension:` / `forResourcesOfType:` call and a
/// `resourceURL` / `resourcePath` read may read any resource, so they record
/// ``ContextReferences/anyResource`` (CL-2, E79) rather than nothing.
final class ContextReferenceVisitor: SyntaxVisitor {
    private(set) var references = ContextReferences()
    private let locals: LocalBindingTable

    init(locals: LocalBindingTable) {
        self.locals = locals
        super.init(viewMode: .sourceAccurate)
    }

    static func references(of node: some SyntaxProtocol) -> ContextReferences {
        let visitor = ContextReferenceVisitor(locals: LocalBindingTable.resolve(in: node))
        visitor.walk(node)
        return visitor.references
    }

    /// What a type's attributes and inheritance clause refer to.
    static func references(
        of attributes: AttributeListSyntax, inheriting clause: InheritanceClauseSyntax?
    ) -> ContextReferences {
        var all = references(of: attributes)
        if let clause {
            all.formUnion(references(of: clause))
            all.inheritedNames = references(of: clause).bareNames
        }
        return all
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let kind: WritableKeyPath<ContextReferences, Set<String>> = Self.isBare(node) ? \.bareNames : \.memberNames
        let isLocal = locals.uses[node.baseName.id] != nil
        record(node.baseName, as: isLocal ? nil : kind)
        if kind == \.bareNames, !isLocal, !Self.isCalled(node) {
            references.valueNames.insert(SwiftDeclarationVisitor.plain(node.baseName))
        }
        if kind == \.memberNames {
            record(node.baseName, ofType: Self.writtenType(of: node.parent?.as(MemberAccessExprSyntax.self)?.base))
        }
        return .visitChildren
    }

    /// `if let ledger {`: the name is also the property's or global's it unwraps.
    override func visit(_ node: OptionalBindingConditionSyntax) -> SyntaxVisitorContinueKind {
        if node.initializer == nil, let name = node.pattern.as(IdentifierPatternSyntax.self)?.identifier {
            references.bareNames.insert(SwiftDeclarationVisitor.plain(name))
        }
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

    override func visit(_: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        references.names.insert("subscript")
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, as: \.memberNames)
        record(
            node.name,
            ofType: node.baseType.as(IdentifierTypeSyntax.self)?.name ?? node.baseType.as(MemberTypeSyntax.self)?.name
        )
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if Self.bundleWideMembers.contains(node.declName.baseName.text) {
            references.resources.insert(ContextReferences.anyResource)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let resource = Self.resource(node.arguments) {
            references.resources.insert(resource)
        }
        let callee = node.calledExpression.as(DeclReferenceExprSyntax.self)
            ?? node.calledExpression.as(MemberAccessExprSyntax.self)?.declName
        if let callee, Self.isBare(callee), locals.uses[callee.baseName.id] == nil {
            references.calls[SwiftDeclarationVisitor.plain(callee.baseName), default: []].insert(BareCall(node))
        }
        return .visitChildren
    }

    /// Bundle members that hand out the whole resource directory.
    private static let bundleWideMembers: Set<String> = ["resourceURL", "resourcePath"]
    /// Bundle methods that list every resource of a type.
    private static let bundleWideLabels: Set<String> = ["forResourcesWithExtension", "forResourcesOfType"]

    /// Whether the name is used alone or after `self`, `Self` or `super`.
    private static func isBare(_ node: DeclReferenceExprSyntax) -> Bool {
        guard LocalBindingSyntax.isMemberName(node) else { return true }
        guard let base = node.parent?.as(MemberAccessExprSyntax.self)?.base else { return false }
        let name = base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind
        return base.is(SuperExprSyntax.self) || name == .keyword(.self) || name == .keyword(.Self)
    }

    /// Whether the name, alone or after its `self`, is what a call calls.
    private static func isCalled(_ node: DeclReferenceExprSyntax) -> Bool {
        let callee = LocalBindingSyntax.isMemberName(node) ? node.parent : Syntax(node)
        guard let call = callee?.parent?.as(FunctionCallExprSyntax.self) else { return false }
        return call.calledExpression.id == callee?.id
    }

    /// The name of the type that `base` spells, or makes a value of (`Ledger`, `Lib.Ledger`, `Ledger(1)`), going by its
    /// capital letter.
    private static func writtenType(of base: ExprSyntax?) -> TokenSyntax? {
        let callee = base?.as(FunctionCallExprSyntax.self)?.calledExpression
        let spelled = callee ?? base
        let name = spelled?.as(DeclReferenceExprSyntax.self)?.baseName
            ?? spelled?.as(MemberAccessExprSyntax.self)?.declName.baseName
        guard let name, name.text.first?.isUppercase == true else { return nil }
        // `XCTUnwrap(total).isTen`
        return callee != nil && AssertionRecognizer.xctestFunctions.contains(name.text) ? nil : name
    }

    private func record(_ member: TokenSyntax, ofType type: TokenSyntax?) {
        guard case .identifier = member.tokenKind else { return }
        let prefix = type.map { SwiftDeclarationVisitor.plain($0) + "." } ?? ""
        references.typedMemberNames.insert(prefix + SwiftDeclarationVisitor.plain(member))
    }

    /// `kind` is how the name is used, `nil` for a local's.
    private func record(
        _ token: TokenSyntax, as kind: WritableKeyPath<ContextReferences, Set<String>>? = \.bareNames
    ) {
        guard token.presence == .present else { return }
        switch token.tokenKind {
        case .identifier, .binaryOperator, .prefixOperator, .postfixOperator:
            let name = SwiftDeclarationVisitor.plain(token)
            references.names.insert(name)
            if let kind { references[keyPath: kind].insert(name) }

        default:
            break
        }
    }

    /// `forResource: "name"` with an optional `withExtension:` / `ofType:` literal;
    /// ``ContextReferences/anyResource`` for a name that is not a plain non-empty literal or a
    /// call that lists resources; `nil` when the call reads no resource.
    private static func resource(_ arguments: LabeledExprListSyntax) -> String? {
        func argument(_ labels: Set<String>) -> LabeledExprSyntax? {
            arguments.first { $0.label.map { labels.contains($0.text) } ?? false }
        }
        func literal(_ labels: Set<String>) -> String? {
            argument(labels).flatMap { plainString($0.expression) }
        }
        if argument(bundleWideLabels) != nil { return ContextReferences.anyResource }
        guard argument(["forResource"]) != nil else { return nil }
        guard let name = literal(["forResource"]), !name.isEmpty else { return ContextReferences.anyResource }
        guard let ext = literal(["withExtension", "ofType"]), !ext.isEmpty else { return name }
        return name + "." + ext
    }

    /// The text of a string literal without interpolation.
    private static func plainString(_ expression: ExprSyntax) -> String? {
        guard let literal = expression.as(StringLiteralExprSyntax.self) else { return nil }
        var text = ""
        for segment in literal.segments {
            guard let piece = segment.as(StringSegmentSyntax.self) else { return nil }
            text += piece.content.text
        }
        return text
    }
}

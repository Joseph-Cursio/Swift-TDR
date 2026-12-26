import SwiftSyntax

/// D12: collects a file's ``DeclaredName``s, never one inside a body.
final class DeclaredNameVisitor: SyntaxVisitor {
    private(set) var names: [DeclaredName] = []
    private var containers: [(name: String, isPrivate: Bool)] = []

    // MARK: Types

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visitPost(_: StructDeclSyntax) { containers.removeLast() }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visitPost(_: ClassDeclSyntax) { containers.removeLast() }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visitPost(_: EnumDeclSyntax) { containers.removeLast() }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visitPost(_: ActorDeclSyntax) { containers.removeLast() }
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { enter(node, node.name) }
    override func visitPost(_: ProtocolDeclSyntax) { containers.removeLast() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        containers.append((TestSyntax.extendedPath(node).last ?? "", isPrivate(node.modifiers)))
        return .visitChildren
    }

    override func visitPost(_: ExtensionDeclSyntax) { containers.removeLast() }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node.name, .type, node.modifiers)
        return .skipChildren
    }

    // MARK: Members

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let labels = node.signature.parameterClause.parameters.map { Self.plain($0.firstName) }
        let returned = node.signature.returnClause.map { returnedTypes($0.type) } ?? []
        record(node.name, .function(labels: labels), node.modifiers, returned: returned)
        return .skipChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings {
            for token in binding.pattern.tokens(viewMode: .sourceAccurate)
            where token.parent?.is(IdentifierPatternSyntax.self) == true {
                record(token, .value, node.modifiers)
            }
        }
        return .skipChildren
    }

    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
        for element in node.elements {
            let labels = element.parameterClause?.parameters.map { $0.firstName.map(Self.plain) ?? "_" }
            record(element.name, labels.map { .function(labels: $0) } ?? .value, node.modifiers)
            names[names.count - 1].caseOf = labels == nil ? nil : containers.last?.name
        }
        return .skipChildren
    }

    override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    override func visit(_: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    // MARK: Helpers

    private func enter(_ node: some DeclGroupSyntax, _ name: TokenSyntax) -> SyntaxVisitorContinueKind {
        record(name, .type, node.modifiers)
        containers.append((Self.plain(name), isPrivate(node.modifiers)))
        return .visitChildren
    }

    private func record(
        _ name: TokenSyntax, _ kind: DeclaredName.Kind, _ modifiers: DeclModifierListSyntax, returned: [String] = []
    ) {
        names.append(DeclaredName(
            name: Self.plain(name),
            container: containers.last?.name,
            kind: kind,
            isPrivate: isPrivate(modifiers),
            returned: returned
        ))
    }

    private func returnedTypes(_ type: TypeSyntax) -> [String] {
        if let optional = type.as(OptionalTypeSyntax.self) {
            return returnedTypes(optional.wrappedType)
        }
        if let optional = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return returnedTypes(optional.wrappedType)
        }
        if let array = type.as(ArrayTypeSyntax.self) {
            return returnedTypes(array.element)
        }
        if let dictionary = type.as(DictionaryTypeSyntax.self) {
            return returnedTypes(dictionary.value)
        }
        if let tuple = type.as(TupleTypeSyntax.self) {
            return tuple.elements.flatMap { returnedTypes($0.type) }
        }
        guard let name = type.as(IdentifierTypeSyntax.self)?.name ?? type.as(MemberTypeSyntax.self)?.name else {
            return []
        }
        return name.tokenKind == .keyword(.Self) ? [containers.last?.name].compactMap(\.self) : [Self.plain(name)]
    }

    private func isPrivate(_ modifiers: DeclModifierListSyntax) -> Bool {
        containers.last?.isPrivate == true || TestSyntax.isFilePrivate(modifiers)
    }

    private static func plain(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }
}

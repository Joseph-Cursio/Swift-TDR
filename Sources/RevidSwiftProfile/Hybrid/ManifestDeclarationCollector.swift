import SwiftSyntax

/// E91: walks a manifest for ``ManifestDeclarations``.
final class ManifestDeclarationCollector: SyntaxVisitor {
    var declarations = ManifestDeclarations()

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = ManifestDeclarations.name(node.name)
        switch node.name.tokenKind {
        case .binaryOperator, .prefixOperator, .postfixOperator:
            declarations.operators.insert(name)

        default:
            declarations.bareNames.insert(name)
            declarations.memberNames.insert(name)
        }
        return .visitChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        addType(node.name)
    }

    override func visit(_: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        declarations.memberNames.insert("init")
        return .visitChildren
    }

    override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        declarations.declaresSubscript = true
        return .visitChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        let names = node.bindings.compactMap { binding in
            binding.pattern.as(IdentifierPatternSyntax.self).map { ManifestDeclarations.name($0.identifier) }
        }
        switch Self.scope(of: node) {
        case .member:
            declarations.memberNames.formUnion(names)

        case .file:
            let computed = node.bindings.contains { $0.accessorBlock != nil }
            if computed || !node.attributes.isEmpty {
                declarations.bareNames.formUnion(names)
            }

        case .local:
            break
        }
        return .visitChildren
    }

    private func addType(_ name: TokenSyntax) -> SyntaxVisitorContinueKind {
        let text = ManifestDeclarations.name(name)
        declarations.bareNames.insert(text)
        declarations.memberNames.insert(text)
        return .visitChildren
    }

    private enum Scope { case file, member, local }

    /// Where `node` is declared: in a type or extension's body, at file scope (possibly inside a
    /// `#if`), or in a function, closure, accessor or statement body.
    private static func scope(of node: some SyntaxProtocol) -> Scope {
        var current = node.parent
        while let ancestor = current {
            if ancestor.is(MemberBlockSyntax.self) {
                return .member
            }
            if ancestor.is(CodeBlockSyntax.self) || ancestor.is(ClosureExprSyntax.self)
                || ancestor.is(AccessorBlockSyntax.self) {
                return .local
            }
            if ancestor.is(SourceFileSyntax.self) {
                return .file
            }
            current = ancestor.parent
        }
        return .file
    }
}

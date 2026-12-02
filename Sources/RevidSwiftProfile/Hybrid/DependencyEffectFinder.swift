import SwiftSyntax

/// E91: whether a dependency statement (``DependencyStatements``) could do more than change
/// requirements: a closure, a call to a function named in lower case with no receiver, a use of
/// anything the manifest declares that runs its own code (``ManifestDeclarations``: `Deps.local()`,
/// `.local()`, `Local()`, a computed variable, a declared operator or subscript), and how often
/// the package's name is referenced (a member name such as `.package(url:)` and an argument label
/// such as `package:` are not references). A `#if` condition (`os(Windows)`, `compiler(>=6.0)`)
/// calls nothing, so only a clause's body is read.
final class DependencyEffectFinder: SyntaxVisitor {
    private let package: String
    private let declarations: ManifestDeclarations
    /// A closure, a lower-case free function call or a use of the manifest's own code was found.
    private(set) var found = false
    /// References to the package's name.
    private(set) var references = 0

    init(package: String, declarations: ManifestDeclarations) {
        self.package = package
        self.declarations = declarations
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        found = true
        return .skipChildren
    }

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        if let elements = node.elements {
            walk(elements)
        }
        return .skipChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let callee = node.calledExpression.as(DeclReferenceExprSyntax.self),
           callee.baseName.text.first(where: { $0 != "`" })?.isUppercase != true {
            found = true
        }
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        let isMemberName = node.parent?.as(MemberAccessExprSyntax.self)?.declName.id == node.id
        let name = ManifestDeclarations.name(node.baseName)
        if isMemberName {
            found = found || declarations.memberNames.contains(name)
        } else if name == package {
            references += 1
        } else {
            found = found || declarations.bareNames.contains(name)
        }
        return .visitChildren
    }

    override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        found = found || declarations.operators.contains(node.operator.text)
        return .visitChildren
    }

    override func visit(_ node: PrefixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        found = found || declarations.operators.contains(node.operator.text)
        return .visitChildren
    }

    override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        found = found || declarations.operators.contains(node.operator.text)
        return .visitChildren
    }

    override func visit(_: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        found = found || declarations.declaresSubscript
        return .visitChildren
    }
}

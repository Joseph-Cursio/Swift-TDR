import SwiftSyntax

/// E98: every function call in a syntax tree, in source order (``PropertyTestLibrary``).
final class LibraryCallFinder: SyntaxVisitor {
    private(set) var calls: [FunctionCallExprSyntax] = []

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        calls.append(node)
        return .visitChildren
    }
}

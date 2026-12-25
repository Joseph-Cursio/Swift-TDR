import SwiftSyntax

/// D6: a file's function bodies that say which file it is: they hold an assertion or call something. An empty
/// `measure` block, which Xcode's templates put in every test file, is no such call.
final class WorkingBodies: SyntaxVisitor {
    private var hashes: Set<String> = []
    /// Whether each function body around the current node calls something, outermost first.
    private var isWorking: [Bool] = []

    /// Their ``BodyHasher`` hashes.
    static func hashes(in tree: SourceFileSyntax) -> Set<String> {
        let visitor = WorkingBodies(viewMode: .sourceAccurate)
        visitor.walk(tree)
        return visitor.hashes
    }

    override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.is(FunctionDeclSyntax.self) == true { isWorking.append(false) }
        return .visitChildren
    }

    override func visitPost(_ node: CodeBlockSyntax) {
        guard node.parent?.is(FunctionDeclSyntax.self) == true, isWorking.removeLast() else { return }
        hashes.insert(BodyHasher.hash(node))
        noteCall()
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if SyntaxQueries.calledName(node) == "measure", node.trailingClosure?.statements.isEmpty == true {
            return .skipChildren
        }
        noteCall()
        return .visitChildren
    }

    override func visit(_: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        noteCall()
        return .visitChildren
    }

    override func visit(_: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind {
        noteCall()
        return .visitChildren
    }

    private func noteCall() {
        if !isWorking.isEmpty { isWorking[isWorking.count - 1] = true }
    }
}

import SwiftSyntax

/// D12: when a mutation of a local takes effect relative to the uses of that local.
extension LocalBindingTable {
    /// D12: where the mutation at `node` takes effect: where it is written, except that one in a
    /// `defer` takes effect at the end of the block that holds the `defer`. `nil` when that block
    /// is the test body: the mutation runs after every assertion.
    func effectivePosition(of node: Syntax) -> AbsolutePosition? {
        guard let deferStatement = Self.outermostDefer(of: node),
              let block = Self.enclosingStatementList(of: Syntax(deferStatement)) else {
            return node.position
        }
        return block.parent?.id == bodyID ? nil : block.endPosition
    }

    /// D12: the mutation at `mutation` lies later in the body of a loop that also holds `use`, and
    /// the binding at `index` is declared outside that loop, so the next iteration's `use` sees it.
    /// A binding declared inside the loop (its body, or the loop's own pattern or condition) starts
    /// afresh each iteration. A closure passed to `forEach` is a loop body too.
    func isLoopCarried(_ mutation: Syntax, to use: Syntax, of index: Int) -> Bool {
        let declared = bindings[index].position
        var node = mutation.parent
        while let current = node {
            if let loopBody = loopBody(of: current), Self.contains(loopBody, mutation), Self.contains(loopBody, use) {
                return !(current.position <= declared && declared < current.endPosition)
            }
            if current.is(FunctionDeclSyntax.self) || current.is(ClosureExprSyntax.self) {
                return false
            }
            node = current.parent
        }
        return false
    }

    /// The body `node` runs repeatedly: a `for`, `while` or `repeat` body, or the statements of a
    /// closure passed to `forEach`.
    private func loopBody(of node: Syntax) -> Syntax? {
        if let body = node.as(ForStmtSyntax.self)?.body ?? node.as(WhileStmtSyntax.self)?.body
            ?? node.as(RepeatStmtSyntax.self)?.body {
            return Syntax(body)
        }
        if let closure = node.as(ClosureExprSyntax.self), closureCallSites[closure.id]?.name == "forEach" {
            return Syntax(closure.statements)
        }
        return nil
    }

    private static func contains(_ outer: Syntax, _ inner: Syntax) -> Bool {
        outer.position <= inner.position && inner.endPosition <= outer.endPosition
    }

    /// The outermost `defer` enclosing `node` within its function or closure.
    private static func outermostDefer(of node: Syntax) -> DeferStmtSyntax? {
        var found: DeferStmtSyntax?
        var current = node.parent
        while let candidate = current {
            if let deferStatement = candidate.as(DeferStmtSyntax.self) {
                found = deferStatement
            }
            if candidate.is(FunctionDeclSyntax.self) || candidate.is(ClosureExprSyntax.self) {
                break
            }
            current = candidate.parent
        }
        return found
    }

    /// The statement list (scope) holding `node`; an `#if` clause is not a scope.
    private static func enclosingStatementList(of node: Syntax) -> CodeBlockItemListSyntax? {
        var current = node.parent
        while let candidate = current {
            if let list = candidate.as(CodeBlockItemListSyntax.self),
               list.parent?.is(IfConfigClauseSyntax.self) != true {
                return list
            }
            current = candidate.parent
        }
        return nil
    }
}

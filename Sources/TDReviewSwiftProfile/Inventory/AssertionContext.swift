import SwiftSyntax
import TDReviewCore

/// Where an assertion sits within a test body (SW-16a, D12).
enum AssertionContext {
    /// D12: helpers that always run the closure passed to them.
    private static let alwaysRunningHelpers: Set<String> = [
        "withKnownIssue", "propertyCheck", "confirmation", "measure", "autoreleasepool",
    ]

    /// Fills in what `fact`'s place in `body` says: its condition depth, and whether its failure counts (D12).
    static func place(
        _ fact: inout AssertionFact, at node: Syntax, in body: some SyntaxProtocol, transparent: Set<SyntaxIdentifier>
    ) {
        fact.conditionDepth = conditionDepth(node, in: body, transparent: transparent)
        fact.isConditional = fact.conditionDepth > 0
        fact.isSwallowed = isSwallowed(node, in: body)
        fact.isInKnownIssue = isInKnownIssue(node, in: body)
    }

    /// SW-16a, D12: the assertion's *condition depth*, the number of enclosing conditions between
    /// it and the body: each `if` body or `else`, `guard` body, `switch` case, ternary branch and
    /// `#if` clause (whether the assertion exists at all depends on the condition), each `for …
    /// where` clause, and each piece of code that may never run: a `for` or `while` body (a
    /// `repeat` body runs at least once), a closure body unless the closure is an argument of an
    /// assertion or of a helper that always runs it, and a nested function body. `defer` always
    /// runs. So adding an `if` inside a loop makes an assertion deeper.
    ///
    /// Conditions are counted in clauses (``ConditionClauses``) so that equivalent spellings agree:
    /// an `if` body counts its clauses (`if a, b`, `if a && b` and `if (a && b)` count two, like
    /// `if a { if b {…} }`), and so do a `while` body and a `for … where` clause; an `else` always
    /// counts one (so `else if b` and `else { if b }` both count two); the k-th `switch` case
    /// counts k plus its `where` clauses and `default` the cases before it (so a `switch` matches
    /// its `else if` chain); and a `guard … else { continue }` or `if c { continue }` (or `break`,
    /// with or without an `else`) counts its clauses for every later statement of its block (so it
    /// matches `for … where`), also from inside a nested `do` block.
    ///
    /// E106: a function in `transparent` (a folded helper's declaration in a composite body) adds
    /// nothing: its assertions read at the depth they have in the helper, as they would inlined.
    static func conditionDepth(
        _ node: some SyntaxProtocol, in body: some SyntaxProtocol, transparent: Set<SyntaxIdentifier> = []
    ) -> Int {
        var depth = 0
        var child = Syntax(node)
        while child.id != body.id, let ancestor = child.parent {
            if !transparent.contains(ancestor.id) {
                depth += branchDepth(ancestor, child: child)
            }
            if let statements = ancestor.as(CodeBlockItemListSyntax.self) {
                depth += skippingStatementsDepth(before: child, in: statements)
            }
            child = ancestor
        }
        return depth
    }

    /// D12: how many conditions `child` of `ancestor` adds.
    private static func branchDepth(_ ancestor: Syntax, child: Syntax) -> Int {
        if let ifExpression = ancestor.as(IfExprSyntax.self) {
            if child.id == ifExpression.body.id {
                return ConditionClauses.count(ifExpression.conditions)
            }
            let elseID = ifExpression.elseBody.map { Syntax($0).id }
            return child.id == elseID ? 1 : 0
        }
        if let switchCase = ancestor.as(SwitchCaseSyntax.self) {
            return child.id == switchCase.statements.id ? ConditionClauses.switchCase(switchCase) : 0
        }
        if let loop = ancestor.as(WhileStmtSyntax.self) {
            return child.id == loop.body.id ? ConditionClauses.count(loop.conditions) : 0
        }
        if let loop = ancestor.as(ForStmtSyntax.self) {
            guard child.id == loop.body.id else {
                return 0
            }
            return 1 + (loop.whereClause.map { ConditionClauses.count($0.condition) } ?? 0)
        }
        return isBranch(ancestor, child: child) || mayNeverRun(ancestor) ? 1 : 0
    }

    /// D12: statements of a block that a preceding `guard … else { continue }` or
    /// `if c { continue }` (or `break`, with or without an `else`) may skip are under that
    /// statement's clauses; so are those after a `do` block holding such a statement.
    private static func skippingStatementsDepth(before child: Syntax, in statements: CodeBlockItemListSyntax) -> Int {
        statements.prefix { Syntax($0).id != child.id }.reduce(0) { depth, item in
            depth + skippingClauses(item.item)
        }
    }

    /// The clauses for which `item` skips the statements after it (0 when it never does).
    private static func skippingClauses(_ item: CodeBlockItemSyntax.Item) -> Int {
        if let guardStatement = item.as(GuardStmtSyntax.self) {
            return endsInLoopExit(guardStatement.body) ? ConditionClauses.count(guardStatement.conditions) : 0
        }
        if let doStatement = item.as(DoStmtSyntax.self) {
            return doStatement.body.statements.reduce(0) { $0 + skippingClauses($1.item) }
        }
        let ifExpression = item.as(ExpressionStmtSyntax.self)?.expression.as(IfExprSyntax.self)
            ?? item.as(IfExprSyntax.self)
        if let ifExpression, endsInLoopExit(ifExpression.body) {
            return ConditionClauses.count(ifExpression.conditions)
        }
        return 0
    }

    /// The block's last statement is `continue` or `break`.
    private static func endsInLoopExit(_ block: CodeBlockSyntax) -> Bool {
        guard let last = block.statements.last?.item else {
            return false
        }
        return last.is(ContinueStmtSyntax.self) || last.is(BreakStmtSyntax.self)
    }

    /// `child` of `ancestor` is a branch: an `#if` clause, a `guard` body or a ternary branch.
    /// (`if` bodies, `else` and `switch` cases are counted by ``branchDepth(_:child:)``.)
    private static func isBranch(_ ancestor: Syntax, child: Syntax) -> Bool {
        if ancestor.is(IfConfigClauseSyntax.self) {
            return true
        }
        if let guardStatement = ancestor.as(GuardStmtSyntax.self) {
            return child.id == guardStatement.body.id
        }
        if let ternary = ancestor.as(TernaryExprSyntax.self) {
            return child.id == ternary.thenExpression.id || child.id == ternary.elseExpression.id
        }
        if let ternary = ancestor.as(UnresolvedTernaryExprSyntax.self) {
            return child.id == ternary.thenExpression.id
        }
        if let list = ancestor.as(ExprListSyntax.self), list.parent?.is(SequenceExprSyntax.self) == true {
            // Unfolded `c ? a : b`: everything after the `? a :` element is the else branch.
            return list.prefix { $0.id != child.id }.contains { $0.is(UnresolvedTernaryExprSyntax.self) }
        }
        return false
    }

    /// D12: `child` of `ancestor` is code that may never run: a closure body that is not always
    /// run, or a nested function body. (`for` and `while` bodies are counted by
    /// ``branchDepth(_:child:)``.)
    private static func mayNeverRun(_ ancestor: Syntax) -> Bool {
        if let closure = ancestor.as(ClosureExprSyntax.self) {
            return !alwaysRuns(closure)
        }
        return ancestor.is(FunctionDeclSyntax.self)
    }

    /// D12: `closure` is an argument (or trailing closure) of an assertion, or of a helper that
    /// always runs it (`withKnownIssue`, `propertyCheck`, `confirmation`, `measure`,
    /// `XCTContext.runActivity`, `autoreleasepool`).
    private static func alwaysRuns(_ closure: ClosureExprSyntax) -> Bool {
        var node = Syntax(closure).parent
        if node?.is(LabeledExprSyntax.self) == true || node?.is(MultipleTrailingClosureElementSyntax.self) == true {
            node = node?.parent?.parent
        }
        guard let call = node else {
            return false
        }
        if AssertionRecognizer.isAssertion(call) {
            return true
        }
        guard let functionCall = call.as(FunctionCallExprSyntax.self),
              let name = SyntaxQueries.calledName(functionCall) else {
            return false
        }
        if name == "runActivity" {
            let base = functionCall.calledExpression.as(MemberAccessExprSyntax.self)?.base
            return base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "XCTContext"
        }
        return alwaysRunningHelpers.contains(name)
    }

    /// SW-16a, D12: the assertion is in the body of a `do` whose `catch` clauses neither
    /// assert, record an issue, call `XCTFail`, nor `throw`.
    static func isSwallowed(_ node: some SyntaxProtocol, in body: some SyntaxProtocol) -> Bool {
        SyntaxQueries.hasAncestor(of: node, below: body) { ancestor, child in
            guard let doStatement = ancestor.as(DoStmtSyntax.self), child.id == doStatement.body.id else {
                return false
            }
            return !doStatement.catchClauses.isEmpty && !doStatement.catchClauses.contains(where: recordsFailure)
        }
    }

    /// D12, E127: the assertion is in the closure whose issues a `withKnownIssue` expects: its trailing closure or its
    /// last unlabelled argument, and not `when:` or `matching:`.
    static func isInKnownIssue(_ node: some SyntaxProtocol, in body: some SyntaxProtocol) -> Bool {
        SyntaxQueries.hasAncestor(of: node, below: body) { ancestor, child in
            guard let call = ancestor.as(FunctionCallExprSyntax.self),
                  SyntaxQueries.calledName(call) == "withKnownIssue" else {
                return false
            }
            if let trailing = call.trailingClosure {
                return child.id == trailing.id
            }
            guard child.id == call.arguments.id, let argument = call.arguments.last(where: { $0.label == nil }) else {
                return false
            }
            return argument.position <= node.position && node.endPosition <= argument.endPosition
        }
    }

    /// A `catch` that records the failure is not swallowing (D12, SW-1).
    static func recordsFailure(_ clause: CatchClauseSyntax) -> Bool {
        SyntaxQueries.contains(in: clause.body) { node in
            node.is(ThrowStmtSyntax.self) || AssertionRecognizer.isAssertion(node)
        }
    }
}

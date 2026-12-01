import SwiftSyntax

/// D12: the syntactic questions ``LocalScopeResolver`` asks about binding sites, uses and
/// assignments.
enum LocalBindingSyntax {
    private static let comparisonOperators: Set<String> = ["==", "!=", "<=", ">=", "===", "!=="]

    /// `=` or a compound assignment operator (`+=`, `<<=`, …) in an unfolded sequence.
    static func isAssignment(_ element: ExprSyntax) -> Bool {
        if element.is(AssignmentExprSyntax.self) {
            return true
        }
        guard let text = element.as(BinaryOperatorExprSyntax.self)?.operator.text else {
            return false
        }
        return text.hasSuffix("=") && !comparisonOperators.contains(text)
    }

    /// D12: a member name (`x.name`, `.name`, `\.name`) is never a use of a local. A callee
    /// (`isValid(x)`) is: Swift's lexical lookup calls a local closure of that name.
    static func isMemberName(_ node: DeclReferenceExprSyntax) -> Bool {
        guard let parent = node.parent else {
            return false
        }
        if let member = parent.as(MemberAccessExprSyntax.self) {
            return member.declName.id == node.id
        }
        return parent.is(KeyPathPropertyComponentSyntax.self)
    }

    /// A closure's parameter names in order (`x` in `{ x in … }`, `b` in `{ (a: Int, b) in … }`).
    static func parameterNames(of closure: ClosureExprSyntax) -> [TokenSyntax] {
        switch closure.signature?.parameterClause {
        case let .simpleInput(parameters):
            parameters.map(\.name)

        case let .parameterClause(clause):
            clause.parameters.map { $0.secondName ?? $0.firstName }

        case nil:
            []
        }
    }

    /// Every name a pattern binds.
    static func identifierPatterns(in pattern: PatternSyntax) -> [TokenSyntax] {
        if let identifier = pattern.as(IdentifierPatternSyntax.self) {
            return [identifier.identifier]
        }
        return pattern.tokens(viewMode: .sourceAccurate).filter { token in
            token.parent?.is(IdentifierPatternSyntax.self) == true
        }
    }

    /// D12: the binding name `token` is declared `var` (`var x = …`, `if var x`, `for var x in`,
    /// `case var x`, `let (a, var b)`): a method call on it is a mutation.
    static func isDeclaredVar(_ token: TokenSyntax) -> Bool {
        var node = token.parent
        while let current = node {
            if let declaration = current.as(VariableDeclSyntax.self) {
                return declaration.bindingSpecifier.tokenKind == .keyword(.var)
            }
            if let binding = current.as(OptionalBindingConditionSyntax.self) {
                return binding.bindingSpecifier.tokenKind == .keyword(.var)
            }
            if let pattern = current.as(ValueBindingPatternSyntax.self) {
                return pattern.bindingSpecifier.tokenKind == .keyword(.var)
            }
            if current.is(StmtSyntax.self) || current.is(DeclSyntax.self) || current.is(ClosureExprSyntax.self)
                || current.is(CodeBlockItemSyntax.self) || current.is(ConditionElementSyntax.self)
                || current.is(SwitchCaseItemSyntax.self) || current.is(CatchItemSyntax.self) {
                return false
            }
            node = current.parent
        }
        return false
    }

    /// `x`, `let x` or `var x`: a pattern that binds one whole value.
    static func isSimpleBinding(_ pattern: PatternSyntax) -> Bool {
        if pattern.is(IdentifierPatternSyntax.self) {
            return true
        }
        return pattern.as(ValueBindingPatternSyntax.self)?.pattern.is(IdentifierPatternSyntax.self) == true
    }

    /// The position of `clause` among the `catch` clauses of its `do` statement.
    static func catchClauseIndex(of clause: CatchClauseSyntax) -> Int {
        guard let list = clause.parent?.as(CatchClauseListSyntax.self) else {
            return 0
        }
        return list.enumerated().first { $0.element.id == clause.id }?.offset ?? 0
    }

    /// D12: the call an `inout` argument is passed to (its text is the mutation), or the
    /// argument itself outside a call.
    static func enclosingCall(of node: InOutExprSyntax) -> Syntax {
        var current = node.parent
        while let candidate = current, !candidate.is(StmtSyntax.self), !candidate.is(CodeBlockItemSyntax.self) {
            if candidate.is(FunctionCallExprSyntax.self) || candidate.is(SubscriptCallExprSyntax.self)
                || candidate.isProtocol(FreestandingMacroExpansionSyntax.self) {
                return candidate
            }
            current = candidate.parent
        }
        return Syntax(node)
    }

    /// D12: the call a closure is passed to (an argument or a trailing closure), as its receiver
    /// (`items` in `items.forEach { … }`, `nil` for a bare callee), name and other arguments
    /// (`items` in `sut.process(items) { … }`; closure arguments left out); `nil` when the closure
    /// is not passed to a call through a name.
    static func callSite(of closure: ClosureExprSyntax) -> ClosureCallSite? {
        var node = Syntax(closure).parent
        if node?.is(LabeledExprSyntax.self) == true {
            node = node?.parent?.parent
        } else if node?.is(MultipleTrailingClosureElementSyntax.self) == true {
            node = node?.parent?.parent
        }
        guard let call = node?.as(FunctionCallExprSyntax.self) else {
            return nil
        }
        let arguments = Array(call.arguments).filter { argument in
            !SyntaxQueries.unwrapParentheses(argument.expression).is(ClosureExprSyntax.self)
        }
        if let member = call.calledExpression.as(MemberAccessExprSyntax.self) {
            return ClosureCallSite(receiver: member.base, name: member.declName.baseName.text, arguments: arguments)
        }
        if let reference = call.calledExpression.as(DeclReferenceExprSyntax.self) {
            return ClosureCallSite(receiver: nil, name: reference.baseName.text, arguments: arguments)
        }
        return nil
    }

    /// The statement list directly holding the statement that contains `node`.
    static func enclosingStatementList(of node: Syntax) -> SyntaxIdentifier? {
        var current = node.parent
        while let candidate = current {
            if candidate.is(CodeBlockItemListSyntax.self) {
                return candidate.id
            }
            current = candidate.parent
        }
        return nil
    }

    /// The references an assignment target names whole: `x` for `x` or `(x)`, each such element
    /// of a tuple of targets; none for `x.y` or `x[i]`.
    static func wholeTargets(of expression: ExprSyntax) -> [DeclReferenceExprSyntax] {
        if let tuple = expression.as(TupleExprSyntax.self), tuple.elements.count > 1 {
            return tuple.elements.flatMap { wholeTargets(of: $0.expression) }
        }
        return SyntaxQueries.unwrapParentheses(expression).as(DeclReferenceExprSyntax.self).map { [$0] } ?? []
    }

    /// The root references of an assignment target: `x` for `x`, `x.y`, `x[i]`, `x!` and
    /// `x?.y`, and each element's root for a tuple of targets.
    static func assignedRoots(of expression: ExprSyntax) -> [DeclReferenceExprSyntax] {
        if let tuple = expression.as(TupleExprSyntax.self) {
            return tuple.elements.flatMap { assignedRoots(of: $0.expression) }
        }
        var current = expression
        while true {
            if let member = current.as(MemberAccessExprSyntax.self), let base = member.base {
                current = base
            } else if let subscriptCall = current.as(SubscriptCallExprSyntax.self) {
                current = subscriptCall.calledExpression
            } else if let unwrap = current.as(ForceUnwrapExprSyntax.self) {
                current = unwrap.expression
            } else if let chaining = current.as(OptionalChainingExprSyntax.self) {
                current = chaining.expression
            } else {
                break
            }
        }
        return current.as(DeclReferenceExprSyntax.self).map { [$0] } ?? []
    }
}

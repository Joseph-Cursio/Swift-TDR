import SwiftSyntax

/// D12: walks one test body in source order and resolves every use of a local name to the
/// binding in scope at that point, building ``LocalBindingTable``.
///
/// Scopes follow Swift's lexical rules: a statement list (but not an `#if` clause) is a scope
/// and its declarations are visible from the declaration on; `if` / `while` bindings reach
/// their body, `guard` bindings the statements after the `guard`, `for` variables the `where`
/// clause and body, closure parameters and `catch` / `case` bindings their body, a nested
/// function's parameters its body. A nested function is visible in its whole statement list.
/// A name inside its own initializer (or a nested function's own body) and a member name
/// (`x.name`, `\.name`) are never resolved; a callee (`isValid(x)`) resolves to a local of that
/// name in scope (a local closure or nested function shadows a function). Closures are numbered
/// by nesting depth; `$0` binds a parameter of the innermost closure. Each binding's mutations
/// are recorded in source order: assignments, `inout` passes, and method calls on a `var` (D12).
/// Local types are not entered: they cannot capture locals.
final class LocalScopeResolver: SyntaxVisitor {
    /// A closure being visited, with the anonymous parameters (`$0`) bound so far.
    struct OpenClosure {
        var id: SyntaxIdentifier
        var isAnonymous: Bool
        var parameters: [Int: Int] = [:]
    }

    var table = LocalBindingTable()
    var scopes = LocalScopeStack()
    /// Whether each statement list being visited pushed a scope.
    private var listScopes: [Bool] = []
    /// The closures enclosing the node being visited, innermost last.
    var closures: [OpenClosure] = []
    /// How many nested functions enclose the node being visited.
    private var functionDepth = 0

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: Statement lists and declarations

    override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
        // `#if` is not a scope: a declaration inside a clause is visible after it.
        let pushes = node.parent?.is(IfConfigClauseSyntax.self) != true
        listScopes.append(pushes)
        if pushes {
            scopes.push()
        }
        // D12: a nested function is visible in its whole scope.
        for item in node {
            if let function = item.item.as(FunctionDeclSyntax.self) {
                add(function.name, source: .function(function))
            }
        }
        return .visitChildren
    }

    override func visitPost(_: CodeBlockItemListSyntax) {
        if listScopes.removeLast() {
            scopes.pop()
        }
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        for binding in node.bindings {
            if let initializer = binding.initializer {
                walkOwnInitializer(initializer.value, of: binding.pattern)
            }
            if let accessors = binding.accessorBlock {
                inScope { walk(accessors) }
            }
            declare(binding.pattern, source: binding.initializer.map { .initializer($0.value) } ?? .uninitialised)
        }
        return .skipChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let body = node.body else {
            return .skipChildren
        }
        // The function's own name inside its body (recursion) is not a use, like a name in its
        // own initializer.
        scopes.enterOwnInitializer(of: [node.name.text])
        functionDepth += 1
        inScope {
            for (index, parameter) in node.signature.parameterClause.parameters.enumerated() {
                let source = LocalBinding.Source.functionParameter(
                    function: node.id,
                    depth: functionDepth,
                    index: index
                )
                add(parameter.secondName ?? parameter.firstName, source: source)
            }
            walk(body)
        }
        functionDepth -= 1
        scopes.leaveOwnInitializer(count: 1)
        // D12: it reads as a self-reference, so renaming a recursive function is no change.
        for token in body.tokens(viewMode: .sourceAccurate) where token.text == node.name.text {
            // A nested function of the same name has recorded its own first.
            if table.uses[token.id] == nil, table.selfReferences[token.id] == nil,
               let reference = token.parent?.as(DeclReferenceExprSyntax.self),
               !LocalBindingSyntax.isMemberName(reference) {
                table.recordSelfReference(token, of: node.id)
            }
        }
        return .skipChildren
    }

    override func visit(_: StructDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: ClassDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: EnumDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: ActorDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    // MARK: Control flow

    override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
        inScope {
            walkConditions(node.conditions)
            walk(node.body)
        }
        if let elseBody = node.elseBody {
            walk(Syntax(elseBody))
        }
        return .skipChildren
    }

    override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
        // The bindings are not visible in the `else` body, only after the guard.
        scopes.push()
        walkConditions(node.conditions)
        let declared = scopes.pop()
        walk(node.body)
        scopes.merge(declared)
        return .skipChildren
    }

    override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        inScope {
            walkConditions(node.conditions)
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        walk(node.sequence)
        inScope {
            if node.caseKeyword == nil {
                declare(node.pattern, source: .forIn(node.sequence))
            } else {
                walkPatternBindingSpellings(node.pattern, matched: .loop(node.sequence))
            }
            if let whereClause = node.whereClause {
                walk(whereClause)
            }
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        let index = LocalBindingSyntax.catchClauseIndex(of: node)
        inScope {
            if node.catchItems.isEmpty {
                // The implicit `error` shadows any outer `error`.
                let origin = LocalPatternOrigin(matched: .catchClause(index: index), pattern: nil, position: 0)
                scopes.bind("error", to: table.declare(
                    LocalBinding(name: "error", position: node.position, source: .pattern(origin))
                ))
            }
            for item in node.catchItems {
                if let pattern = item.pattern {
                    walkPatternBindingSpellings(pattern, matched: .catchClause(index: index))
                }
                if let whereClause = item.whereClause {
                    walk(whereClause)
                }
            }
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        let subject = node.parent?.parent?.as(SwitchExprSyntax.self)?.subject
        inScope {
            if case let .case(label) = node.label {
                for item in label.caseItems {
                    walkPatternBindingSpellings(item.pattern, matched: subject.map { .value($0) })
                    item.whereClause.map { walk($0) }
                }
            }
            walk(node.statements)
        }
        return .skipChildren
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        let captures: [ClosureCaptureSyntax] = node.signature?.capture.map { Array($0.items) } ?? []
        for capture in captures {
            if let initializer = capture.initializer {
                walk(initializer.value)
            }
        }
        let depth = closures.count + 1
        let parameters = LocalBindingSyntax.parameterNames(of: node)
        table.recordClosure(node, parameterCount: parameters.count)
        closures.append(OpenClosure(id: node.id, isAnonymous: node.signature?.parameterClause == nil))
        inScope {
            for capture in captures {
                if let initializer = capture.initializer {
                    add(capture.name, source: .initializer(initializer.value))
                }
            }
            for (index, name) in parameters.enumerated() {
                add(name, source: .closureParameter(closure: node.id, depth: depth, index: index))
            }
            walk(node.statements)
        }
        closures.removeLast()
        return .skipChildren
    }

    // MARK: Uses and mutations

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if case .dollarIdentifier = node.baseName.tokenKind {
            recordAnonymousParameter(node.baseName)
            return .skipChildren
        }
        guard case .identifier = node.baseName.tokenKind,
              node.argumentNames == nil,
              !LocalBindingSyntax.isMemberName(node),
              let binding = scopes.lookup(node.baseName.text) else {
            return .skipChildren
        }
        table.recordUse(node.baseName, of: binding)
        return .skipChildren
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let elements = Array(node.elements)
        for (index, element) in elements.enumerated() where index > 0 && LocalBindingSyntax.isAssignment(element) {
            let target = elements[index - 1]
            let isPlain = element.is(AssignmentExprSyntax.self) && target.is(DeclReferenceExprSyntax.self)
            recordMutation(
                of: target,
                node: Syntax(node),
                assignedValue: isPlain ? Array(elements[(index + 1)...]) : nil
            )
        }
        return .visitChildren
    }

    override func visit(_ node: InOutExprSyntax) -> SyntaxVisitorContinueKind {
        recordMutation(of: node.expression, node: LocalBindingSyntax.enclosingCall(of: node))
        return .visitChildren
    }

    /// D12: a method call on a `var` local mutates it.
    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let member = node.calledExpression.as(MemberAccessExprSyntax.self), let base = member.base {
            recordMutation(of: base, node: Syntax(node), onlyVar: true)
        }
        return .visitChildren
    }
}

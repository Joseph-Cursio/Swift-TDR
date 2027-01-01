import SwiftSyntax

/// D12: how ``LocalScopeResolver`` declares bindings, walks conditions and patterns, and records
/// uses and mutations.
extension LocalScopeResolver {
    func inScope(_ body: () -> Void) {
        scopes.push()
        body()
        scopes.pop()
    }

    func walkOwnInitializer(_ value: ExprSyntax, of pattern: PatternSyntax) {
        let names = LocalBindingSyntax.identifierPatterns(in: pattern).map(\.text)
        scopes.enterOwnInitializer(of: names)
        walk(value)
        scopes.leaveOwnInitializer(count: names.count)
    }

    func walkConditions(_ conditions: ConditionElementListSyntax) {
        for element in conditions {
            switch element.condition {
            case let .optionalBinding(binding):
                if let initializer = binding.initializer {
                    walkOwnInitializer(initializer.value, of: binding.pattern)
                    declare(binding.pattern, source: .initializer(initializer.value))
                } else if let identifier = binding.pattern.as(IdentifierPatternSyntax.self) {
                    // `if let x`: the unwrapped `x` stands for the outer local `x`, or for the
                    // non-local `x` (like `if let x = x`) when there is none. `if var x` is a new
                    // binding.
                    let name = identifier.identifier.text
                    if let outer = scopes.lookup(name), binding.bindingSpecifier.tokenKind != .keyword(.var) {
                        scopes.bind(name, to: outer)
                    } else {
                        add(identifier.identifier, source: .shorthand)
                    }
                }

            case let .matchingPattern(matching):
                walk(matching.initializer.value)
                walkPatternBindingSpellings(matching.pattern, matched: .value(matching.initializer.value))

            default:
                walk(element)
            }
        }
    }

    /// `case .some(let x)`, `catch let e`: references in the pattern resolve first; every name
    /// it binds is a pattern binding standing for what the pattern matches and its position.
    func walkPatternBindingSpellings(_ pattern: PatternSyntax, matched: LocalPatternOrigin.Matched?) {
        walk(pattern)
        // `catch let e` binds the whole error, like the implicit `error`.
        var isWholeError = false
        if case .catchClause = matched {
            isWholeError = LocalBindingSyntax.isSimpleBinding(pattern)
        }
        for (position, identifier) in LocalBindingSyntax.identifierPatterns(in: pattern).enumerated() {
            let origin = matched.map { matched in
                LocalPatternOrigin(matched: matched, pattern: isWholeError ? nil : pattern, position: position)
            }
            add(identifier, source: .pattern(origin))
        }
    }

    func declare(_ pattern: PatternSyntax, source: LocalBinding.Source, index: [Int] = []) {
        if let identifier = pattern.as(IdentifierPatternSyntax.self) {
            add(identifier.identifier, source: source, index: index)
        } else if let tuple = pattern.as(TuplePatternSyntax.self) {
            for (offset, element) in tuple.elements.enumerated() {
                declare(element.pattern, source: source, index: index + [offset])
            }
        } else if let binding = pattern.as(ValueBindingPatternSyntax.self) {
            declare(binding.pattern, source: source, index: index)
        } else {
            let matched: LocalPatternOrigin.Matched? = switch source {
            case let .initializer(value):
                .value(value)

            case let .forIn(sequence):
                .loop(sequence)

            default:
                nil
            }
            for (position, identifier) in LocalBindingSyntax.identifierPatterns(in: pattern).enumerated() {
                let origin = matched.map { LocalPatternOrigin(matched: $0, pattern: pattern, position: position) }
                add(identifier, source: .pattern(origin))
            }
        }
    }

    func add(_ token: TokenSyntax, source: LocalBinding.Source, index: [Int] = []) {
        guard token.text != "_" else {
            return
        }
        var binding = LocalBinding(name: token.text, position: token.position, source: source, tupleIndex: index)
        binding.isVar = LocalBindingSyntax.isDeclaredVar(token)
        binding.declaringList = LocalBindingSyntax.enclosingStatementList(of: Syntax(token))
        let declared = table.declare(binding, token: token)
        scopes.bind(token.text, to: declared)
    }

    /// D12: `$n` binds the `n`-th parameter of the innermost closure when it names none.
    func recordAnonymousParameter(_ token: TokenSyntax) {
        guard let index = Int(token.text.dropFirst()), let closure = closures.last, closure.isAnonymous else {
            return
        }
        let binding: Int
        if let existing = closure.parameters[index] {
            binding = existing
        } else {
            let source = LocalBinding.Source.closureParameter(closure: closure.id, depth: closures.count, index: index)
            binding = table.declare(LocalBinding(name: token.text, position: token.position, source: source))
            closures[closures.count - 1].parameters[index] = binding
        }
        table.recordUse(token, of: binding)
    }

    /// D12: records `node` as a mutation of each local at the root of `target`: of a local
    /// declared `var`, or of any local that `target` names whole (`x = e` of an uninitialised
    /// `let`) unless `onlyVar`. Assigning a member of a `let` (a reference) does not mutate it.
    func recordMutation(
        of target: ExprSyntax,
        node: Syntax,
        assignedValue: [ExprSyntax]? = nil,
        onlyVar: Bool = false
    ) {
        let wholeTargets = Set(LocalBindingSyntax.wholeTargets(of: target).map(\.id))
        for reference in LocalBindingSyntax.assignedRoots(of: target) {
            guard let binding = scopes.lookup(reference.baseName.text) else {
                continue
            }
            if table.bindings[binding].isVar || (!onlyVar && wholeTargets.contains(reference.id)) {
                let list = LocalBindingSyntax.enclosingStatementList(of: node)
                var mutation = LocalMutation(node: node, assignedValue: assignedValue)
                mutation.isUnconditional = list != nil && list == table.bindings[binding].declaringList
                table.recordMutation(mutation, of: binding)
            }
        }
    }
}

import SwiftSyntax
import TDReviewCore

/// D12: what each binding of a ``LocalBindingTable`` stands for.
///
/// The pairing definition (and, with literal values kept, the inline form) is:
/// - the initializer, or for an uninitialised binding its single later plain assignment
///   (`uninitialised` when there is not exactly one);
/// - `for-in( seq )` for a loop variable, with ` #index` for a destructured one;
/// - `init #index` for a destructured binding;
/// - for a pattern binding its source: `catch#k` for the error of the `k`-th catch clause, or
///   `case( value )` (`case( for-in( seq ) )` in a `for case` loop) followed by the pattern and the
///   binding's position in it (`#i`);
/// - for a closure parameter of a closure passed to a call, that call's canonical receiver, name
///   and other arguments: `for-in( seq )` for `seq.forEach` (so it equals a for-in variable over
///   `seq`), and `closure-param( receiver . name ( arguments ) )#index` otherwise (closure
///   arguments left out, so a different data source is a different referent);
///   `closure-param#depth.index` for any other closure;
/// - for a nested function `func` with its canonical signature and body (its parameters read
///   `fparam#depth.index` and its own name `fself#depth` there);
/// - for a nested function's parameter `fparam#depth.index`: its function's nesting depth among
///   the body's nested functions and its position, so a renamed parameter pairs by definition;
///
/// then each mutation (an assignment, an `inout` pass, a method call on a `var`) in source order,
/// after ``LocalBindingFact/mutationSeparator``, with the binding itself written `⟨self⟩`. A `var`
/// with no mutation reads exactly like a `let`. Only a pattern binding of unknown source has
/// neither.
extension LocalBindingTable {
    /// What a binding's value is made of: the initializer (or assigned value) elements, and the
    /// mutations after it.
    private struct Value {
        var expression: [ExprSyntax]?
        var mutations: [LocalMutation]
    }

    /// D12: every binding, in declaration order, with its kind, definition, inline form and
    /// mutations.
    func facts() -> [LocalBindingFact] {
        bindings.indices.map(fact).sorted { $0.id < $1.id }
    }

    /// D12: the literal operands of each binding initialised with a comparison and never
    /// mutated, by binding id.
    func comparisonExpectedOperands() -> [Int: [ExprSyntax]] {
        var result: [Int: [ExprSyntax]] = [:]
        for index in bindings.indices where bindings[index].tupleIndex.isEmpty {
            let value = value(of: index)
            if value.mutations.isEmpty, let expression = value.expression,
               let shape = ConditionAnalyzer.shape(ofElements: expression),
               ConditionAnalyzer.comparisonOperators.contains(shape.relation) {
                result[ids[index]] = shape.expected.flatMap(\.self)
            }
        }
        return result
    }

    /// D12: the initializer of each binding whose value is a single literal and that is never
    /// mutated, by binding id.
    func literalInitializers() -> [Int: [ExprSyntax]] {
        var result: [Int: [ExprSyntax]] = [:]
        for index in bindings.indices where bindings[index].tupleIndex.isEmpty {
            let value = value(of: index)
            if value.mutations.isEmpty, let expression = value.expression, Self.isLiteral(expression) {
                result[ids[index]] = expression
            }
        }
        return result
    }

    /// D12: ``valueLiteralNodes(of:)`` of each binding with value mutations, by binding id.
    func mutatedValueLiterals() -> [Int: [[ExprSyntax]?]] {
        var result: [Int: [[ExprSyntax]?]] = [:]
        for index in bindings.indices where !valueMutations(of: index).isEmpty {
            result[ids[index]] = valueLiteralNodes(of: index)
        }
        return result
    }

    // MARK: Private

    private static func isLiteral(_ expression: [ExprSyntax]) -> Bool {
        expression.count == 1 ? SyntaxQueries.isLiteral(expression[0]) : CanonicalText.isStringConcatenation(expression)
    }

    /// D12: the literal value of the binding at `index` after `m` of its value mutations, for each
    /// `m` from 0 through their count, or `nil` where it is not a single literal: for `m == 0` the
    /// initializer, then each mutation that is an unconditional plain assignment of a literal.
    /// Empty for a destructured binding.
    func valueLiteralNodes(of index: Int) -> [[ExprSyntax]?] {
        guard bindings[index].tupleIndex.isEmpty else {
            return []
        }
        let value = value(of: index)
        let initial = value.expression.flatMap { Self.isLiteral($0) ? $0 : nil }
        return [initial] + value.mutations.map { mutation in
            guard mutation.isUnconditional, let assigned = mutation.assignedValue, Self.isLiteral(assigned) else {
                return nil
            }
            return assigned
        }
    }

    /// D12: an uninitialised binding with exactly one plain assignment stands for that value.
    private func value(of index: Int) -> Value {
        let local = bindings[index]
        let mutations = valueMutations(of: index)
        switch local.source {
        case let .initializer(expression):
            return Value(expression: [expression], mutations: mutations)

        case .uninitialised:
            if mutations.isEmpty, let assigned = local.mutations.first?.assignedValue {
                return Value(expression: assigned, mutations: [])
            }
            return Value(expression: nil, mutations: mutations)

        default:
            return Value(expression: nil, mutations: mutations)
        }
    }

    private func fact(_ index: Int) -> LocalBindingFact {
        let local = bindings[index]
        let value = value(of: index)
        var fact = LocalBindingFact(
            id: ids[index],
            name: local.name,
            definition: nil,
            kind: Self.kind(of: local),
            isReassigned: !value.mutations.isEmpty
        )
        fact.mutations = value.mutations.map { mutation in
            CanonicalText.mutation(mutation.node, of: index, locals: self, abstractsLiterals: false)
        }
        guard let (definition, inlineForm) = forms(of: index, value: value, fact: &fact) else {
            return fact
        }
        let suffix = local.tupleIndex.isEmpty ? "" : " #" + local.tupleIndex.map(String.init).joined(separator: ".")
        let separator = LocalBindingFact.mutationSeparator
        let maskedMutations = value.mutations.map {
            separator + CanonicalText.mutation($0.node, of: index, locals: self, abstractsLiterals: true)
        }
        fact.definition = definition + suffix + maskedMutations.joined()
        fact.inlineForm = inlineForm + suffix + fact.mutations.map { separator + $0 }.joined()
        if !value.mutations.isEmpty {
            fact.valueLiterals = valueLiteralNodes(of: index).map { nodes in
                nodes.map { CanonicalText.expected($0, locals: self) }
            }
        }
        return fact
    }

    /// The definition and inline form of the binding at `index` before its tuple index and
    /// mutations; sets `fact`'s literal and comparison readings. `nil` for no definition.
    private func forms(of index: Int, value: Value, fact: inout LocalBindingFact) -> (String, String)? {
        let local = bindings[index]
        switch local.source {
        case let .closureParameter(closure, depth, position):
            return closureParameterForms(closure: closure, depth: depth, position: position)

        case let .pattern(origin):
            return origin.map(patternForms)

        case let .functionParameter(_, depth, position):
            let text = "fparam#\(depth).\(position)"
            return (text, text)

        case let .function(declaration):
            return (
                CanonicalText.function(declaration, locals: self, abstractsLiterals: true),
                CanonicalText.function(declaration, locals: self, abstractsLiterals: false)
            )

        case .shorthand:
            return (local.name, local.name)

        case .initializer, .uninitialised:
            return initializerForms(of: local, value: value, fact: &fact)

        case let .forIn(sequence):
            return (
                "for-in( \(CanonicalText.definition(sequence, locals: self)) )",
                "for-in( \(CanonicalText.inlineForm(sequence, locals: self)) )"
            )
        }
    }

    /// D12: the initializer (or single assigned value) of `local`, `uninitialised` without one; a
    /// single literal or a comparison never mutated is recorded on `fact`.
    private func initializerForms(
        of local: LocalBinding,
        value: Value,
        fact: inout LocalBindingFact
    ) -> (String, String) {
        guard let expression = value.expression else {
            return ("uninitialised", "uninitialised")
        }
        let definition = expression.map { CanonicalText.definition($0, locals: self) }.joined(separator: " ")
        var inlineForm = expression.map { CanonicalText.inlineForm($0, locals: self) }.joined(separator: " ")
        if local.tupleIndex.isEmpty, value.mutations.isEmpty {
            if Self.isLiteral(expression) {
                fact.isLiteral = true
                inlineForm = CanonicalText.expected(expression, locals: self)
            } else {
                fact.comparison = comparison(expression)
            }
        }
        return (definition, inlineForm)
    }

    /// D12: a closure parameter carries the call its closure is passed to.
    private func closureParameterForms(closure: SyntaxIdentifier, depth: Int, position: Int) -> (String, String) {
        guard let site = closureCallSites[closure] else {
            let text = "closure-param#\(depth).\(position)"
            return (text, text)
        }
        let positions = bindings.compactMap { binding -> Int? in
            guard case let .closureParameter(owner, _, index) = binding.source, owner == closure else {
                return nil
            }
            return index + 1
        }
        let isTuple = max(closureParameterCounts[closure] ?? 0, positions.max() ?? 0) > 1
        let receiver = site.receiver.map { receiver in
            (CanonicalText.definition(receiver, locals: self), CanonicalText.inlineForm(receiver, locals: self))
        }
        if site.name == "forEach", let receiver {
            let suffix = isTuple ? " #\(position)" : ""
            return ("for-in( \(receiver.0) )" + suffix, "for-in( \(receiver.1) )" + suffix)
        }
        let callee = { (text: String?) in text.map { "\($0) . \(site.name)" } ?? site.name }
        let arguments = { (inline: Bool) -> String in
            guard !site.arguments.isEmpty else {
                return ""
            }
            let texts = site.arguments.map { argument in
                let value = inline
                    ? CanonicalText.inlineForm(argument.expression, locals: self)
                    : CanonicalText.definition(argument.expression, locals: self)
                return argument.label.map { "\($0.text) : \(value)" } ?? value
            }
            return " ( \(texts.joined(separator: " , ")) )"
        }
        return (
            "closure-param( \(callee(receiver?.0))\(arguments(false)) )#\(position)",
            "closure-param( \(callee(receiver?.1))\(arguments(true)) )#\(position)"
        )
    }

    /// D12: a pattern binding stands for what its pattern matches and its position in it.
    private func patternForms(_ origin: LocalPatternOrigin) -> (String, String) {
        var forms: (String, String)
        switch origin.matched {
        case let .catchClause(index):
            forms = ("catch#\(index)", "catch#\(index)")

        case let .value(value):
            forms = (
                "case( \(CanonicalText.definition(value, locals: self)) )",
                "case( \(CanonicalText.inlineForm(value, locals: self)) )"
            )

        case let .loop(sequence):
            forms = (
                "case( for-in( \(CanonicalText.definition(sequence, locals: self)) ) )",
                "case( for-in( \(CanonicalText.inlineForm(sequence, locals: self)) ) )"
            )
        }
        if let pattern = origin.pattern {
            forms.0 += " \(CanonicalText.definition(pattern, locals: self)) #\(origin.position)"
            forms.1 += " \(CanonicalText.inlineForm(pattern, locals: self)) #\(origin.position)"
        }
        return forms
    }

    private static func kind(of local: LocalBinding) -> LocalBindingFact.Kind {
        switch local.source {
        case .initializer:
            local.tupleIndex.isEmpty ? .initializer : .destructured

        case .shorthand, .uninitialised:
            .initializer

        case .forIn:
            .forIn

        case .closureParameter:
            .closureParameter

        case .pattern, .functionParameter:
            .pattern

        case .function:
            .nestedFunction
        }
    }

    /// D12: `expression` (an initializer, or the elements of an uninitialised binding's single
    /// assignment) read like an assertion condition, when it is a comparison.
    private func comparison(_ expression: [ExprSyntax]) -> LocalBindingFact.Comparison? {
        guard let shape = ConditionAnalyzer.shape(ofElements: expression),
              ConditionAnalyzer.comparisonOperators.contains(shape.relation) else {
            return nil
        }
        return LocalBindingFact.Comparison(
            relation: shape.relation,
            subject: CanonicalText.subject(shape.subject, locals: self),
            expected: shape.expected.map { CanonicalText.expected($0, locals: self) }
        )
    }
}

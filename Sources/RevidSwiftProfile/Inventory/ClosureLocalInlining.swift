import SwiftSyntax

/// D12 (best effort): inside a canonical text, a closure whose body is `let` locals followed by
/// one expression (`{ x in let y = x * 2; return y > 0 }`) reads as that expression with the
/// locals inlined (`{ x in x * 2 > 0 }`), so extracting a local inside an assertion's closure is
/// no change; and a closure body that is a lone `return e` reads as `e`.
struct ClosureLocalInlining {
    /// Precedence of the infix operators an inlined value may need parentheses against.
    private static let precedence: [String: Int] = [
        "<<": 7, ">>": 7,
        "*": 6, "/": 6, "%": 6, "&": 6, "&*": 6,
        "+": 5, "-": 5, "|": 5, "^": 5, "&+": 5, "&-": 5,
        "..<": 4, "...": 4,
        "??": 3,
        "==": 2, "!=": 2, "<": 2, "<=": 2, ">": 2, ">=": 2, "===": 2, "!==": 2, "~=": 2,
        "&&": 1,
        "||": 0,
    ]

    /// Tokens left out: the inlined declarations (but their values) and the `return` keywords.
    private(set) var skipped: Set<SyntaxIdentifier> = []
    /// The first token of each inlined value → its last token and the value: left out where the
    /// declaration stands, written where the local is used.
    private(set) var valueSpans: [SyntaxIdentifier: (last: SyntaxIdentifier, value: SyntaxIdentifier)] = [:]
    /// Each inlined local (an index into ``LocalBindingTable``) → its initializer.
    private(set) var values: [Int: ExprSyntax] = [:]

    init() {
        // Nothing inlined.
    }

    /// The closures inside `node` (or `node` itself) whose locals are inlined.
    init(in node: some SyntaxProtocol, locals: LocalBindingTable) {
        var closures: [ClosureExprSyntax] = []
        if let closure = node.as(ClosureExprSyntax.self) {
            closures.append(closure)
        }
        closures += node.tokens(viewMode: .sourceAccurate).compactMap { token in
            guard token.tokenKind == .leftBrace else {
                return nil
            }
            return token.parent?.as(ClosureExprSyntax.self)
        }
        for closure in closures {
            plan(closure, locals: locals)
        }
    }

    /// The last token to leave out from `token` on while writing `node`: `token` itself for a
    /// left-out token, the end of an inlined value where its declaration stands (not when `node`
    /// is that value, written at a use); `nil` to write `token`.
    func skip(_ token: TokenSyntax, writing node: Syntax) -> SyntaxIdentifier? {
        if skipped.contains(token.id) {
            return token.id
        }
        if let span = valueSpans[token.id], span.value != node.id {
            return span.last
        }
        return nil
    }

    /// Whether `value`, inlined at the use `token`, needs parentheses to keep its meaning.
    static func needsParentheses(around value: ExprSyntax, at token: TokenSyntax) -> Bool {
        let isCompound = value.is(SequenceExprSyntax.self) || value.is(PrefixOperatorExprSyntax.self)
            || value.is(TernaryExprSyntax.self) || value.is(TryExprSyntax.self) || value.is(AwaitExprSyntax.self)
            || value.is(InfixOperatorExprSyntax.self) || value.is(AsExprSyntax.self) || value.is(IsExprSyntax.self)
        guard isCompound else {
            return false
        }
        guard let reference = token.parent?.as(DeclReferenceExprSyntax.self), let parent = reference.parent else {
            return true
        }
        if parent.is(ReturnStmtSyntax.self) || parent.is(CodeBlockItemSyntax.self) || parent.is(LabeledExprSyntax.self)
            || parent.is(ArrayElementSyntax.self) || parent.is(InitializerClauseSyntax.self) {
            return false
        }
        guard let list = parent.as(ExprListSyntax.self) else {
            return true
        }
        if value.is(PrefixOperatorExprSyntax.self) {
            return false
        }
        guard let inner = value.as(SequenceExprSyntax.self).flatMap({ lowestPrecedence(in: Array($0.elements)) }) else {
            return true
        }
        let elements = Array(list)
        guard let position = elements.firstIndex(where: { $0.id == reference.id }) else {
            return true
        }
        let neighbours = [position - 1, position + 1].filter(elements.indices.contains).map { elements[$0] }
        let outer = neighbours.map { neighbour -> Int in
            neighbour.as(BinaryOperatorExprSyntax.self).flatMap { precedence[$0.operator.text] } ?? Int.max
        }
        return outer.contains { $0 >= inner }
    }

    /// The lowest precedence among the infix operators of an unfolded sequence; `nil` when it
    /// holds anything else (a cast, a ternary, an assignment, an unknown operator).
    private static func lowestPrecedence(in elements: [ExprSyntax]) -> Int? {
        var lowest = Int.max
        for (offset, element) in elements.enumerated() where !offset.isMultiple(of: 2) {
            guard let text = element.as(BinaryOperatorExprSyntax.self)?.operator.text,
                  let value = precedence[text] else {
                return nil
            }
            lowest = min(lowest, value)
        }
        return lowest
    }

    private mutating func plan(_ closure: ClosureExprSyntax, locals: LocalBindingTable) {
        let items = Array(closure.statements)
        guard let last = items.last else {
            return
        }
        var inlined: [Int: ExprSyntax] = [:]
        for item in items.dropLast() {
            guard let (local, value) = Self.inlinableLocal(item, locals: locals) else {
                return
            }
            inlined[local] = value
        }
        if let returnStatement = last.item.as(ReturnStmtSyntax.self) {
            guard returnStatement.expression != nil else {
                return
            }
            skipped.insert(returnStatement.returnKeyword.id)
        } else if !last.item.is(ExprSyntax.self) {
            return
        }
        for item in items.dropLast() {
            skipped.formUnion(item.tokens(viewMode: .sourceAccurate).map(\.id))
        }
        for value in inlined.values {
            skipped.subtract(value.tokens(viewMode: .sourceAccurate).map(\.id))
            if let firstToken = value.firstToken(viewMode: .sourceAccurate),
               let lastToken = value.lastToken(viewMode: .sourceAccurate) {
                valueSpans[firstToken.id] = (lastToken.id, value.id)
            }
        }
        values.merge(inlined) { existing, _ in existing }
    }

    /// `let name = value` that is never mutated: the local's index and its value.
    private static func inlinableLocal(_ item: CodeBlockItemSyntax, locals: LocalBindingTable) -> (Int, ExprSyntax)? {
        guard let declaration = item.item.as(VariableDeclSyntax.self),
              declaration.bindingSpecifier.tokenKind == .keyword(.let),
              declaration.bindings.count == 1,
              let binding = declaration.bindings.first,
              binding.accessorBlock == nil,
              let value = binding.initializer?.value,
              let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier,
              let local = locals.declarations[name.id],
              locals.bindings[local].mutations.isEmpty else {
            return nil
        }
        return (local, value)
    }
}

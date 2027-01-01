import SwiftSyntax

/// Small syntactic questions shared by the inventory's extractors (SW-16, D12, D13).
enum SyntaxQueries {
    /// The name a call is made through: `f` in `f(x)`, `record` in `Issue.record(x)`,
    /// `XCTUnwrap` in `XCTUnwrap<Int>(x)`. `nil` for calls through other expressions.
    static func calledName(_ call: FunctionCallExprSyntax) -> String? {
        name(of: call.calledExpression)
    }

    /// The base name of a reference or member access expression.
    static func name(of expression: ExprSyntax) -> String? {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.text
        }
        if let member = expression.as(MemberAccessExprSyntax.self) {
            return member.declName.baseName.text
        }
        if let specialised = expression.as(GenericSpecializationExprSyntax.self) {
            return name(of: specialised.expression)
        }
        return nil
    }

    /// D12 literal operand: an integer, float, string, boolean, `nil` or regex literal, a
    /// prefix-minus numeric literal, an array or dictionary literal whose elements are all
    /// literals, an implicit member such as `.foo`, a member of a capitalised type such as
    /// `Status.ok`, or string literals joined by `+`.
    static func isLiteral(_ expression: ExprSyntax) -> Bool {
        let unwrapped = unwrapParentheses(expression)
        if isAtomicLiteral(unwrapped) || isMemberLiteral(unwrapped) {
            return true
        }
        if unwrapped.is(SequenceExprSyntax.self) {
            return CanonicalText.isStringConcatenation([unwrapped])
        }
        if let array = unwrapped.as(ArrayExprSyntax.self) {
            return array.elements.allSatisfy { isLiteral($0.expression) }
        }
        if let dictionary = unwrapped.as(DictionaryExprSyntax.self) {
            guard case let .elements(elements) = dictionary.content else {
                return true
            }
            return elements.allSatisfy { isLiteral($0.key) && isLiteral($0.value) }
        }
        return false
    }

    /// D13: the literal tokens that count as input literals: integer, float, string,
    /// boolean, `nil` and regex literals, and a prefix-minus numeric literal.
    static func isAtomicLiteral(_ expression: ExprSyntax) -> Bool {
        if expression.is(IntegerLiteralExprSyntax.self)
            || expression.is(FloatLiteralExprSyntax.self)
            || expression.is(StringLiteralExprSyntax.self)
            || expression.is(BooleanLiteralExprSyntax.self)
            || expression.is(NilLiteralExprSyntax.self)
            || expression.is(RegexLiteralExprSyntax.self) {
            return true
        }
        return isNegativeNumber(expression)
    }

    /// D12, D13: `.foo`, or `Type.member` whose base is a type-like name (capitalised, possibly
    /// qualified: `Status.ok`, `Module.Status.ok`). Not a call's callee: `.make(1)` and
    /// `Issue.record(x)` are calls.
    static func isMemberLiteral(_ expression: ExprSyntax) -> Bool {
        guard let member = expression.as(MemberAccessExprSyntax.self) else {
            return false
        }
        if let call = member.parent?.as(FunctionCallExprSyntax.self), call.calledExpression.id == member.id {
            return false
        }
        guard let base = member.base else {
            return true
        }
        return isTypeLike(base)
    }

    /// `Status`, `Module.Status`: references whose every component starts with an uppercase letter.
    private static func isTypeLike(_ expression: ExprSyntax) -> Bool {
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return reference.baseName.text.first?.isUppercase == true
        }
        if let member = expression.as(MemberAccessExprSyntax.self), let base = member.base {
            return member.declName.baseName.text.first?.isUppercase == true && isTypeLike(base)
        }
        return false
    }

    /// `-1` or `-0.5`.
    static func isNegativeNumber(_ expression: ExprSyntax) -> Bool {
        guard let prefix = expression.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" else {
            return false
        }
        return prefix.expression.is(IntegerLiteralExprSyntax.self) || prefix.expression.is(FloatLiteralExprSyntax.self)
    }

    /// `(x)` → `x`, repeatedly. Tuples with labels or several elements are left alone.
    static func unwrapParentheses(_ expression: ExprSyntax) -> ExprSyntax {
        var current = expression
        while let tuple = current.as(TupleExprSyntax.self),
              tuple.elements.count == 1,
              let only = tuple.elements.first,
              only.label == nil {
            current = only.expression
        }
        return current
    }

    /// The value of an integer literal, accepting `_` separators and `0x`/`0o`/`0b` prefixes.
    static func integerValue(_ expression: ExprSyntax) -> Int? {
        guard let literal = expression.as(IntegerLiteralExprSyntax.self) else {
            return nil
        }
        let digits = literal.literal.text.replacing("_", with: "")
        let radixes: [(prefix: String, radix: Int)] = [("0x", 16), ("0o", 8), ("0b", 2)]
        for (prefix, radix) in radixes where digits.hasPrefix(prefix) {
            return Int(digits.dropFirst(prefix.count), radix: radix)
        }
        return Int(digits)
    }

    /// Whether `node` has an ancestor (below `root`) that satisfies `predicate`, given the
    /// ancestor and the child of it that leads to `node`.
    static func hasAncestor(
        of node: some SyntaxProtocol,
        below root: some SyntaxProtocol,
        where predicate: (_ ancestor: Syntax, _ child: Syntax) -> Bool
    ) -> Bool {
        var child = Syntax(node)
        while child.id != root.id, let parent = child.parent {
            if predicate(parent, child) {
                return true
            }
            child = parent
        }
        return false
    }

    /// Whether `node` sits inside a closure or a nested function below `root`.
    static func isInsideClosureOrFunction(_ node: some SyntaxProtocol, below root: some SyntaxProtocol) -> Bool {
        hasAncestor(of: node, below: root) { ancestor, _ in
            ancestor.is(ClosureExprSyntax.self)
                || ancestor.is(FunctionDeclSyntax.self)
                || ancestor.is(AccessorDeclSyntax.self)
                || ancestor.is(InitializerDeclSyntax.self)
        }
    }

    /// Whether any node under `root` (not crossing into subtrees `skip` rejects) satisfies `predicate`.
    static func contains(
        in root: some SyntaxProtocol,
        skipping skip: @escaping (Syntax) -> Bool = { _ in false },
        where predicate: @escaping (Syntax) -> Bool
    ) -> Bool {
        let finder = PredicateFinder(skip: skip, predicate: predicate)
        finder.walk(root)
        return finder.found
    }

    /// An unlabelled `break` whose nearest breakable statement is a `switch` (or an inner loop)
    /// does not leave this loop.
    static func breaksOutOfSwitch(_ node: BreakStmtSyntax, below loopBody: CodeBlockSyntax) -> Bool {
        hasAncestor(of: node, below: loopBody) { ancestor, _ in
            ancestor.is(SwitchExprSyntax.self)
                || ancestor.is(ForStmtSyntax.self)
                || ancestor.is(WhileStmtSyntax.self)
                || ancestor.is(RepeatStmtSyntax.self)
        }
    }
}

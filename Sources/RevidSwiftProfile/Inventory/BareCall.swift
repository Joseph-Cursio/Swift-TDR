import SwiftSyntax

/// E106 (#48): a call by a name alone, as far as its text tells which of the functions of that name it may be of
/// (``MemberSignature/accepts(_:)``).
struct BareCall: Hashable {
    var arguments: CallLabelMatcher.Arguments
    /// An `await` covers it, or an `async let`. It may be there for another call, or for an argument.
    var isAwaited: Bool

    init(_ call: FunctionCallExprSyntax) {
        arguments = CallLabelMatcher.Arguments(call)
        isAwaited = Self.isAwaited(call)
    }

    private static func isAwaited(_ call: FunctionCallExprSyntax) -> Bool {
        var node = Syntax(call)
        while let parent = node.parent {
            if parent.is(AwaitExprSyntax.self) { return true }
            // `await total() == limit()`: in an unfolded sequence the `await` is on the first operand alone.
            if let operands = parent.as(ExprListSyntax.self), operands.contains(where: awaits) { return true }
            if let variable = parent.as(VariableDeclSyntax.self) {
                return variable.modifiers.contains { $0.name.tokenKind == .keyword(.async) }
            }
            if parent.is(CodeBlockItemSyntax.self) || parent.is(ClosureExprSyntax.self) { return false }
            node = parent
        }
        return false
    }

    private static func awaits(_ operand: ExprSyntax) -> Bool {
        operand.is(AwaitExprSyntax.self) || operand.as(TryExprSyntax.self)?.expression.is(AwaitExprSyntax.self) == true
    }
}

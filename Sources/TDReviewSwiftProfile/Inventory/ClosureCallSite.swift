import SwiftSyntax

/// D12: the call a closure is passed to. A parameter of that closure stands for what the call
/// hands it, so the call's receiver, name and other arguments are its referent: a different or
/// narrowed collection, or a different argument, is a different referent.
struct ClosureCallSite {
    /// `items` in `items.forEach { … }`; `nil` for a bare callee (`run(items) { … }`).
    var receiver: ExprSyntax?
    /// The called name: `forEach`, `process`, `run`.
    var name: String
    /// The call's arguments other than closures, in source order.
    var arguments: [LabeledExprSyntax]
}

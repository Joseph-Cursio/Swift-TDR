import SwiftSyntax

/// D12: one mutation of a local: an assignment to it; or, when it is declared `var`, an
/// assignment to a member or element of it, a call passing it `inout`, or a method call on it.
struct LocalMutation {
    /// The node whose canonical text is the mutation: the assignment, or the call.
    var node: Syntax
    /// For a plain `x = e` of the whole binding, the elements of `e`: an uninitialised binding
    /// with exactly one such assignment stands for it (D12).
    var assignedValue: [ExprSyntax]?
    /// The mutation is a statement of the statement list that declares the binding, not inside a
    /// branch, loop, closure or `#if` clause there: a literal it assigns is the binding's value
    /// from then on (D12 promotion of a `var`).
    var isUnconditional = false
}

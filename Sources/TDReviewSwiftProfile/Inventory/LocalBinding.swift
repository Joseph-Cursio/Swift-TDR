import SwiftSyntax

/// D12: one local binding of a test body and what it stands for (``LocalBindingTable``).
struct LocalBinding {
    /// Where the binding's value comes from.
    enum Source {
        /// `let x = e`, `if let x = e`, `guard let x = e`, `[x = e]` in a capture list.
        case initializer(ExprSyntax)
        /// `if let x` where no local `x` is in scope: it stands for the non-local `x`.
        case shorthand
        /// `let x: Int` with no initializer: it stands for its single later assignment.
        case uninitialised
        /// `for x in seq`: the loop variable reads `for-in(seq)`.
        case forIn(ExprSyntax)
        /// A closure parameter: the closure, its nesting depth in the body (1 for an outermost
        /// closure) and the parameter's position.
        case closureParameter(closure: SyntaxIdentifier, depth: Int, index: Int)
        /// A pattern binding (a `catch` binding, a `case let` pattern): it stands for its source
        /// (``LocalPatternOrigin``); `nil` when that is unknown, and it then compares by a marked
        /// spelling.
        case pattern(LocalPatternOrigin?)
        /// A nested function's parameter: the function, its nesting depth among the nested
        /// functions of the body (1 for an outermost one) and the parameter's position. Like a
        /// closure parameter it is identified by depth and position, so renaming it is no change;
        /// inside the function's own definition a use reads as its position (``LocalBindingTable``).
        case functionParameter(function: SyntaxIdentifier, depth: Int, index: Int)
        /// `func name(…) { … }` declared in the body: its definition is its canonical signature
        /// and body.
        case function(FunctionDeclSyntax)
    }

    var name: String
    /// The declaring identifier's position; orders the bindings (``LocalBindingFact/id``).
    var position: AbsolutePosition
    var source: Source
    /// For a destructured binding (`let (a, b) = e`), the element path: `init #index`.
    var tupleIndex: [Int] = []
    /// Declared `var`: a method call on it is a mutation (D12).
    var isVar = false
    /// D12: the binding's mutations in source order; after resolution, only those before its
    /// last use (``LocalBindingTable``).
    var mutations: [LocalMutation] = []
    /// The statement list the binding is declared in.
    var declaringList: SyntaxIdentifier?
}

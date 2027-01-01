import SwiftSyntax

/// E106: the folded helpers of a composite body (``AssertionHelperFolding``) as
/// ``BodyFactsExtractor`` reads them: their declarations, which add no condition depth, and the
/// returns of their own bodies, which are early exits when they precede the helper's last
/// assertion, as they would be inlined.
struct FoldedHelperExits {
    private let labels: [BindingLabel]
    private let body: CodeBlockSyntax
    /// Each folded helper's declaration, by the index of its label.
    private let functions: [SyntaxIdentifier: Int]
    /// The returns of each folded helper's own body, by the index of its label.
    private var returns: [Int: [AbsolutePosition]] = [:]

    init(body: CodeBlockSyntax, labels: [BindingLabel]) {
        self.body = body
        self.labels = labels
        var found: [SyntaxIdentifier: Int] = [:]
        for item in body.statements {
            if let function = item.item.as(FunctionDeclSyntax.self),
               let index = labels.firstIndex(where: { $0.range.contains(item.position) }) {
                found[function.id] = index
            }
        }
        self.functions = found
    }

    /// The folded helpers' declarations, for ``AssertionContext/conditionDepth(_:in:transparent:)``.
    var declarations: Set<SyntaxIdentifier> {
        Set(functions.keys)
    }

    /// Records `node` when a folded helper's own body holds it (not a closure, nested function,
    /// accessor or initializer inside it).
    mutating func record(_ node: ReturnStmtSyntax) {
        var current = node.parent
        while let ancestor = current, ancestor.id != body.id {
            if ancestor.is(FunctionDeclSyntax.self) {
                if let index = functions[ancestor.id] {
                    returns[index, default: []].append(node.position)
                }
                return
            }
            if ancestor.is(ClosureExprSyntax.self) || ancestor.is(AccessorDeclSyntax.self)
                || ancestor.is(InitializerDeclSyntax.self) {
                return
            }
            current = ancestor.parent
        }
    }

    /// The early exits: each helper's returns before its last assertion (`assertions`, the
    /// positions of every assertion in the composite).
    func earlyExits(assertions: [AbsolutePosition]) -> Int {
        returns.reduce(0) { count, entry in
            let range = labels[entry.key].range
            guard let last = assertions.last(where: { range.contains($0) }) else {
                return count
            }
            return count + entry.value.count { $0 < last }
        }
    }
}

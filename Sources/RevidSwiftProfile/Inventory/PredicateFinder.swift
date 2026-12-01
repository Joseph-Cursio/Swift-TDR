import SwiftSyntax

/// Finds whether any node in a subtree satisfies a predicate; backs
/// ``SyntaxQueries/contains(in:skipping:where:)``. The walk root itself is never skipped.
final class PredicateFinder: SyntaxAnyVisitor {
    private let skip: (Syntax) -> Bool
    private let predicate: (Syntax) -> Bool
    private var root: SyntaxIdentifier?
    private(set) var found = false

    init(skip: @escaping (Syntax) -> Bool, predicate: @escaping (Syntax) -> Bool) {
        self.skip = skip
        self.predicate = predicate
        super.init(viewMode: .sourceAccurate)
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        if found {
            return .skipChildren
        }
        if root == nil {
            root = node.id
        } else if skip(node) {
            return .skipChildren
        }
        if predicate(node) {
            found = true
            return .skipChildren
        }
        return .visitChildren
    }
}

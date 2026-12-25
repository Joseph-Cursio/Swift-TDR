import SwiftSyntax

/// D21: the modules a file imports, `#if` clauses included.
enum ImportedModules {
    static func names(in tree: SourceFileSyntax) -> Set<String> {
        names(in: tree.statements)
    }

    private static func names(in statements: CodeBlockItemListSyntax) -> Set<String> {
        var found: Set<String> = []
        for statement in statements {
            if let node = statement.item.as(ImportDeclSyntax.self), let module = node.path.first {
                found.insert(module.name.text)
            } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                for case .statements(let inner) in block.clauses.compactMap(\.elements) {
                    found.formUnion(names(in: inner))
                }
            }
        }
        return found
    }
}

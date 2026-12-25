import SwiftSyntax

/// D21: the modules a file imports, `#if` clauses included, and whether every import of each is `@testable`.
enum ImportedModules {
    static func names(in tree: SourceFileSyntax) -> [String: Bool] {
        names(in: tree.statements)
    }

    private static func names(in statements: CodeBlockItemListSyntax) -> [String: Bool] {
        var found: [String: Bool] = [:]
        for statement in statements {
            if let node = statement.item.as(ImportDeclSyntax.self), let module = node.path.first {
                let isTestable = TestSyntax.attribute(named: ["testable"], in: node.attributes) != nil
                found[module.name.text] = isTestable && found[module.name.text] != false
            } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                for case .statements(let inner) in block.clauses.compactMap(\.elements) {
                    found.merge(names(in: inner)) { $0 && $1 }
                }
            }
        }
        return found
    }
}

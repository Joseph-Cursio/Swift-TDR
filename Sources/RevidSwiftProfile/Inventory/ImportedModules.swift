import SwiftSyntax

/// D21: the modules a file imports, `#if` clauses included.
struct ImportedModules {
    /// Each module, and whether every import of it is `@testable`.
    private(set) var isTestable: [String: Bool] = [:]
    /// The modules and the declarations of the scoped imports: `import class Support.Fixture`.
    private(set) var scopedModules: Set<String> = []
    private(set) var scopedNames: Set<String> = []

    /// Without a file, none.
    init(of tree: SourceFileSyntax? = nil) {
        if let tree { read(tree.statements) }
    }

    private mutating func read(_ statements: CodeBlockItemListSyntax) {
        for statement in statements {
            if let node = statement.item.as(ImportDeclSyntax.self), let module = node.path.first?.name.text {
                let attribute = TestSyntax.attribute(named: ["testable"], in: node.attributes)
                isTestable[module] = attribute != nil && isTestable[module] != false
                if node.importKindSpecifier != nil, let name = node.path.last?.name.text {
                    scopedModules.insert(module)
                    scopedNames.insert(name)
                }
            } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                for case .statements(let inner) in block.clauses.compactMap(\.elements) {
                    read(inner)
                }
            }
        }
    }
}

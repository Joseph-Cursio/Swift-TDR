import SwiftSyntax

/// D21, SW-10: the modules a file imports, `#if` clauses included.
struct ImportedModules {
    /// Each module, and whether every import of it is `@testable`.
    private(set) var isTestable: [String: Bool] = [:]
    /// Each module imported as a whole, and whether an import of it is `@testable`: what the file may see of it.
    private(set) var whole: [String: Bool] = [:]
    /// The modules and the declarations of the scoped imports: `import class Support.Fixture`.
    private(set) var scopedModules: Set<String> = []
    private(set) var scopedNames: Set<String> = []
    /// Each import as written, with the `#if` conditions around it.
    private(set) var texts: [String] = []

    /// Without a file, none.
    init(of tree: SourceFileSyntax? = nil) {
        if let tree { read(tree.statements, conditions: "") }
    }

    private mutating func read(_ statements: CodeBlockItemListSyntax, conditions: String) {
        for statement in statements {
            if let node = statement.item.as(ImportDeclSyntax.self), let module = node.path.first?.name.text {
                texts.append(conditions + BodyHasher.normalisedText(node))
                let isTestableImport = TestSyntax.attribute(named: ["testable"], in: node.attributes) != nil
                isTestable[module] = isTestableImport && isTestable[module] != false
                if node.importKindSpecifier == nil {
                    whole[module] = isTestableImport || whole[module] == true
                } else if let name = node.path.last?.name.text {
                    scopedModules.insert(module)
                    scopedNames.insert(name)
                }
            } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                // A clause is compiled only if none before it is.
                var around = conditions
                for clause in block.clauses {
                    around += [clause.poundKeyword.text, clause.condition?.trimmedDescription ?? "", ""]
                        .joined(separator: " ")
                    if case .statements(let inner)? = clause.elements {
                        read(inner, conditions: around)
                    }
                }
            }
        }
    }
}

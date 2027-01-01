import SwiftSyntax
import TDReviewCore

/// D21, SW-10: the modules a file imports, `#if` clauses included.
struct ImportedModules {
    /// Each module, and whether every import of it is `@testable`.
    private(set) var isTestable: [String: Bool] = [:]
    /// Each module imported as a whole, and whether an import of it is `@testable`: what the file may see of it.
    private(set) var whole: [String: Bool] = [:]
    /// The modules and the declarations of the scoped imports: `import class Support.Fixture`.
    private(set) var scopedModules: Set<String> = []
    private(set) var scopedNames: Set<String> = []
    /// Each import, in the order of the file.
    private(set) var all: [FileImport] = []

    /// Without a file, none.
    init(of tree: SourceFileSyntax? = nil) {
        if let tree { read(tree.statements, conditions: "") }
    }

    private mutating func read(_ statements: CodeBlockItemListSyntax, conditions: String) {
        for statement in statements {
            if let node = statement.item.as(ImportDeclSyntax.self), let module = node.path.first?.name.text {
                var imported = FileImport(
                    text: conditions + BodyHasher.normalisedText(node),
                    module: module,
                    // The module that isn't there can't be imported otherwise either.
                    conditions: conditions == "#if canImport ( \(module) ) " ? "" : conditions,
                    member: node.path.dropFirst().map(\.name.text).joined(separator: "."),
                    isScoped: node.importKindSpecifier != nil
                )
                imported.isExported = TestSyntax.attribute(named: ["_exported"], in: node.attributes) != nil
                imported.isTestFramework = ["Testing", "XCTest"].contains(module)
                all.append(imported)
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
                    let condition = clause.condition.map { BodyHasher.normalisedText($0) } ?? ""
                    around += [clause.poundKeyword.text, condition, ""]
                        .joined(separator: " ")
                    if case .statements(let inner)? = clause.elements {
                        read(inner, conditions: around)
                    }
                }
            }
        }
    }
}

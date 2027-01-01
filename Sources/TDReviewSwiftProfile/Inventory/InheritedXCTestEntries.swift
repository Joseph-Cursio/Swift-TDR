import SwiftSyntax
import TDReviewCore

/// SW-7, D21: inherited `test*` methods give one identity per subclass that inherits them,
/// with the subclass's suite path and the declaring ancestor's body. D4: the identity's `#if`
/// placement is the method's plus the concrete subclass's and every intermediate class's, so
/// wrapping the subclass in `#if false` silences its inherited tests too. A subclass that
/// declares a method of the same name (an override) uses its own body, already inventoried
/// by the declaration visitor.
enum InheritedXCTestEntries {
    /// The inherited entries of every XCTest class in `index`, by class path, then by
    /// ancestor (nearest first), then in declaration order; each with the declaring method,
    /// whose references give the context hash (SW-14).
    static func entries(
        module: String,
        index: ModuleTypeIndex,
        records: [XCTestMethodRecord]
    ) -> [(entry: InventoryEntry, function: FunctionDeclSyntax)] {
        let byClass = Dictionary(grouping: records, by: \.classPath)
        var entries: [(entry: InventoryEntry, function: FunctionDeclSyntax)] = []
        for classPath in index.xctestClasses.sorted() {
            let path = classPath.split(separator: ".").map(String.init)
            var declared = Set((byClass[classPath] ?? []).map(\.name))
            for ancestor in index.ancestors(of: classPath) {
                let inherited = byClass[ancestor] ?? []
                for record in inherited where !declared.contains(record.name) {
                    let clauses = index.inheritedClauses(
                        method: ModuleTypeIndex.Placement(file: record.file, clauses: record.enclosingClauses),
                        subclass: classPath,
                        declaringAncestor: ancestor
                    )
                    entries.append((
                        entry(for: record, module: module, classPath: path, clauses: clauses, index: index),
                        record.function
                    ))
                }
                declared.formUnion(inherited.map(\.name))
            }
        }
        return entries
    }

    private static func entry(
        for record: XCTestMethodRecord,
        module: String,
        classPath: [String],
        clauses: [EnclosingIfClause],
        index: ModuleTypeIndex
    ) -> InventoryEntry {
        let context = TestDeclarationContext(
            key: TestKey(module: module, suitePath: classPath, name: record.name),
            file: record.file,
            span: record.span,
            framework: "xctest",
            suiteSilence: index.suiteSilence(for: classPath),
            setUpMarkers: index.setUpMarkers(for: classPath),
            enclosingClauses: clauses,
            isConfigDependentByPlacement: !clauses.isEmpty
                || record.hasLexicalAvailability
                || index.hasAvailability(classPath)
        )
        return TestEntryFactory.entry(for: record.function, body: record.body, attribute: nil, context: context)
    }
}

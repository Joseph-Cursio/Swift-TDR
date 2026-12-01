import RevidCore
import SwiftParser
import SwiftSyntax

/// §11.1 `changed_symbols`, E44: the line spans of a Swift file's named declarations (func,
/// init named by its type, subscript, var/let with their accessors, enum case, typealias,
/// types, extension members with the extended type as container, operators), read with
/// SwiftSyntax and never compiled (NFR-8).
struct SwiftDeclarationIndex: Hashable, Sendable {
    /// In source order.
    var declarations: [SwiftDeclaration]

    init(declarations: [SwiftDeclaration]) {
        self.declarations = declarations
    }

    init(source: String) {
        let tree = Parser.parse(source: source)
        let visitor = SwiftDeclarationVisitor(converter: SourceLocationConverter(fileName: "", tree: tree))
        visitor.walk(tree)
        declarations = visitor.declarations
    }

    /// E44: the innermost declarations whose span holds `line`. A line between members is
    /// held by the type alone; a file-scope line by nothing. Siblings sharing the line (`case a,
    /// b`) are all returned.
    func innermost(containing line: Int) -> [SwiftDeclaration] {
        innermost { $0.span.start <= line && line <= $0.span.end }
    }

    /// E44: the innermost declarations around an insertion between lines `point` and
    /// `point + 1`: those whose span holds both lines. An insertion after a member's last line
    /// is held by the enclosing type, at the top of the file by nothing.
    func innermost(aroundInsertionAfter point: Int) -> [SwiftDeclaration] {
        innermost { $0.span.start <= point && point + 1 <= $0.span.end }
    }

    private func innermost(where holds: (SwiftDeclaration) -> Bool) -> [SwiftDeclaration] {
        let holding = declarations.filter(holds)
        guard let depth = holding.map(\.depth).max() else {
            return []
        }
        return holding.filter { $0.depth == depth }
    }
}

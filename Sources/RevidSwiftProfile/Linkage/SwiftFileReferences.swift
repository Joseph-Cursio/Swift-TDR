import RevidCore
import SwiftParser
import SwiftSyntax

/// WL-1, E45: every name a Swift test or test-support file references, by line, with each
/// declaration's own locals left out (``SwiftNameVisitor``). A test version's names are then the
/// names on the lines of its body, its context and its helpers.
///
/// Locals are resolved per unit: each member or file-scope declaration that is not a type, each
/// file-scope statement, and each type's header (attributes, inheritance) on its own. An
/// initializer's or subscript's parameters and the implicit `newValue` / `oldValue` are
/// excluded by name.
struct SwiftFileReferences: Hashable, Sendable {
    private static let implicitNames: Set<String> = ["newValue", "oldValue"]

    /// Line → the names referenced on it.
    private(set) var references: [Int: Set<String>] = [:]

    init(source: String) {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        for item in tree.statements {
            collect(item.item, converter: converter)
        }
    }

    /// The names referenced on the lines of `spans`.
    func names(in spans: [LineSpan]) -> Set<String> {
        var names: Set<String> = []
        for span in spans {
            for line in span.start...span.end {
                names.formUnion(references[line] ?? [])
            }
        }
        return names
    }

    private mutating func collect(_ item: CodeBlockItemSyntax.Item, converter: SourceLocationConverter) {
        if let decl = item.as(DeclSyntax.self) {
            collect(decl, converter: converter)
        } else {
            unit(Syntax(item), converter: converter, resolvingLocals: true)
        }
    }

    private mutating func collect(_ decl: DeclSyntax, converter: SourceLocationConverter) {
        if let group = decl.asProtocol(DeclGroupSyntax.self) {
            for child in decl.children(viewMode: .sourceAccurate) where !child.is(MemberBlockSyntax.self) {
                unit(child, converter: converter, resolvingLocals: false)
            }
            for member in group.memberBlock.members {
                collect(member.decl, converter: converter)
            }
        } else if let ifConfig = decl.as(IfConfigDeclSyntax.self) {
            for clause in ifConfig.clauses {
                collect(clause, converter: converter)
            }
        } else {
            unit(Syntax(decl), converter: converter, resolvingLocals: true)
        }
    }

    /// The members or statements of one `#if` clause, each a unit of its own.
    private mutating func collect(_ clause: IfConfigClauseSyntax, converter: SourceLocationConverter) {
        switch clause.elements {
        case .decls(let members):
            for member in members {
                collect(member.decl, converter: converter)
            }

        case .statements(let items):
            for item in items {
                collect(item.item, converter: converter)
            }

        case .some(let other):
            unit(Syntax(other), converter: converter, resolvingLocals: true)

        case nil:
            break
        }
    }

    private mutating func unit(_ node: Syntax, converter: SourceLocationConverter, resolvingLocals: Bool) {
        var excluded = Self.implicitNames
        if let initializer = node.as(InitializerDeclSyntax.self) {
            excluded.formUnion(initializer.signature.parameterClause.parameters.map { Self.localName(of: $0) })
        } else if let subscriptDecl = node.as(SubscriptDeclSyntax.self) {
            excluded.formUnion(subscriptDecl.parameterClause.parameters.map { Self.localName(of: $0) })
        }
        let visitor = SwiftNameVisitor(
            converter: converter,
            locals: resolvingLocals ? LocalBindingTable.resolve(in: node) : nil,
            excluded: excluded
        )
        visitor.walk(node)
        references.merge(visitor.references) { $0.union($1) }
    }

    private static func localName(of parameter: FunctionParameterSyntax) -> String {
        SwiftDeclarationVisitor.plain(parameter.secondName ?? parameter.firstName)
    }
}

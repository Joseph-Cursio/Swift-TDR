import SwiftParser
import SwiftSyntax
import TDReviewCore

/// WL-1, E45: every name a Swift test or test-support file references, by line, with each
/// declaration's own locals left out (``SwiftNameVisitor``). A test version's names are then the
/// names on the lines of its body, its context and its helpers.
///
/// Locals are resolved per unit: each member or file-scope declaration that is not a type, each
/// file-scope statement, and each type's header (attributes, inheritance) on its own. An
/// initializer's or subscript's parameters and the implicit `newValue` / `oldValue` are
/// excluded by name.
///
/// E123: it also has the file's calls that may be of a test, by line, and what its types declare.
struct SwiftFileReferences: Hashable, Sendable {
    private static let implicitNames: Set<String> = ["newValue", "oldValue"]

    /// The functions of the file and of its types, in source order.
    private(set) var functions: [SwiftFunctionPlace] = []
    /// What else the file and its types declare: properties, enum cases and types.
    private(set) var otherMembers: [SwiftOtherMember] = []
    /// What the file references, but for the attributes of `functions`.
    private var code = SwiftLineReferences()
    /// What those attributes reference: a call of the function doesn't evaluate them.
    private var attributes = SwiftLineReferences()

    init(source: String) {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        for item in tree.statements {
            collect(item.item, in: SwiftLexicalScope(), converter: converter)
        }
    }

    /// The names on the lines of `spans`.
    func names(in spans: [LineSpan]) -> Set<String> {
        spans.reduce(into: []) { $0.formUnion(names(in: $1)) }
    }

    /// The names on the lines of `span`, without those of a function's attributes when it `isCalled` (E123).
    func names(in span: LineSpan, isCalled: Bool = false) -> Set<String> {
        code.names(in: span).union(isCalled ? [] : attributes.names(in: span))
    }

    /// E123: the calls on the lines of `span` that may be of a test, without those in attributes when it `isCalled`.
    func calls(in span: LineSpan, isCalled: Bool = false) -> Set<SwiftCallSite> {
        code.calls(in: span).union(isCalled ? [] : attributes.calls(in: span))
    }

    /// E123: whether the file calls something by one of `names`.
    func calls(anyOf names: Set<String>) -> Bool {
        code.calls(anyOf: names) || attributes.calls(anyOf: names)
    }

    // MARK: Units

    private mutating func collect(
        _ item: CodeBlockItemSyntax.Item, in scope: SwiftLexicalScope, converter: SourceLocationConverter
    ) {
        if case .decl(let decl) = item {
            collect(decl, in: scope, converter: converter)
        } else {
            unit(Syntax(item), in: scope, converter: converter, resolvingLocals: true)
        }
    }

    private mutating func collect(
        _ decl: DeclSyntax, in scope: SwiftLexicalScope, converter: SourceLocationConverter
    ) {
        if let modifiers = decl.asProtocol(WithModifiersSyntax.self)?.modifiers {
            let isFilePrivate = scope.isFilePrivate(modifiers)
            otherMembers += Self.otherNames(of: decl).map { name in
                SwiftOtherMember(name: name, scope: scope, isFilePrivate: isFilePrivate)
            }
        }
        if let group = decl.asProtocol(DeclGroupSyntax.self) {
            for child in decl.children(viewMode: .sourceAccurate) where !child.is(MemberBlockSyntax.self) {
                unit(child, in: scope, converter: converter, resolvingLocals: false)
            }
            let inner = scope.entering(
                Self.path(of: decl),
                isPrivateExtension: decl.is(ExtensionDeclSyntax.self) && TestSyntax.isFilePrivate(group.modifiers)
            )
            for member in group.memberBlock.members {
                collect(member.decl, in: inner, converter: converter)
            }
        } else if let ifConfig = decl.as(IfConfigDeclSyntax.self) {
            for clause in ifConfig.clauses {
                collect(clause, in: scope, converter: converter)
            }
        } else {
            if let function = decl.as(FunctionDeclSyntax.self) {
                functions.append(SwiftFunctionPlace(function, in: scope, converter: converter))
            }
            unit(Syntax(decl), in: scope, converter: converter, resolvingLocals: true)
        }
    }

    /// The members or statements of one `#if` clause, each a unit of its own.
    private mutating func collect(
        _ clause: IfConfigClauseSyntax, in scope: SwiftLexicalScope, converter: SourceLocationConverter
    ) {
        switch clause.elements {
        case .decls(let members):
            for member in members {
                collect(member.decl, in: scope, converter: converter)
            }

        case .statements(let items):
            for item in items {
                collect(item.item, in: scope, converter: converter)
            }

        case .some(let other):
            unit(Syntax(other), in: scope, converter: converter, resolvingLocals: true)

        case nil:
            break
        }
    }

    private mutating func unit(
        _ node: Syntax, in scope: SwiftLexicalScope, converter: SourceLocationConverter, resolvingLocals: Bool
    ) {
        var excluded = Self.implicitNames
        if let initializer = node.as(InitializerDeclSyntax.self) {
            excluded.formUnion(initializer.signature.parameterClause.parameters.map { Self.localName(of: $0) })
        } else if let subscriptDecl = node.as(SubscriptDeclSyntax.self) {
            excluded.formUnion(subscriptDecl.parameterClause.parameters.map { Self.localName(of: $0) })
        }
        let locals = resolvingLocals ? LocalBindingTable.resolve(in: node) : nil
        let own = node.as(FunctionDeclSyntax.self)?.attributes
        for part in [node, own.map { Syntax($0) }].compactMap(\.self) {
            let visitor = SwiftNameVisitor(
                converter: converter,
                locals: locals,
                excluded: excluded,
                place: SwiftNameVisitor.Place(scope: scope, unit: node.id, leftOut: part == node ? own?.id : nil)
            )
            visitor.walk(part)
            if part == node {
                code.merge(visitor.found)
            } else {
                attributes.merge(visitor.found)
            }
        }
    }

    // MARK: Names

    /// The name of a type, or the path an extension extends, as ``ModuleTypeIndexer`` spells them.
    private static func path(of decl: DeclSyntax) -> [String] {
        if let extended = decl.as(ExtensionDeclSyntax.self) {
            return TestSyntax.extendedPath(extended)
        }
        return decl.asProtocol(NamedDeclSyntax.self).map { [$0.name.text] } ?? []
    }

    /// The names `decl` gives its scope, unless it is a function.
    private static func otherNames(of decl: DeclSyntax) -> [String] {
        if let variable = decl.as(VariableDeclSyntax.self) {
            return variable.bindings.flatMap { binding in
                binding.pattern.tokens(viewMode: .sourceAccurate)
                    .filter { $0.parent?.is(IdentifierPatternSyntax.self) == true }
                    .map(SwiftDeclarationVisitor.plain)
            }
        }
        if let enumCase = decl.as(EnumCaseDeclSyntax.self) {
            return enumCase.elements.map { SwiftDeclarationVisitor.plain($0.name) }
        }
        guard !decl.is(FunctionDeclSyntax.self), let named = decl.asProtocol(NamedDeclSyntax.self) else { return [] }
        return [SwiftDeclarationVisitor.plain(named.name)]
    }

    private static func localName(of parameter: FunctionParameterSyntax) -> String {
        SwiftDeclarationVisitor.plain(parameter.secondName ?? parameter.firstName)
    }
}

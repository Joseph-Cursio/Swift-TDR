import SwiftSyntax

/// Walks one file of a test target and adds what it declares about types to a
/// ``ModuleTypeIndex`` (D4, D6, D15, D21): classes and their superclasses, `@Suite`
/// silencing traits, `@available`, test contexts, `test*` methods, setUp markers,
/// protocols and typealiases. Function bodies are not entered.
final class ModuleTypeIndexer: SyntaxVisitor {
    private var index: ModuleTypeIndex
    private let file: String
    private var scopes: [[String]] = []
    /// D4: the `#if` clauses around the current declaration.
    private var ifConfigClauses: [EnclosingIfClause] = []

    init(index: ModuleTypeIndex, file: String) {
        self.index = index
        self.file = file
        super.init(viewMode: .sourceAccurate)
    }

    /// Adds every file's declarations to `index`.
    static func index(_ files: [(path: String, tree: SourceFileSyntax)]) -> ModuleTypeIndex {
        var built = ModuleTypeIndex()
        for source in files {
            let indexer = ModuleTypeIndexer(index: built, file: source.path)
            indexer.walk(source.tree)
            built = indexer.index
        }
        built.finish()
        return built
    }

    private var path: [String] { scopes.flatMap(\.self) }

    // MARK: Conditional compilation

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        ifConfigClauses.append(EnclosingIfClause(node))
        return .visitChildren
    }

    override func visitPost(_: IfConfigClauseSyntax) {
        ifConfigClauses.removeLast()
    }

    // MARK: Imports

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.importKindSpecifier == nil, let module = node.path.first?.name.text {
            let isTestable = node.attributes.contains { element in
                element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "testable"
            }
            index.imports[file, default: [:]][module, default: false] = isTestable
                || index.imports[file]?[module] == true
        }
        return .skipChildren
    }

    // MARK: Types

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, names: [node.name.text], superclass: nil, isClass: false)
    }

    override func visitPost(_: StructDeclSyntax) { scopes.removeLast() }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        // A class's superclass, when it has one, is the first inherited type.
        let first = node.inheritanceClause?.inheritedTypes.first?.type.trimmedDescription
        return declare(node, names: [node.name.text], superclass: first, isClass: true)
    }

    override func visitPost(_: ClassDeclSyntax) { scopes.removeLast() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, names: [node.name.text], superclass: nil, isClass: false)
    }

    override func visitPost(_: EnumDeclSyntax) { scopes.removeLast() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        declare(node, names: [node.name.text], superclass: nil, isClass: false)
    }

    override func visitPost(_: ActorDeclSyntax) { scopes.removeLast() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        scopes.append(TestSyntax.extendedPath(node))
        inherit(node.inheritanceClause, to: path, scope: Array(path.dropLast()))
        if TestSyntax.hasTestMembers(node.memberBlock) {
            index.testContextPaths.insert(key(path))
        }
        return .visitChildren
    }

    override func visitPost(_: ExtensionDeclSyntax) { scopes.removeLast() }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        index.protocols.insert(key(path + [node.name.text]))
        inherit(node.inheritanceClause, to: path + [node.name.text], scope: path)
        return .skipChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = key(path + [node.name.text])
        index.typealiases[name, default: []].append(
            ModuleTypeIndex.Alias(text: node.initializer.value.trimmedDescription, scope: path)
        )
        return .skipChildren
    }

    // MARK: Members

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        guard !scopes.isEmpty, let body = node.body else {
            return .skipChildren
        }
        let typePath = key(path)
        if TestSyntax.testAttribute(of: node) == nil, TestSyntax.hasXCTestMethodShape(node) {
            index.testMethodPaths.insert(typePath)
        }
        if TestSyntax.setUpMethods.contains(node.name.text), !TestSyntax.isStatic(node) {
            index.setUpMarkers[typePath, default: []] += Self.setUpMarkers(in: body)
        }
        return .skipChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        if !scopes.isEmpty, let body = node.body {
            index.setUpMarkers[key(path), default: []] += Self.setUpMarkers(in: body)
        }
        return .skipChildren
    }

    override func visit(_: VariableDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    // MARK: Helpers

    private func declare(
        _ node: some DeclGroupSyntax,
        names: [String],
        superclass: String?,
        isClass: Bool
    ) -> SyntaxVisitorContinueKind {
        let scope = path
        scopes.append(names)
        let typePath = key(path)
        index.declarations[typePath, default: []].append(ModuleTypeIndex.Declaration(
            isClass: isClass,
            placement: ModuleTypeIndex.Placement(file: file, clauses: ifConfigClauses),
            superclassText: superclass,
            scope: scope,
            isFilePrivate: TestSyntax.isFilePrivate(node.modifiers),
            isExported: TestSyntax.isExported(node.modifiers)
        ))
        inherit(node.inheritanceClause, to: path, scope: scope)
        let suiteAttribute = TestSyntax.suiteAttribute(in: node.attributes)
        let markers = TestAttributeReader.read(suiteAttribute).silenceMarkers
        if !markers.isEmpty {
            index.suiteMarkers[typePath, default: []] += markers
        }
        if TestSyntax.hasAvailability(node.attributes) {
            index.availabilityPaths.insert(typePath)
        }
        if suiteAttribute != nil || TestSyntax.hasTestMembers(node.memberBlock) {
            index.testContextPaths.insert(typePath)
        }
        return .visitChildren
    }

    /// The types an enum may have raw values of, whose members it doesn't have.
    private static let rawTypes: Set<String> = [
        "String", "Character", "Int", "Int8", "Int16", "Int32", "Int64", "Int128", "UInt", "UInt8", "UInt16", "UInt32",
        "UInt64", "UInt128", "Float", "Float16", "Double", "CGFloat",
    ]

    /// D9 (#48): `type`'s declaration, written in `scope`, names what `clause` lists. No type inherits from a
    /// ``rawTypes`` one, so there it is an enum's.
    private func inherit(_ clause: InheritanceClauseSyntax?, to type: [String], scope: [String]) {
        for inherited in clause?.inheritedTypes ?? [] {
            let name = inherited.type.trimmedDescription
            guard !Self.rawTypes.contains(name) else { continue }
            index.inheritedNames[key(type), default: []].append(ModuleTypeIndex.Alias(text: name, scope: scope))
        }
    }

    private func key(_ components: [String]) -> String {
        components.joined(separator: ".")
    }

    /// D4: `XCTSkip*` and `XCTExpectFailure` occurrences in a setUp or init body.
    private static func setUpMarkers(in body: CodeBlockSyntax) -> [SilenceMarker] {
        BodyFactsExtractor.extract(from: body, hasSyntaxErrors: false).silenceMarkers.filter { marker in
            marker == .xctSkip || marker == .xctExpectFailure
        }
    }
}

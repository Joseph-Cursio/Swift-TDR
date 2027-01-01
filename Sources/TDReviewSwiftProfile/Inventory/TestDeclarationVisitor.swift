import SwiftSyntax
import TDReviewCore

/// Walks one source file and collects test declarations (SW-12), undiscovered
/// candidates (D6) and support items (D9), using what the whole test target declares
/// (``ModuleTypeIndex``).
///
/// Finds `@Test` functions at file scope and inside types (including extensions, where the extended type supplies
/// the suite path), and the `test*` methods on XCTest classes and their extensions (D21) that XCTest runs
/// (``XCTestDiscovery``). Suite markers and `@available` come from the type's primary declaration in any file of
/// the target (D4, D15); setUp markers from the type and its ancestors (D4). Inherited `test*` methods are added
/// afterwards from ``xctestMethods`` (SW-7, ``InheritedXCTestEntries``).
///
/// Not handled: an extension of a typealias (`extension Alias {}`); classes whose
/// superclass chain leaves the target are XCTest classes only by D21's assumption.
final class TestDeclarationVisitor: SyntaxVisitor {
    private struct TypeScope {
        var names: [String]
        var isXCTestCase = false
        /// D6: the type has `@Test` members or an `@Suite` attribute, in any file of the target.
        var isTestContext = false
        /// D15: this type or an enclosing one has `@available`.
        var hasAvailability = false
        /// D9 (#42), E130: the extension; `nil` for the type itself.
        var container: ExtensionDeclSyntax?
    }

    private let module: String
    private let file: String
    private let index: ModuleTypeIndex
    private let converter: SourceLocationConverter
    private var scopes: [TypeScope] = []
    /// D4, D7, D9: the `#if` clauses enclosing the current declaration, outermost first.
    private var ifConfigClauses: [EnclosingIfClause] = []
    private(set) var entries: [InventoryEntry] = []
    private(set) var undiscovered: [UndiscoveredFunction] = []
    private(set) var supportItems: [SupportItem] = []
    /// SW-14: the support declarations, for the context hash (``TestContextBuilder``).
    private(set) var contextDeclarations: [ContextDeclaration] = []
    /// SW-14: what each of ``entries`` refers to, in the same order.
    private(set) var entryReferences: [ContextReferences] = []
    /// SW-7: every XCTest method found, for one identity per subclass that inherits it.
    private(set) var xctestMethods: [XCTestMethodRecord] = []
    /// D6: every method shaped like an XCTest method in a type of the target that holds no tests.
    private(set) var plainTestMethods: [UndiscoveredFunction] = []
    /// E106: the syntax of each of ``entries``, in the same order.
    private(set) var declaredTests: [DeclaredTest] = []
    /// E106: the functions declared directly in a suite type, the assertion-helper candidates.
    private(set) var helperDeclarations: [HelperDeclaration] = []
    /// E106: the names protocols of the target declare as requirements, which a helper may witness.
    private(set) var protocolMemberNames: [String] = []

    init(module: String, file: String, tree: SourceFileSyntax, index: ModuleTypeIndex) {
        self.module = module
        self.file = file
        self.index = index
        self.converter = SourceLocationConverter(fileName: file, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: Type scopes

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        pushType(node, names: [node.name.text])
    }

    override func visitPost(_: StructDeclSyntax) { pop() }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        pushType(node, names: [node.name.text])
    }

    override func visitPost(_: ClassDeclSyntax) { pop() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        pushType(node, names: [node.name.text])
    }

    override func visitPost(_: EnumDeclSyntax) { pop() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        pushType(node, names: [node.name.text])
    }

    override func visitPost(_: ActorDeclSyntax) { pop() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        pushType(node, names: TestSyntax.extendedPath(node))
    }

    override func visitPost(_: ExtensionDeclSyntax) { pop() }

    // MARK: Conditional compilation

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        // The clause and every clause before it, so `#else` keeps the condition it negates.
        ifConfigClauses.append(EnclosingIfClause(node))
        return .visitChildren
    }

    override func visitPost(_: IfConfigClauseSyntax) {
        ifConfigClauses.removeLast()
    }

    // MARK: Functions

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        guard let body = node.body else {
            addSupportItem(node)
            return .skipChildren
        }
        if let testAttribute = TestSyntax.testAttribute(of: node) {
            record(node, body: body, framework: "swift-testing", name: labelledName(node), attribute: testAttribute)
        } else if isXCTestMethod(node) {
            // SW-7: XCTest identity is `Module.Class/testMethod`, without labels.
            record(node, body: body, framework: "xctest", name: node.name.text, attribute: nil)
            xctestMethods.append(XCTestMethodRecord(
                classPath: ModuleTypeIndex.key(suitePath),
                name: node.name.text,
                function: node,
                body: body,
                file: file,
                span: span(of: node),
                enclosingClauses: ifConfigClauses,
                hasLexicalAvailability: scopes.last?.hasAvailability == true
            ))
        } else {
            addSupportItem(node)
            let isXCTestCandidate = addCandidateIfUndiscovered(node, body: body)
            recordHelperDeclaration(node, body: body, isUndiscoveredXCTestCandidate: isXCTestCandidate)
        }
        // Local functions and types inside a body are never tests.
        return .skipChildren
    }

    // MARK: Support items (D9)

    // Tests cannot live in protocols; the whole protocol is one support item, so a
    // requirement is never read as a test.
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        protocolMemberNames += node.memberBlock.members.flatMap { ContextDeclaration.declaredNames(of: $0.decl) }
        return support(node)
    }

    override func visit(_: ImportDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: PrecedenceGroupDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind { support(node) }

    override func visit(_ node: CodeBlockItemSyntax) -> SyntaxVisitorContinueKind {
        // File-scope statements and expressions (top-level code) are non-test code too.
        if case .decl = node.item {
            return .visitChildren
        }
        return support(node)
    }

    // MARK: Helpers

    private func pushType(_ node: some DeclGroupSyntax, names: [String]) -> SyntaxVisitorContinueKind {
        let parent = scopes.last
        let path = suitePath + names
        scopes.append(TypeScope(
            names: names,
            isXCTestCase: index.isXCTestClass(path),
            isTestContext: index.isTestContext(path),
            hasAvailability: parent?.hasAvailability == true
                || TestSyntax.hasAvailability(node.attributes)
                || index.hasAvailability(path),
            container: node.as(ExtensionDeclSyntax.self)
        ))
        // D9: the suite's attribute list and inheritance clause, when it has either.
        let inheritance = node.inheritanceClause.map { BodyHasher.normalisedText($0) } ?? ""
        let parts = [TestSyntax.attributesText(node.attributes), inheritance].filter { !$0.isEmpty }
        if !parts.isEmpty {
            appendSupportItem(
                kind: .suiteAttributes, text: parts.joined(separator: " "), names: [],
                role: .attributes,
                references: ContextReferenceVisitor.references(of: node.attributes, inheriting: node.inheritanceClause)
            )
        }
        return .visitChildren
    }

    private func pop() {
        scopes.removeLast()
    }

    private var suitePath: [String] {
        scopes.flatMap(\.names)
    }

    private func support(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
        addSupportItem(node)
        return .skipChildren
    }

    private func addSupportItem(_ node: some SyntaxProtocol) {
        appendSupportItem(
            kind: .declaration,
            text: BodyHasher.normalisedText(node),
            names: ContextDeclaration.declaredNames(of: node),
            role: ContextDeclaration.role(of: node, inType: !scopes.isEmpty),
            references: ContextReferenceVisitor.references(of: node),
            visibility: ContextDeclaration.visibility(of: node, inExtension: scopes.last?.container?.modifiers),
            isExported: ContextDeclaration.isExported(node),
            signature: Syntax(node).as(FunctionDeclSyntax.self).map(MemberSignature.init)
        )
    }

    /// D9, SW-14: one support item, and its context declaration with the same text.
    private func appendSupportItem(
        kind: SupportItem.Kind,
        text: String,
        names: [String],
        role: ContextDeclaration.Role,
        references: ContextReferences,
        visibility: ContextDeclaration.Visibility = .target,
        isExported: Bool = false,
        signature: MemberSignature? = nil
    ) {
        let fullText = (ifConfigClauses.map(\.supportText) + [text]).joined(separator: " ")
        supportItems.append(SupportItem(
            module: module, file: file, kind: kind, suitePath: suitePath, text: fullText, names: names
        ))
        contextDeclarations.append(ContextDeclaration(
            file: file, suitePath: suitePath, names: names, text: fullText, role: role, visibility: visibility,
            isExported: isExported, signature: signature, references: references
        ))
    }

    /// E106: a function declared directly in a suite type, for ``AssertionHelperQualifier``.
    private func recordHelperDeclaration(
        _ node: FunctionDeclSyntax, body: CodeBlockSyntax, isUndiscoveredXCTestCandidate: Bool
    ) {
        guard let scope = scopes.last, scope.isXCTestCase || scope.isTestContext,
              let declaration = contextDeclarations.last else {
            return
        }
        helperDeclarations.append(HelperDeclaration(
            suitePath: suitePath,
            name: SwiftDeclarationVisitor.plain(node.name),
            file: file,
            span: span(of: node),
            function: node,
            body: body,
            fullText: declaration.text,
            references: declaration.references,
            isUndiscoveredXCTestCandidate: isUndiscoveredXCTestCandidate,
            isConfigDependentByPlacement: !ifConfigClauses.isEmpty || scope.hasAvailability
                || TestSyntax.hasAvailability(node.attributes)
        ))
    }

    /// D6: a function the runner would not discover but that looks like a test: under another name, or with
    /// something that keeps XCTest from running it (E130). Returns whether it was recorded as an XCTest candidate (E106
    /// does not fold those).
    @discardableResult
    private func addCandidateIfUndiscovered(_ node: FunctionDeclSyntax, body: CodeBlockSyntax) -> Bool {
        guard let scope = scopes.last else {
            return false
        }
        let name: String
        if scope.isXCTestCase {
            let isOverride = node.modifiers.contains { $0.name.tokenKind == .keyword(.override) }
            guard !TestSyntax.isStatic(node),
                  !isOverride,
                  node.signature.parameterClause.parameters.isEmpty,
                  !TestSyntax.lifecycleMethods.contains(node.name.text) else {
                return false
            }
            name = node.name.text
        } else if scope.isTestContext {
            name = labelledName(node)
        } else {
            if TestSyntax.hasXCTestMethodShape(node), index.declarations[ModuleTypeIndex.key(suitePath)] != nil {
                plainTestMethods.append(UndiscoveredFunction(key: testKey(node.name.text), file: file, body: body))
            }
            return false
        }
        undiscovered.append(UndiscoveredFunction(key: testKey(name), file: file, body: body))
        return scope.isXCTestCase
    }

    private func testKey(_ name: String) -> TestKey { TestKey(module: module, suitePath: suitePath, name: name) }

    private func isXCTestMethod(_ node: FunctionDeclSyntax) -> Bool {
        scopes.last?.isXCTestCase == true && TestSyntax.hasXCTestMethodShape(node)
            && XCTestDiscovery.runs(node, in: scopes.last?.container, index: index)
    }

    private func span(of node: some SyntaxProtocol) -> LineSpan {
        let start = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
        let end = converter.location(for: node.endPositionBeforeTrailingTrivia).line
        return LineSpan(start: start, end: end)
    }

    /// `name(first:_:)`, the form the Swift Testing runner uses.
    private func labelledName(_ node: FunctionDeclSyntax) -> String {
        let labels = node.signature.parameterClause.parameters.map { "\($0.firstName.text):" }
        return "\(node.name.text)(\(labels.joined()))"
    }

    private func record(
        _ node: FunctionDeclSyntax,
        body: CodeBlockSyntax,
        framework: String,
        name: String,
        attribute: AttributeSyntax?
    ) {
        let context = TestDeclarationContext(
            key: testKey(name),
            file: file,
            span: span(of: node),
            framework: framework,
            suiteSilence: index.suiteSilence(for: suitePath),
            setUpMarkers: index.setUpMarkers(for: suitePath),
            enclosingClauses: ifConfigClauses,
            isConfigDependentByPlacement: !ifConfigClauses.isEmpty || scopes.last?.hasAvailability == true
        )
        entries.append(TestEntryFactory.entry(for: node, body: body, attribute: attribute, context: context))
        entryReferences.append(ContextReferenceVisitor.references(of: node))
        declaredTests.append(DeclaredTest(function: node, body: body))
    }
}

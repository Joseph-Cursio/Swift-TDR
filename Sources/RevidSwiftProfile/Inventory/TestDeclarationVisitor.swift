import RevidCore
import SwiftSyntax

/// Walks one source file and collects test declarations (SW-12).
///
/// Finds `@Test` functions at file scope and inside types (including
/// extensions, where the extended type supplies the suite path), and `test*`
/// methods on classes that inherit directly from `XCTestCase`.
///
/// Not yet handled: XCTest inheritance across files (a subclass of a shared
/// base test case), and `test*` methods added in an extension of an XCTest
/// class declared in another file. Both need a module-wide pass.
final class TestDeclarationVisitor: SyntaxVisitor {
    private struct TypeScope {
        var names: [String]
        var isXCTestCase: Bool
    }

    private let module: String
    private let file: String
    private let converter: SourceLocationConverter
    private var scopes: [TypeScope] = []
    private(set) var entries: [InventoryEntry] = []

    init(module: String, file: String, tree: SourceFileSyntax) {
        self.module = module
        self.file = file
        self.converter = SourceLocationConverter(fileName: file, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: Type scopes

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text)
    }

    override func visitPost(_: StructDeclSyntax) { pop() }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        let inheritsXCTestCase = node.inheritanceClause?.inheritedTypes.contains { inherited in
            let name = inherited.type.trimmedDescription
            return name == "XCTestCase" || name == "XCTest.XCTestCase"
        } ?? false
        return push(node.name.text, isXCTestCase: inheritsXCTestCase)
    }

    override func visitPost(_: ClassDeclSyntax) { pop() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text)
    }

    override func visitPost(_: EnumDeclSyntax) { pop() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        push(node.name.text)
    }

    override func visitPost(_: ActorDeclSyntax) { pop() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let path = node.extendedType.trimmedDescription.split(separator: ".").map(String.init)
        scopes.append(TypeScope(names: path, isXCTestCase: false))
        return .visitChildren
    }

    override func visitPost(_: ExtensionDeclSyntax) { pop() }

    // Tests cannot live in protocols; skip them so a requirement is never read as a test.
    override func visit(_: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

    // MARK: Functions

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if let body = node.body {
            if let testAttribute = testAttribute(of: node) {
                record(
                    node,
                    body: body,
                    framework: "swift-testing",
                    name: labelledName(node),
                    attribute: testAttribute
                )
            } else if isXCTestMethod(node) {
                // SW-7: XCTest identity is `Module.Class/testMethod`, without labels.
                record(node, body: body, framework: "xctest", name: node.name.text, attribute: nil)
            }
        }
        // Local functions and types inside a body are never tests.
        return .skipChildren
    }

    // MARK: Helpers

    private func push(_ name: String, isXCTestCase: Bool = false) -> SyntaxVisitorContinueKind {
        scopes.append(TypeScope(names: [name], isXCTestCase: isXCTestCase))
        return .visitChildren
    }

    private func pop() {
        scopes.removeLast()
    }

    private var suitePath: [String] {
        scopes.flatMap(\.names)
    }

    private func testAttribute(of node: FunctionDeclSyntax) -> AttributeSyntax? {
        node.attributes.lazy
            .compactMap { $0.as(AttributeSyntax.self) }
            .first { attribute in
                let name = attribute.attributeName.trimmedDescription
                return name == "Test" || name == "Testing.Test"
            }
    }

    private func isXCTestMethod(_ node: FunctionDeclSyntax) -> Bool {
        guard scopes.last?.isXCTestCase == true else { return false }
        let isStatic = node.modifiers.contains { modifier in
            modifier.name.tokenKind == .keyword(.static) || modifier.name.tokenKind == .keyword(.class)
        }
        return node.name.text.hasPrefix("test")
            && node.signature.parameterClause.parameters.isEmpty
            && !isStatic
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
        let (traits, isParameterized) = traitsAndParameterization(of: attribute)
        let start = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
        let end = converter.location(for: node.endPositionBeforeTrailingTrivia).line
        entries.append(InventoryEntry(
            key: TestKey(module: module, suitePath: suitePath, name: name),
            file: file,
            span: LineSpan(start: start, end: end),
            framework: framework,
            bodyHash: BodyHasher.hash(body),
            traits: traits,
            isParameterized: isParameterized
        ))
    }

    /// Splits `@Test("name", .trait, arguments: xs, ys)` into its traits and
    /// whether it is parameterised. The display-name string is not a trait.
    private func traitsAndParameterization(of attribute: AttributeSyntax?) -> ([String], Bool) {
        guard let arguments = attribute?.arguments?.as(LabeledExprListSyntax.self) else {
            return ([], false)
        }
        var traits: [String] = []
        for argument in arguments {
            if argument.label?.text == "arguments" {
                // Everything from `arguments:` on is argument collections, not traits.
                return (traits, true)
            }
            if argument.label == nil, argument.expression.is(StringLiteralExprSyntax.self) {
                continue
            }
            traits.append(BodyHasher.displayText(argument.expression))
        }
        return (traits, false)
    }
}

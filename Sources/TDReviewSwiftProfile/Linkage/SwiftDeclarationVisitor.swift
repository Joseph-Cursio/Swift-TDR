import SwiftSyntax
import TDReviewCore

/// E44: collects the named declarations of one file for ``SwiftDeclarationIndex``: types and
/// extensions at any nesting with their members, never a declaration inside a body.
///
/// An initializer is named by its type; a property's accessors are part of the property; an
/// extension member's container is the extended type (its last component); an operator
/// function's kind is `operator`.
final class SwiftDeclarationVisitor: SyntaxVisitor {
    private let converter: SourceLocationConverter
    /// The enclosing types and extended types, outermost first.
    private var containers: [String] = []
    private(set) var declarations: [SwiftDeclaration] = []

    init(converter: SourceLocationConverter) {
        self.converter = converter
        super.init(viewMode: .sourceAccurate)
    }

    // MARK: Types

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node, name: Self.plain(node.name))
    }

    override func visitPost(_: StructDeclSyntax) {
        containers.removeLast()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node, name: Self.plain(node.name))
    }

    override func visitPost(_: ClassDeclSyntax) {
        containers.removeLast()
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node, name: Self.plain(node.name))
    }

    override func visitPost(_: EnumDeclSyntax) {
        containers.removeLast()
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node, name: Self.plain(node.name))
    }

    override func visitPost(_: ActorDeclSyntax) {
        containers.removeLast()
    }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        enterType(node, name: Self.plain(node.name))
    }

    override func visitPost(_: ProtocolDeclSyntax) {
        containers.removeLast()
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let extended = node.extendedType.trimmedDescription.split(separator: ".").last.map(String.init) ?? ""
        return enterType(node, name: extended.filter { $0 != "`" })
    }

    override func visitPost(_: ExtensionDeclSyntax) {
        containers.removeLast()
    }

    // MARK: Members

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = Self.plain(node.name)
        let kind = Self.isOperator(node.name) ? "operator" : "function"
        let labels = node.signature.parameterClause.parameters.map { "\(Self.plain($0.firstName)):" }
        record(name: name, display: "\(name)(\(labels.joined()))", kind: kind, span: span(node))
        return .skipChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        let labels = node.signature.parameterClause.parameters.map { "\(Self.plain($0.firstName)):" }
        let display = "init(\(labels.joined()))"
        record(name: containers.last ?? "init", display: display, kind: "initializer", span: span(node))
        return .skipChildren
    }

    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        // A subscript parameter has an argument label only when it spells two names.
        let labels = node.parameterClause.parameters.map { parameter in
            parameter.secondName == nil ? "_:" : "\(Self.plain(parameter.firstName)):"
        }
        record(name: "subscript", display: "subscript(\(labels.joined()))", kind: "subscript", span: span(node))
        return .skipChildren
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        let whole = span(node)
        let bindings = Array(node.bindings)
        for (index, binding) in bindings.enumerated() {
            let own = span(binding)
            let lines = bindings.count == 1
                ? whole : LineSpan(start: index == 0 ? whole.start : own.start, end: max(own.end, whole.start))
            let names = binding.pattern.tokens(viewMode: .sourceAccurate)
                .filter { $0.parent?.is(IdentifierPatternSyntax.self) == true }
                .map(Self.plain)
            for name in names {
                record(name: name, display: name, kind: "property", span: lines)
            }
        }
        return .skipChildren
    }

    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
        let whole = span(node)
        let elements = Array(node.elements)
        for (index, element) in elements.enumerated() {
            let name = Self.plain(element.name)
            let labels = element.parameterClause.map { clause in
                "(" + clause.parameters.map { "\($0.firstName.map(Self.plain) ?? "_"):" }.joined() + ")"
            }
            let own = span(element)
            let lines = elements.count == 1
                ? whole : LineSpan(start: index == 0 ? whole.start : own.start, end: max(own.end, whole.start))
            record(name: name, display: name + (labels ?? ""), kind: "case", span: lines)
        }
        return .skipChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        let name = Self.plain(node.name)
        record(name: name, display: name, kind: "typealias", span: span(node))
        return .skipChildren
    }

    // MARK: Helpers

    private func enterType(_ node: some SyntaxProtocol, name: String) -> SyntaxVisitorContinueKind {
        record(name: name, display: name, kind: "type", span: span(node))
        containers.append(name)
        return .visitChildren
    }

    private func record(name: String, display: String, kind: String, span: LineSpan) {
        let symbol = ChangedSymbol(name: name, container: containers.last, display: display, kind: kind)
        declarations.append(SwiftDeclaration(symbol: symbol, span: span, depth: containers.count))
    }

    private func span(_ node: some SyntaxProtocol) -> LineSpan {
        let start = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
        let end = converter.location(for: node.endPositionBeforeTrailingTrivia).line
        return LineSpan(start: start, end: max(start, end))
    }

    /// The token's text without backticks.
    static func plain(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }

    static func isOperator(_ token: TokenSyntax) -> Bool {
        switch token.tokenKind {
        case .binaryOperator, .prefixOperator, .postfixOperator:
            true

        default:
            false
        }
    }
}

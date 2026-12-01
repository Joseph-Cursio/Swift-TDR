import SwiftSyntax

/// SW-14: collects the names a declaration refers to and the resources it names by literal.
///
/// Names are read as ``SwiftNameVisitor`` reads them (base names of references, member names,
/// type names, operators, `subscript`), but without resolving locals: a local that shares a
/// helper's name reaches the helper too, which only widens the call graph. A resource is the
/// string literal of a `forResource:` argument (`Bundle.module.url(forResource:withExtension:)`,
/// `path(forResource:ofType:)`), joined with the `withExtension:` / `ofType:` literal when
/// there is one. A `forResource:` argument that is not a plain non-empty literal (a parameter,
/// an interpolation, `nil`), a `forResourcesWithExtension:` / `forResourcesOfType:` call and a
/// `resourceURL` / `resourcePath` read may read any resource, so they record
/// ``ContextReferences/anyResource`` (CL-2, E79) rather than nothing.
final class ContextReferenceVisitor: SyntaxVisitor {
    private(set) var references = ContextReferences()

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    static func references(of node: some SyntaxProtocol) -> ContextReferences {
        let visitor = ContextReferenceVisitor()
        visitor.walk(node)
        return visitor.references
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.baseName)
        return .visitChildren
    }

    override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    override func visit(_ node: PrefixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    override func visit(_ node: PostfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
        record(node.operator)
        return .visitChildren
    }

    override func visit(_: SubscriptCallExprSyntax) -> SyntaxVisitorContinueKind {
        references.names.insert("subscript")
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        record(node.name)
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if Self.bundleWideMembers.contains(node.declName.baseName.text) {
            references.resources.insert(ContextReferences.anyResource)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if let resource = Self.resource(node.arguments) {
            references.resources.insert(resource)
        }
        return .visitChildren
    }

    /// Bundle members that hand out the whole resource directory.
    private static let bundleWideMembers: Set<String> = ["resourceURL", "resourcePath"]
    /// Bundle methods that list every resource of a type.
    private static let bundleWideLabels: Set<String> = ["forResourcesWithExtension", "forResourcesOfType"]

    private func record(_ token: TokenSyntax) {
        guard token.presence == .present else { return }
        switch token.tokenKind {
        case .identifier, .binaryOperator, .prefixOperator, .postfixOperator:
            references.names.insert(SwiftDeclarationVisitor.plain(token))

        default:
            break
        }
    }

    /// `forResource: "name"` with an optional `withExtension:` / `ofType:` literal;
    /// ``ContextReferences/anyResource`` for a name that is not a plain non-empty literal or a
    /// call that lists resources; `nil` when the call reads no resource.
    private static func resource(_ arguments: LabeledExprListSyntax) -> String? {
        func argument(_ labels: Set<String>) -> LabeledExprSyntax? {
            arguments.first { $0.label.map { labels.contains($0.text) } ?? false }
        }
        func literal(_ labels: Set<String>) -> String? {
            argument(labels).flatMap { plainString($0.expression) }
        }
        if argument(bundleWideLabels) != nil { return ContextReferences.anyResource }
        guard argument(["forResource"]) != nil else { return nil }
        guard let name = literal(["forResource"]), !name.isEmpty else { return ContextReferences.anyResource }
        guard let ext = literal(["withExtension", "ofType"]), !ext.isEmpty else { return name }
        return name + "." + ext
    }

    /// The text of a string literal without interpolation.
    private static func plainString(_ expression: ExprSyntax) -> String? {
        guard let literal = expression.as(StringLiteralExprSyntax.self) else { return nil }
        var text = ""
        for segment in literal.segments {
            guard let piece = segment.as(StringSegmentSyntax.self) else { return nil }
            text += piece.content.text
        }
        return text
    }
}

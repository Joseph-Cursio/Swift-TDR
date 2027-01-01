import SwiftSyntax

/// E86, E91: whether a manifest names a file-reading API, which can make what it declares (its
/// targets, when they were not read, and its settings either way) follow the tree it is evaluated
/// in: the type `FileManager`, or a `contentsOf:` / `contentsOfFile:` argument of an initializer
/// (`String(contentsOf:)`, `Data(contentsOf:)`, `NSString.init(contentsOfFile:)`,
/// `.init(contentsOf:)`, an unapplied `String.init(contentsOf:)`). The same label on a method
/// (`append(contentsOf:)`, `insert(contentsOf:at:)`) reads nothing. A function the manifest
/// declares itself is read through its body, which is in the same file. Every `#if` branch is
/// read (CL-6); string contents do not count.
final class FileReadFinder: SyntaxVisitor {
    /// Types whose every use counts as a file read.
    static let readingTypes: Set<String> = ["FileManager"]
    /// Initializer argument labels that read a file (or a URL).
    static let readingLabels: Set<String> = ["contentsOf", "contentsOfFile"]

    private(set) var readsFiles = false

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    /// Whether `tree` names a file-reading API.
    static func readsFiles(_ tree: some SyntaxProtocol) -> Bool {
        let finder = Self()
        finder.walk(tree)
        return finder.readsFiles
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if node.arguments.contains(where: { Self.readingLabels.contains($0.label?.text ?? "") }),
           Self.isInitializer(node.calledExpression) {
            readsFiles = true
        }
        return readsFiles ? .skipChildren : .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if let labels = node.argumentNames?.arguments,
           labels.contains(where: { Self.readingLabels.contains($0.name.text) }),
           Self.namesInitializer(node.baseName.text) {
            readsFiles = true
        }
        return .visitChildren
    }

    /// Any identifier token naming a reading type: an expression, a type annotation, an extension.
    override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
        if case .identifier(let name) = token.tokenKind, Self.readingTypes.contains(name.filter { $0 != "`" }) {
            readsFiles = true
        }
        return .visitChildren
    }

    /// Whether `callee` calls an initializer: a type name (capitalised), `init`, or either
    /// reached through a member access (`Foundation.Data`, `String.init`, `.init`) or generic
    /// arguments.
    private static func isInitializer(_ callee: ExprSyntax) -> Bool {
        if let specialized = callee.as(GenericSpecializationExprSyntax.self) {
            return isInitializer(specialized.expression)
        }
        if let reference = callee.as(DeclReferenceExprSyntax.self) {
            return namesInitializer(reference.baseName.text)
        }
        if let member = callee.as(MemberAccessExprSyntax.self) {
            return namesInitializer(member.declName.baseName.text)
        }
        return false
    }

    private static func namesInitializer(_ spelling: String) -> Bool {
        let name = spelling.filter { $0 != "`" }
        return name == "init" || name.first?.isUppercase == true
    }
}

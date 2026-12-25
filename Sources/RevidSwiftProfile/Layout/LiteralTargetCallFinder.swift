import SwiftSyntax

/// D25: collects the target calls of a manifest that is not static (D19), anywhere in the file, for
/// ``LiteralTargetRoots``.
///
/// A target call is a `.target` / `.testTarget` / `.executableTarget` / `.macro` / `.plugin` /
/// `.systemLibrary` / `.binaryTarget` call, bare or `Target.`-qualified, outside a `dependencies:`,
/// `plugins:` or `products:` argument (where `.target(name:)` is a dependency, `.plugin(name:package:)`
/// a plugin usage and `.plugin(name:targets:)` a product). Each is recorded with its `name:` and
/// `path:` when they are string literals; ``isComplete`` is false once one is not, or once a factory
/// name is used other than as a call's callee. ``writesNameOrPath`` notes a write to any `.name` or
/// `.path` member (`t.path = "…"`, `t.name += "…"`, `&t.path`), after which no call can be trusted.
/// ``leftOutPaths(of:)`` gives a target's literal `exclude:` and `resources:` paths.
final class LiteralTargetCallFinder: SyntaxVisitor {
    /// One target call with a literal name.
    struct Call: Hashable, Sendable {
        var declaration: DeclaredTarget.Declaration
        var name: String
        /// `path:` as written; `nil` when the call has none.
        var path: String?
    }

    /// Each literal target name's `exclude:` and `resources:` paths, one entry for each call; `nil` for a call where
    /// one of the two is not a literal list.
    private var leftOut: [String: [[String]?]] = [:]
    /// Some `.exclude` or `.resources` member is used, so a call's lists may not be the target's.
    private var usesLists = false

    /// The calls with a literal `name:` and a literal or absent `path:`, in source order.
    private(set) var calls: [Call] = []
    /// Every target call was read, and no factory name was used other than as a callee.
    private(set) var isComplete = true
    /// Some `.name` or `.path` member is written.
    private(set) var writesNameOrPath = false

    /// The labels whose arguments hold dependencies, plugin usages or products, not targets.
    private static let nonTargetLabels: Set<String> = ["dependencies", "plugins", "products"]
    /// Target members that hold the lists of ``leftOutPaths(of:)``.
    private static let listMembers: Set<String> = ["exclude", "resources"]
    /// Target members whose writes would move or rename a target after its call.
    private static let identityMembers: Set<String> = ["name", "path"]
    /// Assignment operators other than `=`.
    private static let compoundAssignments: Set<String> = ["+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="]

    init() {
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: LabeledExprSyntax) -> SyntaxVisitorContinueKind {
        Self.nonTargetLabels.contains(node.label?.text ?? "") ? .skipChildren : .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.declName.baseName.text
        if node.base != nil, Self.listMembers.contains(name) {
            usesLists = true
        }
        guard let declaration = DeclaredTarget.Declaration(rawValue: name),
              node.base == nil || node.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "Target" else {
            return .visitChildren
        }
        guard let call = node.parent?.as(FunctionCallExprSyntax.self),
              call.calledExpression.id == node.id else {
            isComplete = false
            return .visitChildren
        }
        record(call, declaration: declaration)
        return .visitChildren
    }

    override func visit(_ node: SequenceExprSyntax) -> SyntaxVisitorContinueKind {
        let elements = Array(node.elements)
        for (index, element) in elements.enumerated().dropLast() where Self.isIdentityMember(element) {
            let next = elements[index + 1]
            let isAssignment = next.is(AssignmentExprSyntax.self)
                || next.as(BinaryOperatorExprSyntax.self).map { Self.compoundAssignments.contains($0.operator.text) }
                ?? false
            if isAssignment {
                writesNameOrPath = true
            }
        }
        return .visitChildren
    }

    override func visit(_ node: InOutExprSyntax) -> SyntaxVisitorContinueKind {
        if Self.isIdentityMember(node.expression) {
            writesNameOrPath = true
        }
        return .visitChildren
    }

    /// The paths, relative to its root, that the target `name` excludes or takes as resources; none when a call that
    /// names it computes either list, when two of them differ, or when the manifest uses such a list elsewhere.
    func leftOutPaths(of name: String) -> [String] {
        guard !usesLists, let lists = leftOut[name], let first = lists.first, let first,
              lists.allSatisfy({ $0 == first }) else {
            return []
        }
        return first
    }

    /// Records `call` when its name and path are literals; otherwise the read is incomplete.
    private func record(_ call: FunctionCallExprSyntax, declaration: DeclaredTarget.Declaration) {
        let nameArgument = call.arguments.first { $0.label?.text == "name" }
        let name = nameArgument.flatMap { ManifestReader.stringLiteral($0.expression) }
        if let name {
            leftOut[name, default: []].append(Self.leftOutPaths(call))
        }
        let pathArgument = call.arguments.first { $0.label?.text == "path" }
        let path = pathArgument.flatMap { ManifestReader.stringLiteral($0.expression) }
        guard let name, !name.isEmpty, pathArgument == nil || path != nil else {
            isComplete = false
            return
        }
        calls.append(Call(declaration: declaration, name: name, path: path))
    }

    private static func leftOutPaths(_ call: FunctionCallExprSyntax) -> [String]? {
        func paths(_ label: String, _ read: (ExprSyntax) -> [String]?) -> [String]? {
            guard let argument = call.arguments.first(where: { $0.label?.text == label }) else { return [] }
            return read(argument.expression)
        }
        guard let excluded = paths("exclude", ManifestReader.stringLiterals),
              let resources = paths("resources", ManifestReader.resourcePaths) else {
            return nil
        }
        return (excluded + resources).sorted()
    }

    /// Whether `expression` is a `.name` or `.path` member of some value.
    private static func isIdentityMember(_ expression: ExprSyntax) -> Bool {
        guard let member = expression.as(MemberAccessExprSyntax.self) else { return false }
        return member.base != nil && identityMembers.contains(member.declName.baseName.text)
    }
}

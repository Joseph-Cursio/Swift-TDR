import SwiftSyntax

/// D19: collects every `Package(...)` call in a manifest and notes any member access to
/// `.targets` on a value (such as `package.targets.removeAll()`), which makes the manifest
/// not static, and to `.products` (such as `package.products.append(…)`), which makes the
/// products not static (SW-10 is then not inferred).
///
/// E85: two uses of `.targets` keep the manifest static. A settings loop
/// (``SettingsLoop``) reads it; a top-level `<package>.targets.append(<target call>)` or
/// `append(contentsOf: [<target calls>])`, inside `#if` blocks or not (CL-6: not evaluated),
/// adds the calls to ``appendedTargets`` for the reader to check like the `targets:` array.
final class PackageCallFinder: SyntaxVisitor {
    private(set) var packageCalls: [FunctionCallExprSyntax] = []
    private(set) var touchesTargetsMember = false
    private(set) var touchesProductsMember = false
    /// E85: the target calls appended at top level, in source order.
    private(set) var appendedTargets: [ExprSyntax] = []
    /// `.targets` accesses a settings loop or a top-level append accounts for.
    private var accepted: Set<SyntaxIdentifier> = []

    override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        if let sequence = node.sequence.as(MemberAccessExprSyntax.self), Self.isTargetsMember(sequence),
           SettingsLoop.accepts(node) {
            accepted.insert(sequence.id)
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "Package" {
            packageCalls.append(node)
        }
        if let (targets, elements) = Self.append(node) {
            accepted.insert(targets.id)
            appendedTargets += elements
        }
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if node.base != nil {
            switch node.declName.baseName.text {
            case "targets" where !accepted.contains(node.id): touchesTargetsMember = true
            case "products": touchesProductsMember = true
            default: break
            }
        }
        return .visitChildren
    }

    /// `<name>.targets`, the base a plain name.
    private static func isTargetsMember(_ member: MemberAccessExprSyntax) -> Bool {
        member.declName.baseName.text == "targets" && member.base?.is(DeclReferenceExprSyntax.self) == true
    }

    /// E85: for a top-level `<name>.targets.append(x)` or `append(contentsOf: [x, …])`, the
    /// `.targets` access and the appended expressions; `nil` for anything else.
    private static func append(_ call: FunctionCallExprSyntax) -> (MemberAccessExprSyntax, [ExprSyntax])? {
        guard let callee = call.calledExpression.as(MemberAccessExprSyntax.self),
              callee.declName.baseName.text == "append",
              let targets = callee.base?.as(MemberAccessExprSyntax.self), isTargetsMember(targets),
              call.trailingClosure == nil, call.arguments.count == 1, let argument = call.arguments.first,
              isTopLevel(call) else {
            return nil
        }
        switch argument.label?.text {
        case nil:
            return (targets, [argument.expression])

        case "contentsOf":
            guard let array = argument.expression.as(ArrayExprSyntax.self) else { return nil }
            return (targets, array.elements.map(\.expression))

        default:
            return nil
        }
    }

    /// Whether `call` is a statement of the file itself, or of `#if` blocks at file scope.
    private static func isTopLevel(_ call: FunctionCallExprSyntax) -> Bool {
        var node = call.parent
        guard node?.is(CodeBlockItemSyntax.self) == true else { return false }
        while let current = node {
            if current.is(SourceFileSyntax.self) {
                return true
            }
            let allowed = current.is(CodeBlockItemSyntax.self) || current.is(CodeBlockItemListSyntax.self)
                || current.is(IfConfigClauseSyntax.self) || current.is(IfConfigClauseListSyntax.self)
                || current.is(IfConfigDeclSyntax.self)
            guard allowed else { return false }
            node = current.parent
        }
        return false
    }
}

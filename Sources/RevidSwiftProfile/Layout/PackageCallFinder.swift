import SwiftSyntax

/// D19: collects every `Package(...)` call in a manifest and notes any member access to
/// `.targets` on a value (such as `package.targets.append(…)`), which makes the manifest
/// not static, and to `.products` (such as `package.products.append(…)`), which makes the
/// products not static (SW-10 is then not inferred).
final class PackageCallFinder: SyntaxVisitor {
    private(set) var packageCalls: [FunctionCallExprSyntax] = []
    private(set) var touchesTargetsMember = false
    private(set) var touchesProductsMember = false

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "Package" {
            packageCalls.append(node)
        }
        return .visitChildren
    }

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if node.base != nil {
            switch node.declName.baseName.text {
            case "targets": touchesTargetsMember = true
            case "products": touchesProductsMember = true
            default: break
            }
        }
        return .visitChildren
    }
}

import SwiftSyntax

/// E91 (SW-9, E27): the file-scope statements of a manifest that only change the package's
/// dependency requirements, which ``ManifestDigest`` leaves out of "code outside Package(...)"
/// as it leaves out `Package(dependencies:)`. SW-9 keeps the production revision's manifest and
/// `Package.resolved`, so a requirement never reaches a hybrid from the other revision; a test
/// target's own dependency (`.product(name:package:)`) is part of its call and still compared.
///
/// A dependency statement is `P.dependencies += <e>`, `P.dependencies = <e>`,
/// `P.dependencies.append(<e>)` or `P.dependencies.append(contentsOf: <e>)`, where `P` is the
/// name bound to the one `Package(...)` call. A file-scope run-time `if` (whatever its condition,
/// such as swift-async-algorithms' `if Context.environment["SWIFTCI_USE_LOCAL_DEPS"] == nil`) or
/// `#if` block counts when every branch holds only dependency statements (or such blocks). The
/// whole item, condition included, holds no closure, no call to a function named in lower case
/// with no receiver, no use of anything the manifest declares that runs its own code
/// (``ManifestDeclarations``: a function, a type and its members, a computed variable, an operator
/// or subscript, however it is spelled: `Deps.local()`, `.local()`, `Local()`), and names `P` only
/// as the receiver of those `.dependencies` changes. Anything else stays outside code.
enum DependencyStatements {
    /// The file-scope items of `tree` that only change `package`'s dependencies.
    static func items(in tree: SourceFileSyntax, package: String) -> [CodeBlockItemSyntax] {
        let declarations = ManifestDeclarations(tree)
        return tree.statements.filter { item in
            var receivers = 0
            guard isDependencyOnly(item.item, package: package, receivers: &receivers) else {
                return false
            }
            return isInert(item, package: package, receivers: receivers, declarations: declarations)
        }
    }

    /// The name bound to `call` by `let P = Package(...)` or `var P = Package(...)`, if any.
    static func packageName(of call: FunctionCallExprSyntax) -> String? {
        guard let binding = call.parent?.as(InitializerClauseSyntax.self)?.parent?.as(PatternBindingSyntax.self),
              let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
            return nil
        }
        return pattern.identifier.text.filter { $0 != "`" }
    }

    /// Whether `item` is a dependency statement or a block of them; counts the receivers.
    private static func isDependencyOnly(
        _ item: CodeBlockItemSyntax.Item, package: String, receivers: inout Int
    ) -> Bool {
        switch item {
        case .expr(let expression):
            return isDependencyOnly(expression, package: package, receivers: &receivers)

        case .stmt(let statement):
            guard let expression = statement.as(ExpressionStmtSyntax.self)?.expression else { return false }
            return isDependencyOnly(expression, package: package, receivers: &receivers)

        case .decl(let declaration):
            guard let block = declaration.as(IfConfigDeclSyntax.self) else { return false }
            return block.clauses.allSatisfy { clause in
                switch clause.elements {
                case nil:
                    return true

                case .statements(let statements):
                    return allDependencyOnly(statements, package: package, receivers: &receivers)

                default:
                    return false
                }
            }
        }
    }

    private static func isDependencyOnly(_ expression: ExprSyntax, package: String, receivers: inout Int) -> Bool {
        if let branch = expression.as(IfExprSyntax.self) {
            return isDependencyOnly(branch, package: package, receivers: &receivers)
        }
        guard isDependencyChange(expression, package: package) else { return false }
        receivers += 1
        return true
    }

    private static func isDependencyOnly(_ branch: IfExprSyntax, package: String, receivers: inout Int) -> Bool {
        guard allDependencyOnly(branch.body.statements, package: package, receivers: &receivers) else {
            return false
        }
        switch branch.elseBody {
        case nil:
            return true

        case .ifExpr(let next):
            return isDependencyOnly(next, package: package, receivers: &receivers)

        case .codeBlock(let block):
            return allDependencyOnly(block.statements, package: package, receivers: &receivers)
        }
    }

    private static func allDependencyOnly(
        _ statements: CodeBlockItemListSyntax, package: String, receivers: inout Int
    ) -> Bool {
        statements.allSatisfy { isDependencyOnly($0.item, package: package, receivers: &receivers) }
    }

    /// `P.dependencies += e`, `P.dependencies = e`, `P.dependencies.append(e)` or
    /// `P.dependencies.append(contentsOf: e)`.
    private static func isDependencyChange(_ expression: ExprSyntax, package: String) -> Bool {
        if let sequence = expression.as(SequenceExprSyntax.self) {
            let elements = Array(sequence.elements)
            guard elements.count == 3, isDependencies(elements[0], package: package) else { return false }
            if elements[1].is(AssignmentExprSyntax.self) {
                return true
            }
            return elements[1].as(BinaryOperatorExprSyntax.self)?.operator.text == "+="
        }
        guard let call = expression.as(FunctionCallExprSyntax.self),
              let callee = call.calledExpression.as(MemberAccessExprSyntax.self),
              callee.declName.baseName.text == "append",
              let base = callee.base, isDependencies(base, package: package),
              call.trailingClosure == nil, call.additionalTrailingClosures.isEmpty,
              call.arguments.count == 1, let argument = call.arguments.first else {
            return false
        }
        return argument.label == nil || argument.label?.text == "contentsOf"
    }

    /// `P.dependencies`.
    private static func isDependencies(_ expression: ExprSyntax, package: String) -> Bool {
        guard let member = expression.as(MemberAccessExprSyntax.self),
              member.declName.baseName.text == "dependencies",
              let base = member.base?.as(DeclReferenceExprSyntax.self) else {
            return false
        }
        return base.baseName.text.filter { $0 != "`" } == package
    }

    /// No closure, no lower-case free function call, no use of the manifest's own code, and
    /// `package` referenced only `receivers` times.
    private static func isInert(
        _ item: CodeBlockItemSyntax, package: String, receivers: Int, declarations: ManifestDeclarations
    ) -> Bool {
        let finder = DependencyEffectFinder(package: package, declarations: declarations)
        finder.walk(item)
        return !finder.found && finder.references == receivers
    }
}

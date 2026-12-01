import SwiftSyntax

/// D19, E85: whether a `for <target> in <package>.targets { … }` loop only reads or changes
/// build settings, so it cannot add, remove, rename or re-root a target, and the manifest stays
/// static.
///
/// The loop variable may appear only as the base of a member access: one of
/// ``settingsMembers`` (read, assigned or mutated), or one of ``readMembers`` where it can only
/// be read (``isRead(_:)``: a comparison, a `switch` subject, an argument). Any other use (the
/// bare variable, another member, an assignment to `name` or `type`, a tuple or custom operator
/// around them, a call on them) makes the loop not static. The
/// loop's `where` clause is checked the same way; `#if` blocks inside the body are not
/// evaluated, every branch is checked (CL-6).
enum SettingsLoop {
    /// Members a settings loop may read, assign and mutate: none decides a target's files.
    static let settingsMembers: Set<String> = ["swiftSettings", "cSettings", "cxxSettings", "linkerSettings"]
    /// Members a settings loop may only read.
    static let readMembers: Set<String> = ["type", "name"]

    /// Whether `loop` is a settings loop over `.targets`.
    static func accepts(_ loop: ForStmtSyntax) -> Bool {
        guard loop.tryKeyword == nil, loop.awaitKeyword == nil, loop.caseKeyword == nil,
              let pattern = loop.pattern.as(IdentifierPatternSyntax.self) else {
            return false
        }
        let checker = Checker(variable: pattern.identifier.text)
        if let clause = loop.whereClause {
            checker.walk(clause)
        }
        checker.walk(loop.body)
        return checker.isSettingsOnly
    }

    /// Visits every reference to the loop variable.
    private final class Checker: SyntaxVisitor {
        let variable: String
        private(set) var isSettingsOnly = true

        init(variable: String) {
            self.variable = variable
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
            guard node.baseName.text == variable, node.argumentNames == nil else {
                return .visitChildren
            }
            guard let member = node.parent?.as(MemberAccessExprSyntax.self), member.base?.id == node.id else {
                isSettingsOnly = false
                return .skipChildren
            }
            let name = member.declName.baseName.text
            if settingsMembers.contains(name) {
                return .skipChildren
            }
            if !readMembers.contains(name) || !SettingsLoop.isRead(member) {
                isSettingsOnly = false
            }
            return .skipChildren
        }
    }

    /// Operators whose operands a manifest only reads: comparison, pattern match, logic,
    /// nil-coalescing and concatenation.
    static let readingOperators: Set<String> = [
        "==", "!=", "<", ">", "<=", ">=", "===", "!==", "~=", "&&", "||", "??", "+",
    ]

    /// E85: whether `member` is only read where it stands: a call or subscript argument (without
    /// `&`), an interpolated value, a `switch` subject, an initializer value (`let t = x.type`,
    /// `if case .test = x.type`), an array element, or an operand of a sequence whose operators
    /// next to it are ``readingOperators`` or a ternary (or that has `=` or `+=` on its left).
    /// Anything else may change it: an assignment target, a tuple element (`(x.name, y) = …`), a
    /// prefix, postfix or custom operator's operand (which may be `inout`), or the receiver of a
    /// further member access, call, subscript or unwrap.
    static func isRead(_ member: MemberAccessExprSyntax) -> Bool {
        guard let parent = member.parent else {
            return false
        }
        if let argument = parent.as(LabeledExprSyntax.self) {
            guard let owner = argument.parent?.parent else {
                return false
            }
            return owner.is(FunctionCallExprSyntax.self) || owner.is(SubscriptCallExprSyntax.self)
                || owner.is(ExpressionSegmentSyntax.self)
        }
        if let switchExpression = parent.as(SwitchExprSyntax.self) {
            return switchExpression.subject.id == member.id
        }
        if parent.is(InitializerClauseSyntax.self) || parent.is(ArrayElementSyntax.self) {
            return true
        }
        guard let list = parent.as(ExprListSyntax.self), list.parent?.is(SequenceExprSyntax.self) == true else {
            return false
        }
        let elements = Array(list)
        guard let index = elements.firstIndex(where: { $0.id == member.id }) else {
            return false
        }
        let before = index > 0 ? elements[index - 1] : nil
        let after = index + 1 < elements.count ? elements[index + 1] : nil
        let readsBefore = before.map { isReadingOperator($0) || isAssignmentFrom($0) } ?? true
        return readsBefore && (after.map(isReadingOperator) ?? true)
    }

    private static func isReadingOperator(_ element: ExprSyntax) -> Bool {
        if element.is(UnresolvedTernaryExprSyntax.self) {
            return true
        }
        return element.as(BinaryOperatorExprSyntax.self).map { readingOperators.contains($0.operator.text) } ?? false
    }

    /// `=` or `+=`, whose right-hand operand is read.
    private static func isAssignmentFrom(_ element: ExprSyntax) -> Bool {
        element.is(AssignmentExprSyntax.self) || element.as(BinaryOperatorExprSyntax.self)?.operator.text == "+="
    }
}

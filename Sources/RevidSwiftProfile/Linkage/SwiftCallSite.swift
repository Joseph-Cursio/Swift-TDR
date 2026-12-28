import SwiftSyntax

/// E123 (#40): a call that may be of a test, as far as its text shows.
struct SwiftCallSite: Hashable, Sendable {
    /// What the called name stands beside.
    enum Receiver: Hashable, Sendable {
        /// Nothing: `inner(1)`.
        case bare
        /// `self.inner(1)` or `Self.inner(1)`.
        case ownType
        /// `super.testInner()`.
        case superclass
        /// A type, or a value just made of it: `Suite().inner(1)`, `Outer.Suite.inner(1)`, by the type's dotted path.
        case type(String)

        var isNamedType: Bool {
            if case .type = self { true } else { false }
        }

        /// `nil` for a member of any other value, whose type the text doesn't tell.
        init?(_ expression: ExprSyntax) {
            let value = Self.unwrapped(expression)
            let base = value.as(FunctionCallExprSyntax.self).map { Self.made(by: $0) } ?? value
            if base.is(SuperExprSyntax.self) {
                self = .superclass
            } else if let word = base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind,
                      word == .keyword(.self) || word == .keyword(.Self) {
                self = .ownType
            } else if let path = Self.path(base) {
                self = .type(path)
            } else {
                return nil
            }
        }

        /// The type that `Suite()` or `Suite.init()` makes a value of.
        private static func made(by call: FunctionCallExprSyntax) -> ExprSyntax {
            guard let member = call.calledExpression.as(MemberAccessExprSyntax.self), let type = member.base,
                  member.declName.baseName.tokenKind == .keyword(.`init`) else {
                return call.calledExpression
            }
            return type
        }

        /// `Suite()` in `(try Suite())`, `self` in `self?` and `self!`.
        private static func unwrapped(_ expression: ExprSyntax) -> ExprSyntax {
            let elements = expression.as(TupleExprSyntax.self)?.elements
            let inside = elements?.count == 1 ? elements?.first?.expression : nil
            let marked = expression.as(TryExprSyntax.self)?.expression
                ?? expression.as(AwaitExprSyntax.self)?.expression
                ?? expression.as(OptionalChainingExprSyntax.self)?.expression
                ?? expression.as(ForceUnwrapExprSyntax.self)?.expression
            return (inside ?? marked).map(unwrapped) ?? expression
        }

        /// `Outer.Suite`, without generic arguments; `nil` for anything but names and dots.
        private static func path(_ expression: ExprSyntax) -> String? {
            if let generic = expression.as(GenericSpecializationExprSyntax.self) {
                return path(generic.expression)
            }
            if let token = expression.as(DeclReferenceExprSyntax.self)?.baseName, case .identifier = token.tokenKind {
                return token.text
            }
            guard let member = expression.as(MemberAccessExprSyntax.self), let outer = member.base.flatMap(path) else {
                return nil
            }
            return outer + "." + member.declName.baseName.text
        }
    }

    var name: String
    var receiver: Receiver
    /// The types the call is written in.
    var scope: SwiftLexicalScope
    var call: BareCall
}

import SwiftSyntax

/// D21: who can name a type, a protocol or a typealias, widest last.
enum TypeAccess: Int, Comparable {
    /// `private` or `fileprivate`.
    case file
    /// `internal`: other targets need an `@testable import`.
    case module
    /// `package`, `public` or `open`.
    case package

    /// The declaration's own modifier; without one, that of the extension it is a member of.
    init(_ node: some WithModifiersSyntax) {
        self = Self(node.modifiers) ?? Self.enclosingExtension(of: node).flatMap { Self($0.modifiers) } ?? .module
    }

    private init?(_ modifiers: DeclModifierListSyntax) {
        for modifier in modifiers where modifier.detail == nil {
            switch modifier.name.tokenKind {
            case .keyword(.private), .keyword(.fileprivate):
                self = .file

            case .keyword(.internal):
                self = .module

            case .keyword(.package), .keyword(.public), .keyword(.open):
                self = .package

            default:
                continue
            }
            return
        }
        return nil
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    private static func enclosingExtension(of node: some SyntaxProtocol) -> ExtensionDeclSyntax? {
        var parent = node.parent
        while let current = parent, current.asProtocol(DeclGroupSyntax.self) == nil {
            parent = current.parent
        }
        return parent?.as(ExtensionDeclSyntax.self)
    }
}

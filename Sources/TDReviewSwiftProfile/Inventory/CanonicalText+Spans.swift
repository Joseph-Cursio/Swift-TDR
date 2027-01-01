import SwiftParser
import SwiftSyntax

/// The token runs ``CanonicalText`` reads as one piece (D12, D13).
extension CanonicalText {
    /// The last token of the outermost member literal (`.small`, `Size.small`, D13) that starts
    /// at `token`, if any.
    static func memberLiteral(startingAt token: TokenSyntax) -> TokenSyntax? {
        var node = token.parent
        var found: ExprSyntax?
        while let current = node, current.firstToken(viewMode: .sourceAccurate)?.id == token.id {
            if let expression = current.as(ExprSyntax.self), SyntaxQueries.isMemberLiteral(expression) {
                found = expression
            }
            node = current.parent
        }
        return found?.lastToken(viewMode: .sourceAccurate)
    }

    /// The closure signature whose first token is `token`, if any.
    static func closureSignature(startingAt token: TokenSyntax) -> ClosureSignatureSyntax? {
        var node = token.parent
        while let current = node, current.firstToken(viewMode: .sourceAccurate)?.id == token.id {
            if let signature = current.as(ClosureSignatureSyntax.self) {
                return signature
            }
            node = current.parent
        }
        return nil
    }

    /// A run of tokens starting at `token` that reads as one piece (or as nothing), with its
    /// last token: a whole string literal; with `abstractsLiterals`, a member literal (D13:
    /// `.small` and `Size.small` are input literals too); with locals, a closure signature
    /// (D12: closure parameters read as their positions, so the signature that names them,
    /// `value in` or `(a: Int, b) -> Bool in`, is left out).
    static func span(
        startingAt token: TokenSyntax,
        hasLocals: Bool,
        abstractsLiterals: Bool
    ) -> (String?, TokenSyntax)? {
        if let (piece, last) = wholeLiteral(startingAt: token, abstractsLiterals: abstractsLiterals) {
            return (piece, last)
        }
        if abstractsLiterals, let last = memberLiteral(startingAt: token) {
            return (LocalBindingTable.literalPlaceholder, last)
        }
        if hasLocals, let last = closureSignature(startingAt: token)?.lastToken(viewMode: .sourceAccurate) {
            return (nil, last)
        }
        return nil
    }

    /// A string literal without interpolation (by content), or with `abstractsLiterals` a
    /// string literal without interpolation or a regex literal (as the placeholder), starting at
    /// `token`; with its last token. An interpolated string is read token by token, so its
    /// interpolations keep their expressions (D12).
    static func wholeLiteral(
        startingAt token: TokenSyntax,
        abstractsLiterals: Bool
    ) -> (String, TokenSyntax)? {
        guard let parent = token.parent,
              parent.is(StringLiteralExprSyntax.self) || parent.is(RegexLiteralExprSyntax.self),
              token.id == parent.firstToken(viewMode: .sourceAccurate)?.id,
              let last = parent.lastToken(viewMode: .sourceAccurate) else {
            return nil
        }
        if let string = parent.as(StringLiteralExprSyntax.self),
           string.segments.contains(where: { $0.is(ExpressionSegmentSyntax.self) }) {
            return nil
        }
        if abstractsLiterals {
            return (LocalBindingTable.literalPlaceholder, last)
        }
        guard let value = parent.as(StringLiteralExprSyntax.self)?.representedLiteralValue else {
            return nil
        }
        return (quoted(value), last)
    }
}

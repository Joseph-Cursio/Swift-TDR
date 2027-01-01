import SwiftSyntax
import TDReviewCore

/// One function a type or file declares, as ``SwiftCalledTests`` looks it up (E123).
struct SwiftFunctionPlace: Hashable, Sendable {
    var name: String
    /// The types it is declared in.
    var scope: SwiftLexicalScope
    /// From its first token, attributes included, as the inventory has a test's.
    var span: LineSpan
    var signature: MemberSignature
    /// ``SwiftLexicalScope/isFilePrivate(_:)``.
    var isFilePrivate: Bool

    init(_ function: FunctionDeclSyntax, in scope: SwiftLexicalScope, converter: SourceLocationConverter) {
        name = SwiftDeclarationVisitor.plain(function.name)
        self.scope = scope
        let start = converter.location(for: function.positionAfterSkippingLeadingTrivia).line
        let end = converter.location(for: function.endPositionBeforeTrailingTrivia).line
        span = LineSpan(start: start, end: max(start, end))
        signature = MemberSignature(function)
        isFilePrivate = scope.isFilePrivate(function.modifiers)
    }
}

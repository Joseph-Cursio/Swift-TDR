import TDReviewCore

/// One named declaration of a Swift file and the lines it spans (§11.1 `changed_symbols`, E44).
struct SwiftDeclaration: Hashable, Sendable {
    var symbol: ChangedSymbol
    /// From the declaration's first token (attributes included, doc comment not) to its last.
    var span: LineSpan
    /// How many types or extensions enclose it: 0 at file scope.
    var depth: Int
}

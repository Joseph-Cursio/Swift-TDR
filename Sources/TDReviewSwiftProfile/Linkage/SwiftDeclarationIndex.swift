import SwiftParser
import SwiftSyntax
import TDReviewCore

/// §11.1 `changed_symbols`, E44: the line spans of a Swift file's named declarations (func,
/// init named by its type, subscript, var/let with their accessors, enum case, typealias,
/// types, extension members with the extended type as container, operators), read with
/// SwiftSyntax and never compiled (NFR-8).
struct SwiftDeclarationIndex: Hashable, Sendable {
    /// In source order.
    var declarations: [SwiftDeclaration]
    /// E87: the lines holding part of a token (code, not only comments or whitespace, so a line
    /// inside a block comment is not one).
    var codeLines: Set<Int>

    init(source: String) {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        let visitor = SwiftDeclarationVisitor(converter: converter)
        visitor.walk(tree)
        declarations = visitor.declarations
        var lines: Set<Int> = []
        var openQuote: Int?
        for token in tree.tokens(viewMode: .sourceAccurate) where token.trimmedLength.utf8Length > 0 {
            let start = token.positionAfterSkippingLeadingTrivia
            // The last byte of the token's text: a multi-line string segment ends with its newline.
            let last = AbsolutePosition(utf8Offset: token.endPositionBeforeTrailingTrivia.utf8Offset - 1)
            let first = converter.location(for: start).line
            lines.formUnion(first...max(first, converter.location(for: last).line))
            // Every line of a multi-line string literal is code, blank ones included.
            if token.tokenKind == .multilineStringQuote {
                if let opened = openQuote {
                    lines.formUnion(opened...max(opened, first))
                    openQuote = nil
                } else {
                    openQuote = first
                }
            }
        }
        codeLines = lines
    }

    /// E87: whether `line` holds only comments or whitespace.
    func isTriviaOnly(_ line: Int) -> Bool {
        !codeLines.contains(line)
    }

    /// E87: the lines of `span` that hold code, in order; none for `nil`.
    func codeLines(in span: LineSpan?) -> [Int] {
        span.map { ($0.start...$0.end).filter(codeLines.contains) } ?? []
    }

    /// E44: the innermost declarations whose span holds `line`. A line between members is
    /// held by the type alone; a file-scope line by nothing. Siblings sharing the line (`case a,
    /// b`) are all returned.
    func innermost(containing line: Int) -> [SwiftDeclaration] {
        innermost { $0.span.start <= line && line <= $0.span.end }
    }

    /// E44: the innermost declarations around an insertion between lines `point` and
    /// `point + 1`: those whose span holds both lines. An insertion after a member's last line
    /// is held by the enclosing type, at the top of the file by nothing.
    func innermost(aroundInsertionAfter point: Int) -> [SwiftDeclaration] {
        innermost { $0.span.start <= point && point + 1 <= $0.span.end }
    }

    private func innermost(where holds: (SwiftDeclaration) -> Bool) -> [SwiftDeclaration] {
        let holding = declarations.filter(holds)
        guard let depth = holding.map(\.depth).max() else {
            return []
        }
        return holding.filter { $0.depth == depth }
    }
}

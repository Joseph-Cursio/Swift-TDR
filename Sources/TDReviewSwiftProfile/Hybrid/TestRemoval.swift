import Foundation
import SwiftParser
import SwiftSyntax
import TDReviewCore

/// E145: leaves tests out of a file. A test's whole declaration, attributes included, becomes blanks: every other
/// character of the file, and so every other line and column, stays as written.
enum TestRemoval {
    /// The tests among `tests` that hold the diagnostics on `lines`; `nil` when a line is in none of them, so that
    /// leaving tests out can't help.
    static func holders(of lines: Set<Int>, in tests: [RepairTest]) -> Set<LineSpan>? {
        var spans: Set<LineSpan> = []
        for line in lines {
            let holding = tests.map(\.span).filter { $0.start <= line && line <= $0.end }
            guard !holding.isEmpty else { return nil }
            spans.formUnion(holding)
        }
        return spans
    }

    /// `source` without the functions declared on exactly the lines of each of `spans`; `nil` when one of the spans
    /// has no such function, or one that overrides another: without it, the inherited test would run under its name.
    static func text(_ source: String, leavingOut spans: Set<LineSpan>) -> String? {
        let tree = Parser.parse(source: source)
        let finder = FunctionFinder(SourceLocationConverter(fileName: "", tree: tree), spans: spans)
        finder.walk(tree)
        guard finder.found == spans, !finder.hasOverride else { return nil }
        var bytes = Array(source.utf8)
        for range in finder.ranges {
            for index in range where bytes[index] != UInt8(ascii: "\n") && bytes[index] != UInt8(ascii: "\r") {
                bytes[index] = UInt8(ascii: " ")
            }
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private final class FunctionFinder: SyntaxVisitor {
        let converter: SourceLocationConverter
        let spans: Set<LineSpan>
        var found: Set<LineSpan> = []
        var ranges: [Range<Int>] = []
        var hasOverride = false

        init(_ converter: SourceLocationConverter, spans: Set<LineSpan>) {
            self.converter = converter
            self.spans = spans
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            let (start, end) = (node.positionAfterSkippingLeadingTrivia, node.endPositionBeforeTrailingTrivia)
            let span = LineSpan(start: converter.location(for: start).line, end: converter.location(for: end).line)
            guard spans.contains(span) else { return .visitChildren }
            found.insert(span)
            hasOverride = hasOverride || node.modifiers.contains { $0.name.tokenKind == .keyword(.override) }
            ranges.append(start.utf8Offset..<end.utf8Offset)
            return .skipChildren
        }
    }
}

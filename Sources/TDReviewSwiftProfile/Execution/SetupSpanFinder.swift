import SwiftParser
import SwiftSyntax
import TDReviewCore

/// NO-3: the setup code of a test file, where a failure reads `setup`: every initializer
/// (suite `init`s and fixture types alike) and every XCTest `setUp` / `setUpWithError`
/// override (E8).
public enum SetupSpanFinder {
    /// Setup spans of `source`, sorted by start line.
    public static func spans(in source: String) -> [LineSpan] {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        let visitor = Visitor(converter: converter)
        visitor.walk(tree)
        return visitor.spans.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    /// XCTest's per-test setup methods.
    static let setUpNames: Set<String> = ["setUp", "setUpWithError"]

    private final class Visitor: SyntaxVisitor {
        let converter: SourceLocationConverter
        var spans: [LineSpan] = []

        init(converter: SourceLocationConverter) {
            self.converter = converter
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node)
            return .visitChildren
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            if SetupSpanFinder.setUpNames.contains(node.name.text), node.signature.parameterClause.parameters.isEmpty {
                record(node)
            }
            return .visitChildren
        }

        private func record(_ node: some SyntaxProtocol) {
            let start = node.startLocation(converter: converter, afterLeadingTrivia: true).line
            let end = node.endLocation(converter: converter, afterTrailingTrivia: false).line
            spans.append(LineSpan(start: start, end: max(start, end)))
        }
    }
}

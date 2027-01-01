import SwiftParser
import SwiftSyntax
import TDReviewCore

/// EX-4, SW-11: the context of a test, where a diagnostic makes the test DNC(unit) rather than
/// DNC(collateral): the innermost type around it, its declaration and attribute lines (a
/// `@Suite` argument), its stored properties, initialisers and XCTest `setUp` methods.
/// Other members (helper functions, sibling tests, nested types) are not context.
enum DNCContextFinder {
    /// The context spans of the declaration starting on `line` in `source`, sorted; empty for a
    /// test at file scope.
    static func context(ofTestAt line: Int, in source: String) -> [LineSpan] {
        let tree = Parser.parse(source: source)
        let converter = SourceLocationConverter(fileName: "", tree: tree)
        let visitor = TypeVisitor(converter: converter)
        visitor.walk(tree)
        let enclosing = visitor.types
            .filter { $0.range.start < line && line <= $0.range.end }
            .min { ($0.range.end - $0.range.start) < ($1.range.end - $1.range.start) }
        guard let enclosing else {
            return []
        }
        // A test in an extension also has the context of the extended type's declaration in
        // the same file (its stored properties live there).
        let extended = enclosing.isExtension
            ? visitor.types.filter { !$0.isExtension && $0.name == enclosing.name } : []
        return (enclosing.context + extended.flatMap(\.context)).sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    struct TypeScope {
        var name: String
        var isExtension: Bool
        var range: LineSpan
        var context: [LineSpan]
    }

    private final class TypeVisitor: SyntaxVisitor {
        let converter: SourceLocationConverter
        var types: [TypeScope] = []

        init(converter: SourceLocationConverter) {
            self.converter = converter
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name.text, members: node.memberBlock)
        }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name.text, members: node.memberBlock)
        }

        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name.text, members: node.memberBlock)
        }

        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name.text, members: node.memberBlock)
        }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = node.extendedType.trimmedDescription.split(separator: ".").last.map(String.init) ?? ""
            return record(node, name: name, members: node.memberBlock, isExtension: true)
        }

        private func record(
            _ node: some SyntaxProtocol, name: String, members: MemberBlockSyntax, isExtension: Bool = false
        ) -> SyntaxVisitorContinueKind {
            let range = span(node)
            let headerEnd = members.leftBrace.startLocation(converter: converter).line
            var context = [LineSpan(start: range.start, end: max(range.start, headerEnd))]
            for member in members.members {
                let decl = member.decl
                if let variable = decl.as(VariableDeclSyntax.self), Self.isStoredInstanceProperty(variable) {
                    context.append(span(decl))
                } else if decl.is(InitializerDeclSyntax.self) {
                    context.append(span(decl))
                } else if let function = decl.as(FunctionDeclSyntax.self),
                          SetupSpanFinder.setUpNames.contains(function.name.text),
                          function.signature.parameterClause.parameters.isEmpty {
                    context.append(span(function))
                }
            }
            types.append(TypeScope(name: name, isExtension: isExtension, range: range, context: context))
            return .visitChildren
        }

        /// A stored instance property: not `static` / `class`, and no getter (observers allowed).
        static func isStoredInstanceProperty(_ variable: VariableDeclSyntax) -> Bool {
            let isStatic = variable.modifiers.contains { ["static", "class"].contains($0.name.text) }
            let isComputed = variable.bindings.contains { binding in
                switch binding.accessorBlock?.accessors {
                case .getter:
                    true

                case .accessors(let list):
                    list.contains { !["willSet", "didSet"].contains($0.accessorSpecifier.text) }

                case nil:
                    false
                }
            }
            return !isStatic && !isComputed
        }

        private func span(_ node: some SyntaxProtocol) -> LineSpan {
            let start = node.startLocation(converter: converter, afterLeadingTrivia: true).line
            let end = node.endLocation(converter: converter, afterTrailingTrivia: false).line
            return LineSpan(start: start, end: max(start, end))
        }
    }
}

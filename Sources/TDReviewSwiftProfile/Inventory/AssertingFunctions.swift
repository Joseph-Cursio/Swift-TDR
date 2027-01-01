import SwiftSyntax
import TDReviewCore

/// E139: the functions of a test target that hold an assertion TD-Review recognises by its form, at file scope or in
/// any type, by name. A statement that calls one is a check of the test that calls it, whatever the function is called.
struct AssertingFunctions {
    private var byName: [String: AssertingFunction] = [:]

    init(files: [(path: String, tree: SourceFileSyntax)]) {
        var texts: [String: [String]] = [:]
        for file in files {
            let visitor = FunctionVisitor(viewMode: .sourceAccurate)
            visitor.walk(file.tree)
            for function in visitor.functions {
                byName[function.name, default: AssertingFunction(files: [], textHash: "")].files.append(file.path)
                texts[function.name, default: []].append(function.text)
            }
        }
        for (name, declared) in texts {
            byName[name]?.textHash = ContentHash.sha256(declared.sorted().joined(separator: "\n"))
        }
    }

    /// Those that `names` mentions, without the ones in `folded`, whose bodies the tests fold (E106).
    func named(in names: Set<String>, except folded: some Collection<String>) -> [String: AssertingFunction] {
        byName.filter { names.contains($0.key) && !folded.contains($0.key) }
    }

    /// A function declared inside another one is part of that one's body.
    private final class FunctionVisitor: SyntaxVisitor {
        var functions: [(name: String, text: String)] = []

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            if let body = node.body, SyntaxQueries.contains(in: body, where: AssertionRecognizer.isRecognisedByForm) {
                let unnamed = node.with(\.name, .identifier("_"))
                functions.append((SwiftDeclarationVisitor.plain(node.name), BodyHasher.normalisedText(unnamed)))
            }
            return .skipChildren
        }

        override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }
    }
}

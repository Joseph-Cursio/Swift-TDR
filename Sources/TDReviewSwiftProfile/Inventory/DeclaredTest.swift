import SwiftSyntax

/// E106: the syntax of one declared test, kept until classification knows which assertion helpers
/// both revisions fold into it (``ModuleScan``).
struct DeclaredTest {
    var function: FunctionDeclSyntax
    var body: CodeBlockSyntax
}

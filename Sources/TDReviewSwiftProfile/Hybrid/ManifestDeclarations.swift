import SwiftSyntax

/// E91 (SW-9): the names a manifest declares whose use can run the manifest's own code, read so
/// that ``DependencyStatements`` never leaves out a statement that calls into it. A function
/// (`func local()`, `func Local()`), a type (`enum Deps`, whose members, initializer or static
/// stored properties run code when used), a computed or wrapped file-scope variable, every member
/// of a type or extension (`Deps.local()`, `.local()`, an `append` overload on `Array`), an
/// operator function (`+=`) and a subscript. A stored file-scope variable is not one: a manifest
/// is top-level code, so its initializer ran at the declaration, which is compared as outside code
/// whatever reads it afterwards.
struct ManifestDeclarations: Sendable {
    /// Names a bare reference (`Local()`, `Deps`, `computed`) may resolve to.
    var bareNames: Set<String> = []
    /// Names a member reference (`Deps.local`, `.local()`, `x.append`) may resolve to.
    var memberNames: Set<String> = []
    /// Operators the manifest declares a function for.
    var operators: Set<String> = []
    /// The manifest declares a subscript.
    var declaresSubscript = false

    init(_ tree: SourceFileSyntax) {
        let collector = ManifestDeclarationCollector()
        collector.walk(tree)
        self = collector.declarations
    }

    /// No declarations: the collector's starting point.
    init() {
        // Every set starts empty.
    }

    /// The name as written, without backticks.
    static func name(_ token: TokenSyntax) -> String {
        token.text.filter { $0 != "`" }
    }
}

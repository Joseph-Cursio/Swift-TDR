import RevidCore
import SwiftSyntax

/// SW-14: one support declaration of a test target as the context hash reads it: where it
/// sits, the names it declares, its trivia-stripped text (the ``SupportItem`` text) and what
/// it refers to.
struct ContextDeclaration {
    enum Role: Equatable {
        /// `setUp` / `tearDown` (sync, async or throwing; instance or XCTest's class-level
        /// `class func setUp()` / `tearDown()`), `invokeTest`, `init`, `deinit`.
        case lifecycle
        /// A stored instance property of a type.
        case storedProperty
        /// A suite's attribute list and inheritance clause (``SupportItem/Kind/suiteAttributes``).
        case attributes
        /// Anything else: reached only by name.
        case other
    }

    /// D9 (#42): who can see the declaration.
    enum Visibility: Equatable {
        /// The target, as far as its type is seen.
        case target
        /// Its own file: `private` or `fileprivate`.
        case file
        /// Its own file, and declared in an extension: any file can give the type a member of this name.
        case fileInExtension
    }

    var file: String
    var suitePath: [String]
    var names: [String]
    var text: String
    var role: Role
    var visibility = Visibility.target
    /// SW-10 (#48): another module of the package sees it without `@testable`.
    var isExported = false
    /// D9 (#48): a function's; `nil` for anything else.
    var signature: MemberSignature?
    var references: ContextReferences

    /// The context members this declaration contributes (``ContextMember``).
    var members: [String] {
        role == .attributes
            ? [ContextMember.attributes(suitePath: suitePath)]
            : names.map { ContextMember.declaration(suitePath: suitePath, name: $0) }
    }

    /// SW-14, CL-2: the names a support declaration declares, sorted.
    static func declaredNames(of node: some SyntaxProtocol) -> [String] {
        let syntax = Syntax(node)
        var declared: [String] = []
        if let variable = syntax.as(VariableDeclSyntax.self) {
            declared = variable.bindings.flatMap { binding in
                binding.pattern.tokens(viewMode: .sourceAccurate)
                    .filter(isIdentifier)
                    .map(SwiftDeclarationVisitor.plain)
            }
        } else if let cases = syntax.as(EnumCaseDeclSyntax.self) {
            declared = cases.elements.map { SwiftDeclarationVisitor.plain($0.name) }
        } else if let name = singleName(of: syntax) {
            declared = [name]
        }
        return Array(Set(declared)).sorted()
    }

    /// The one name of a declaration that declares a single name.
    private static func singleName(of syntax: Syntax) -> String? {
        if syntax.is(InitializerDeclSyntax.self) { return "init" }
        if syntax.is(DeinitializerDeclSyntax.self) { return "deinit" }
        if syntax.is(SubscriptDeclSyntax.self) { return "subscript" }
        let token = syntax.as(FunctionDeclSyntax.self)?.name
            ?? syntax.as(TypeAliasDeclSyntax.self)?.name
            ?? syntax.as(ProtocolDeclSyntax.self)?.name
            ?? syntax.as(OperatorDeclSyntax.self)?.name
            ?? syntax.as(MacroDeclSyntax.self)?.name
            ?? syntax.as(PrecedenceGroupDeclSyntax.self)?.name
        return token.map(SwiftDeclarationVisitor.plain)
    }

    /// SW-14: the role of a support declaration inside a type (`inType`), or `.other`.
    static func role(of node: some SyntaxProtocol, inType: Bool) -> Role {
        guard inType else { return .other }
        let syntax = Syntax(node)
        if syntax.is(InitializerDeclSyntax.self) || syntax.is(DeinitializerDeclSyntax.self) {
            return .lifecycle
        }
        // SW-14: a `class` / `static` setUp or tearDown is a member too: XCTest runs the
        // class-level pair around every test of the class, and no test body names it (E78).
        if let function = syntax.as(FunctionDeclSyntax.self),
           TestSyntax.lifecycleMethods.contains(function.name.text) {
            return .lifecycle
        }
        if let variable = syntax.as(VariableDeclSyntax.self), isStoredInstanceProperty(variable) {
            return .storedProperty
        }
        return .other
    }

    /// D9 (#42): who sees a support declaration; `modifiers` are those of the extension it sits in, if it sits in one.
    static func visibility(
        of node: some SyntaxProtocol, inExtension modifiers: DeclModifierListSyntax?
    ) -> Visibility {
        let own = Syntax(node).asProtocol(WithModifiersSyntax.self)?.modifiers
        guard [own, modifiers].compactMap(\.self).contains(where: TestSyntax.isFilePrivate) else { return .target }
        return modifiers == nil ? .file : .fileInExtension
    }

    /// SW-10 (#48): the same for ``isExported``. An extension's `public` is its members' unless they say otherwise.
    static func isExported(_ node: some SyntaxProtocol, inExtension modifiers: DeclModifierListSyntax?) -> Bool {
        guard let own = Syntax(node).asProtocol(WithModifiersSyntax.self)?.modifiers else { return false }
        let isNarrower = own.contains { $0.name.text == "internal" } || TestSyntax.isFilePrivate(own)
        return TestSyntax.isExported(own) || !isNarrower && modifiers.map(TestSyntax.isExported) ?? false
    }

    private static func isIdentifier(_ token: TokenSyntax) -> Bool {
        if case .identifier = token.tokenKind { return true }
        return false
    }

    /// Not `static` / `class`, and no getter (observers allowed).
    private static func isStoredInstanceProperty(_ variable: VariableDeclSyntax) -> Bool {
        let isStatic = variable.modifiers.contains { ["static", "class"].contains($0.name.text) }
        let isComputed = variable.bindings.contains { binding in
            switch binding.accessorBlock?.accessors {
            case .getter:
                true

            case let .accessors(list):
                list.contains { !["willSet", "didSet"].contains($0.accessorSpecifier.text) }

            case nil:
                false
            }
        }
        return !isStatic && !isComputed
    }
}

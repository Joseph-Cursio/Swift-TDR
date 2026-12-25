import SwiftSyntax

/// Declaration-level questions shared by the type indexer and the declaration visitor
/// (SW-12, D6, D21).
enum TestSyntax {
    /// D6: XCTest lifecycle methods are support, never undiscovered tests.
    static let lifecycleMethods: Set<String> = [
        "setUp", "tearDown", "setUpWithError", "tearDownWithError", "invokeTest",
    ]

    /// D4: methods whose `XCTSkip` / `XCTExpectFailure` reach every test of the type.
    static let setUpMethods: Set<String> = ["setUp", "setUpWithError"]

    /// The `@Test` attribute of a function, if any.
    static func testAttribute(of node: FunctionDeclSyntax) -> AttributeSyntax? {
        attribute(named: ["Test", "Testing.Test"], in: node.attributes)
    }

    /// The `@Suite` attribute of a type, if any.
    static func suiteAttribute(in attributes: AttributeListSyntax) -> AttributeSyntax? {
        attribute(named: ["Suite", "Testing.Suite"], in: attributes)
    }

    /// D9: a type's attributes as token text, without `@Suite`'s display name, which is not a change (D7), and without
    /// a `@Suite` that gives nothing else: a type with tests is a suite either way.
    static func attributesText(_ attributes: AttributeListSyntax) -> String {
        let suite = suiteAttribute(in: attributes)
        let texts = attributes.compactMap { element -> String? in
            guard let suite, element.id == suite.id else { return BodyHasher.normalisedText(element) }
            guard case let .argumentList(arguments) = suite.arguments, let first = arguments.first else { return nil }
            let isNamed = first.label == nil && first.expression.is(StringLiteralExprSyntax.self)
            let traits = arguments.dropFirst(isNamed ? 1 : 0).map { BodyHasher.normalisedText($0) }
            let name = BodyHasher.normalisedText(suite.attributeName)
            return traits.isEmpty ? nil : "@ \(name) ( \(traits.joined(separator: " ")) )"
        }
        return texts.joined(separator: " ")
    }

    static func attribute(named names: Set<String>, in attributes: AttributeListSyntax) -> AttributeSyntax? {
        attributes.lazy
            .compactMap { $0.as(AttributeSyntax.self) }
            .first { names.contains($0.attributeName.trimmedDescription) }
    }

    /// D9 (#42): `private` or `fileprivate`, not `private(set)`, which leaves the getter visible.
    static func isFilePrivate(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { ["private", "fileprivate"].contains($0.name.text) && $0.detail == nil }
    }

    /// SW-10: a module that imports the declaration's sees it, `package` being of the same package.
    static func isExported(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { ["public", "open", "package"].contains($0.name.text) && $0.detail == nil }
    }

    /// D15: an `@available` attribute in the list.
    static func hasAvailability(_ attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "available"
        }
    }

    /// D6: the member block declares an `@Test` function (not counting nested types).
    static func hasTestMembers(_ members: MemberBlockSyntax) -> Bool {
        let isNestedScope: (Syntax) -> Bool = { node in
            node.is(CodeBlockSyntax.self) || node.is(MemberBlockSyntax.self)
        }
        return SyntaxQueries.contains(in: members, skipping: isNestedScope) { node in
            guard let function = node.as(FunctionDeclSyntax.self) else {
                return false
            }
            return testAttribute(of: function) != nil
        }
    }

    /// `static` or `class` functions.
    static func isStatic(_ node: FunctionDeclSyntax) -> Bool {
        node.modifiers.contains { modifier in
            modifier.name.tokenKind == .keyword(.static) || modifier.name.tokenKind == .keyword(.class)
        }
    }

    /// SW-12: the shape of an XCTest test method: an instance method named `test*` with no
    /// parameters. Whether its type is an XCTest class is decided module-wide (D21).
    static func hasXCTestMethodShape(_ node: FunctionDeclSyntax) -> Bool {
        node.name.text.hasPrefix("test")
            && node.signature.parameterClause.parameters.isEmpty
            && !isStatic(node)
    }

    /// The type path an extension extends: `["A", "B"]` for `extension A.B`.
    static func extendedPath(_ node: ExtensionDeclSyntax) -> [String] {
        node.extendedType.trimmedDescription.split(separator: ".").map(String.init)
    }
}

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

    static func attribute(named names: Set<String>, in attributes: AttributeListSyntax) -> AttributeSyntax? {
        attributes.lazy
            .compactMap { $0.as(AttributeSyntax.self) }
            .first { names.contains($0.attributeName.trimmedDescription) }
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

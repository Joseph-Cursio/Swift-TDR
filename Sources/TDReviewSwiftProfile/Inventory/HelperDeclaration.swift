import SwiftSyntax
import TDReviewCore

/// E106: a function with a body declared directly in a test suite type (an XCTest class or a
/// Swift Testing suite) or in an extension of it, the raw material ``AssertionHelperQualifier``
/// reads. Every one is also a D9 support item with the same text.
struct HelperDeclaration {
    var suitePath: [String]
    /// The base name, without backticks.
    var name: String
    var file: String
    var span: LineSpan
    var function: FunctionDeclSyntax
    var body: CodeBlockSyntax
    /// The support item's text: the trivia-stripped declaration after its `#if` chain (D9).
    var fullText: String
    /// What the declaration refers to (SW-14), for the callers' context once it is folded.
    var references: ContextReferences
    /// D6: a zero-parameter instance method of an XCTest class the runner does not discover.
    var isUndiscoveredXCTestCandidate: Bool
    /// D15: under `#if`, or `@available` on it, its type or an enclosing type.
    var isConfigDependentByPlacement: Bool
}

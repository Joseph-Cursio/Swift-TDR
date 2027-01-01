import SwiftParser
import SwiftSyntax
@testable import TDReviewSwiftProfile
import Testing

/// D12: whose recursion a function's own name inside its body is.
@Suite("A function's own name inside its body (D12)")
struct LocalBindingSelfReferenceTests {
    @Test("A nested function named like the function around it keeps its own recursion")
    func recursionUnderTheSameName() throws {
        let source = "func f() { func f(_ n: Int) { if n > 0 { f(n - 1) } }; f(3) }"
        let outer = try #require(
            Parser.parse(source: source).statements.first?.item.as(FunctionDeclSyntax.self)
        )
        let nested = try #require(outer.body?.statements.first?.item.as(FunctionDeclSyntax.self))
        #expect(Set(LocalBindingTable.resolve(in: outer).selfReferences.values) == [nested.id])
    }
}

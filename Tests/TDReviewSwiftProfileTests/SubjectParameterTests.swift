import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D12 (#119): the test's own parameters in a value compared with a fixed one.
@Suite("A test parameter in a compared value (D12)")
struct SubjectParameterTests {
    /// Another suite has properties of the same names, and production has globals of them.
    private static let others = """
    struct Other { let input = 1
    let text = 2 }
    func validate(_ s: String) -> [Int] { [] }
    func lint(_ s: String) -> [Int] { [] }
    """

    private static func change(
        _ parameters: String, _ base: String, _ head: String, renamed: String? = nil
    ) throws -> BodyComparison {
        func entry(_ parameters: String, _ body: String) throws -> InventoryEntry {
            let source = "import Testing\n@Test(arguments: [1]) func t(\(parameters)) {\n\(body)\n}"
            return try #require(SwiftTestInventory.snapshot(
                of: [SourceFile(path: BodyFixture.file, contents: source)]
            ).entries.first)
        }
        let files = [
            SourceFile(path: "Tests/AppTests/Other.swift", contents: others),
            SourceFile(path: "Sources/App/Globals.swift", contents: "let input = 1\nlet text = 2\n" + others),
        ]
        return SwiftBodyComparator(base: files, head: files)
            .compare(base: try entry(parameters, base), head: try entry(renamed ?? parameters, head))
    }

    @Test("Another parameter is another variable")
    func another() throws {
        let both = "_ one: Int, _ two: Int"
        #expect(try Self.change(both, "#expect(f(one) > 0)", "#expect(f(two) > 0)").direction == .changed)
        #expect(try Self.change(both, "#expect(f(\"one\") > 0)", "#expect(f(\"two\") > 0)").kind == .input)
        // A local that only holds it is the same one.
        #expect(try Self.change(
            both, "let held = one\nuse(held)\n#expect(f(one) > 0)", "let held = one\nuse(held)\n#expect(f(held) > 0)"
        ).kind == .structural)
    }

    @Test("A renamed one is the same, whatever else has both names", arguments: [
        ("#expect(f(input) > 0)", "#expect(f(text) > 0)"),
        ("#expect(f(input) > 0)", "log(text)\n#expect(f(text) > 0)"),
        ("let r = f(input)\n#expect(r == 1)", "let r = f(text)\nlog(r)\n#expect(r == 1)"),
        ("let r = f(input)\n#expect(r.ok)", "let r = f(text)\nlog(r)\n#expect(r.ok)"),
    ])
    func renamed(base: String, head: String) throws {
        #expect(try Self.change("_ input: Int", base, head, renamed: "_ text: Int").kind == .structural)
    }

    @Test("So is a closure, also where the package has functions of both names; a property of its name is none")
    func calledAndProperty() throws {
        let (old, new) = ("#expect(lint(s).n > 0)", "#expect(validate(s).n > 0)\nlog(s)")
        #expect(try Self.change("_ lint: Check", old, new, renamed: "_ validate: Check").kind == .structural)
        #expect(try Self.change(
            "_ input: Int", "#expect(f(self.input) > 0)", "#expect(f(self.text) > 0)"
        ).direction == .changed)
    }

    @Test("A member or an argument label that is spelled like one is not it", arguments: [
        ("#expect(box.first == 1)", "#expect(box.last == 1)"),
        ("let r = box.first\n#expect(r == 1)", "let r = box.last\n#expect(r == 1)"),
        ("#expect(make(first: 3).n == 1)", "#expect(make(last: 3).n == 1)"),
        // Also where a property of a suite has each name.
        ("#expect(make(input: 3).n == 1)", "#expect(make(text: 3).n == 1)"),
    ])
    func sameSpelling(base: String, head: String) throws {
        #expect(try Self.change("first: Int, last: Int", base, head).kind == .structural)
    }
}

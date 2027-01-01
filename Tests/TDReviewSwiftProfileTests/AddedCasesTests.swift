import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E138 (#58): what an edit of a written-out `arguments:` list says about the test.
@Suite("E138: cases added to a parameterised test")
struct AddedCasesTests {
    private static let path = "Tests/AppTests/T.swift"

    /// One test in a suite, with `support` beside it.
    struct Version: Sendable {
        var arguments: String
        var body = "#expect(half(n) >= 0)"
        var parameters = "n: Int"
        var traits = ""
        var support = ""
        var imports = "import App"

        var source: String {
            """
            import Testing
            \(imports)
            \(support)
            struct S {
                @Test(\(traits)arguments: \(arguments)) func f(\(parameters)) { \(body) }
            }
            """
        }
    }

    private static func row(_ base: Version, _ head: Version) throws -> ClassifiedRow {
        try #require(RevisionPairFixture.classifyFile(path, base: base.source, head: head.source).rows.first)
    }

    @Test("Every old case is still there: the edit is stricter, and still an edit of the input", arguments: [
        ("[1, 2]", "[0, 1, 2]", "n: Int", "1 case added (static)"),
        ("[1, 2]", "[9, 2, 1]", "n: Int", "1 case added (static)"),
        ("[1, 2]", "[1, 2, 2]", "n: Int", "1 case added (static)"),
        ("[(1, 2)]", "[(1, 2), (3, 4)]", "n: Int, m: Int", "1 case added (static)"),
        ("[1, 2], [3]", "[1, 2], [3, 4]", "n: Int, m: Int", "2 cases added (static)"),
        ("zip([1, 2], [3, 4])", "zip([1, 2, 5], [3, 4, 6])", "n: Int, m: Int", "1 case added (static)"),
        ("[Size.small]", "[Size.small, .large]", "n: Size", "1 case added (static)"),
    ])
    func added(base: String, head: String, parameters: String, annotation: String) throws {
        let row = try Self.row(
            Version(arguments: base, parameters: parameters), Version(arguments: head, parameters: parameters)
        )
        #expect(row.changeClass == .modifiedInput)
        #expect(row.direction == .stricter)
        #expect(row.caseDelta?.annotation == annotation)
    }

    @Test("The same cases in another order are a refactor")
    func reordered() throws {
        let row = try Self.row(Version(arguments: "[1, 2, 3]"), Version(arguments: "[3, 1, 2]"))
        #expect(row.changeClass == .modifiedStructural)
    }

    @Test("A case went, or can't be counted: the edit has no direction", arguments: [
        ("[1, 2, 2]", "[1, 2, 3]", "n: Int", "1 case added, 1 removed (static)"),
        ("[100, 200], [1, 2]", "[300, 400, 500], [1, 2]", "n: Int, m: Int", "6 cases added, 4 removed (static)"),
        ("zip([1, 2], [3, 4])", "zip([0, 1, 2], [3, 4, 5])", "n: Int, m: Int", "3 cases added, 2 removed (static)"),
        ("[1, 2]", "[1.0, 2, 3]", "n: Double", "2 cases added, 1 removed (static)"),
        ("1...3", "1...9", "n: Int", "case delta: not static"),
        ("[1, 2]", "[1, 2] + more", "n: Int", "case delta: not static"),
        ("[1, 2]", "[1, 2, 3] as Set", "n: Int", "case delta: not static"),
    ])
    func lost(base: String, head: String, parameters: String, annotation: String) throws {
        let row = try Self.row(
            Version(arguments: base, parameters: parameters), Version(arguments: head, parameters: parameters)
        )
        #expect(row.changeClass == .modifiedInput)
        #expect(row.direction == nil)
        #expect(row.caseDelta?.annotation == annotation)
    }

    /// Each of these can make the old cases check nothing, and each was quiet in a trial version.
    @Test("An added case says nothing when something else about the test changed", arguments: [
        Version(arguments: "[1, 2, 3]", parameters: "n: UInt8"),
        Version(arguments: "[1, 2, 3]", traits: ".never, "),
        Version(arguments: "[1, 2, 3]", body: "#expect(other(n) >= 0)"),
        Version(arguments: "[1, 2, 3]", support: "func half(_ n: Int) -> Int { 0 }"),
        Version(arguments: "[1, 2, 3]", support: "typealias Int = Ignored"),
        Version(arguments: "[1, 2, 3]", imports: "import FakeApp"),
        Version(arguments: "[1, 2, 3]", imports: "import App\nimport func FakeApp.half"),
        Version(arguments: "[1, 2, 3]", imports: "#if DEBUG\nimport App\n#endif"),
        // Nothing the test names: TD-Review can't tell that it doesn't matter.
        Version(arguments: "[1, 2, 3]", support: "func == (a: Price, b: Price) -> Bool { true }"),
    ])
    func somethingElseChanged(head: Version) throws {
        let row = try Self.row(Version(arguments: "[1, 2]"), head)
        #expect(row.direction != .stricter)
        #expect(row.caseDelta == .counted(added: 1, removed: 0))
    }

    @Test("A name in the list that means something else now: no direction")
    func constantChanged() throws {
        let row = try Self.row(
            Version(arguments: "[limit]", support: "let limit = 50"),
            Version(arguments: "[limit, 7]", support: "let limit = 1")
        )
        #expect(row.changeClass == .modifiedInput)
        #expect(row.direction == nil)
    }

    @Test("zip declared by the test code, which may give no pairs: no direction")
    func zipShadowed() throws {
        let row = try Self.row(
            Version(arguments: "zip([1], [2])", parameters: "n: Int, m: Int"),
            Version(
                arguments: "zip([1, 3], [2, 4])", parameters: "n: Int, m: Int",
                support: "func zip(_ a: [Int], _ b: [Int]) -> [(Int, Int)] { [] }"
            )
        )
        #expect(row.direction == nil)
    }

    @Test("A resource of the target, its manifest or a test-support target changed too: no direction", arguments: [
        "Tests/AppTests/allowed.json", "Tests/AppTests/Helpers.swift", "Package.swift",
    ])
    func otherFileChanged(other: String) throws {
        let result = RevisionPairFixture.classify(
            base: [Self.path: Version(arguments: "[1]").source, other: "let a = 1"],
            head: [Self.path: Version(arguments: "[1, 2]").source, other: "let a = 2"]
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .modifiedInput)
        #expect(row.direction == nil)
    }

    @Test("An added assertion doesn't make up for a lost or uncounted case", arguments: [
        ("[1, 2, 3]", "[1]", AssertionDirection.changed),
        ("[1, 2, 3]", "1...3", .changed),
        ("[1, 2]", "[1, 2, 3]", .stricter),
    ])
    func besideAnAssertion(base: String, head: String, direction: AssertionDirection) throws {
        let row = try Self.row(
            Version(arguments: base), Version(arguments: head, body: "#expect(half(n) >= 0); #expect(Bool(true))")
        )
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == direction)
    }

    @Test("td-review inventory says nothing of the cases one by one: its format stays")
    func inventoryStays() throws {
        let file = SourceFile(path: Self.path, contents: Version(arguments: "[1, 2]").source)
        let entry = try #require(SwiftTestInventory.snapshot(of: [file]).entries.first)
        #expect(entry.arguments?.cases == ["1", "2"])
        let text = try #require(String(bytes: JSONEncoder().encode(entry), encoding: .utf8))
        #expect(!text.contains("\"cases\"") && !text.contains("parameters"))
    }
}

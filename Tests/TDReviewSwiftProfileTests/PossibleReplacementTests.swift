import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E142 (#87): which new test may have replaced a removed one, and which test may run its body now.
@Suite("E142: possible replacements")
struct PossibleReplacementTests {
    private static let path = "Tests/KioskTests/KioskTests.swift"
    private static let source = """
    public func total(_ prices: [Int]) -> Int { prices.reduce(0, +) }
    public let limit = 5
    public struct Ledger { public var count = 0; public func sum(of prices: [Int]) -> Int { 0 } }
    """

    private static func rows(_ base: String, _ head: String, framework: String = "Testing") -> [ClassifiedRow] {
        func files(_ tests: String) -> [SourceFile] {
            [
                SourceFile(path: "Sources/Kiosk/Kiosk.swift", contents: source),
                SourceFile(path: path, contents: "import \(framework)\n" + tests),
            ]
        }
        let (old, new) = (files(base), files(head))
        let snapshots = SwiftTestInventory.snapshots(base: [old[1]], head: [new[1]])
        let paths = [ChangedPath(path: path, change: .modified, pathClass: .test, module: "KioskTests")]
        return ChangeClassifier(comparator: SwiftBodyComparator(base: old, head: new))
            .classify(base: snapshots.base, head: snapshots.head, changedPaths: paths).rows
    }

    private static func replacements(_ base: String, _ head: String) -> [String: [String]] {
        let dropped = rows(base, head).filter { $0.changeClass == .dropped }
        return Dictionary(uniqueKeysWithValues: dropped.map { ($0.key.name, $0.possibleReplacements.map(\.name)) })
    }

    @Test("A word in a string that is also a global's name is nothing a test checks")
    func wordInString() {
        let found = Self.replacements(
            "@Test func old() { #expect(total(read(\"over limit\")) == 1) }",
            "@Test func new() { #expect(total(read(\"over\")) == 1) }"
        )
        #expect(found == ["old()": ["new()"]])
    }

    @Test("Two tests merged into one with two cases")
    func merged() {
        let found = Self.replacements(
            """
            @Test func two() { #expect(total([1, 2]) == 3) }
            @Test func three() { let sum = total([1, 2, 3]); #expect(sum == 6) }
            """,
            """
            @Test(arguments: [([1, 2], 3), ([1, 2, 3], 6)])
            func adds(prices: [Int], sum: Int) { #expect(total(prices) == sum) }
            """
        )
        #expect(found == ["two()": ["adds(prices:sum:)"], "three()": ["adds(prices:sum:)"]])
    }

    @Test("Only a test that checks everything the old one did, by name", arguments: [
        ("#expect(total([1]) == 1)", "#expect(Ledger().count == 0)", false),
        ("#expect(total([1]) == Ledger().count)", "#expect(total([1]) == 1)", false),
        ("#expect(total([1]) == 1)", "#expect(total([1]) == Ledger().count)", true),
        ("#expect(Ledger().sum(of: [1]) == 1)", "#expect(ledger.sum(of: [2]) == 0)", true),
        // What no production code declares, or only as a type, says nothing.
        ("#expect(stock.size == 1)", "#expect(stock.size == 2)", false),
        ("#expect(Ledger() != nil)", "#expect(Ledger() == nil)", false),
        // Called outside the checks only.
        ("total([1]); #expect(Ledger().count == 1)", "total([1]); #expect(ready)", false),
        ("#expect(text == \"a total ( b\")", "#expect(total([1]) == 1)", false),
    ])
    func names(old: String, new: String, isFound: Bool) {
        let found = Self.replacements("@Test func old() { \(old) }", "@Test func new() { \(new) }")
        #expect(found == ["old()": isFound ? ["new()"] : []])
    }

    @Test("A test of the same name comes before the others, and too many candidates say nothing")
    func ranking() {
        func tests(_ names: [String], _ sum: Int) -> String {
            names.map { "@Test func \($0)() { #expect(total([1]) == \(sum)) }" }.joined(separator: "\n")
        }
        let old = "struct Old { \(tests(["test_adds_two"], 1)) }"
        #expect(Self.replacements(old, tests(["addsTwo", "a", "b", "c"], 2)) == ["test_adds_two()": ["addsTwo()"]])
        #expect(Self.replacements(old, tests(["a", "b", "c"], 2)) == ["test_adds_two()": ["a()", "b()", "c()"]])
        #expect(Self.replacements(old, tests(["a", "b", "c", "d"], 2)) == ["test_adds_two()": []])
    }

    @Test("A test declared again in another branch of an #if doesn't replace itself")
    func sameKey() {
        let head = """
        #if os(Linux)
        @Test func old() { #expect(total([7]) == 7 + 0) }
        #else
        @Test func old() { #expect(total([7, 0]) == 7) }
        #endif
        """
        #expect(Self.replacements("@Test func old() { #expect(total([7]) == 7) }", head) == ["old()": []])
    }

    @Test("XCTest methods that became steps of a new test, and not one that the new test doesn't call")
    func steps() throws {
        func suite(_ members: String) -> String { "final class KioskTests: XCTestCase {\n\(members)\n}" }
        func step(_ name: String, _ modifier: String, _ sum: Int) -> String {
            "\(modifier) func \(name)() { XCTAssertEqual(total([\(sum)]), \(sum)) }\n"
        }
        let names = ["testOne", "testTwo", "testSix"]
        let base = zip(names, [1, 2, 6]).map { step($0, "", $1) }.joined()
        let head = step("testOne", "private", 1) + step("checkTwo", "", 2) + step("testSix", "private", 7)
            + "func testFlow() { testOne(); checkTwo(); testSix() }\nfunc testOther() { XCTAssertTrue(true) }"
        let rows = Self.rows(suite(base), suite(head), framework: "XCTest")
        let callers = names.map { name in
            rows.filter { $0.key.name == name && $0.changeClass == .silenced }.map { $0.callersOfItsBody.map(\.name) }
        }
        // testSix's body changed.
        #expect(callers == [[["testFlow"]], [["testFlow"]], [[]]])
    }
}

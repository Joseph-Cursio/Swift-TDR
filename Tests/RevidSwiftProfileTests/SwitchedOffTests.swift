import RevidCore
import RevidSwiftProfile
import Testing

/// E141 (#87): a test that the source alone shows never to run.
@Suite("E141: plainly switched off")
struct SwitchedOffTests {
    private static let path = "Tests/AppTests/PriceTests.swift"

    private static func row(
        _ base: String, _ head: String, test: String = "AppTests.S/price()"
    ) throws -> ClassifiedRow {
        let result = RevisionPairFixture.classifyFile(
            path, base: "import Testing\n" + base, head: "import Testing\n" + head
        )
        return try RevisionPairFixture.row(test, in: result)
    }

    private static func suite(_ test: String, suite: String = "") -> String {
        "\(suite) struct S {\n\(test) func price() { #expect(f(1) == 2) }\n}"
    }

    @Test("A trait that can't let the test run", arguments: [
        ".disabled()", ".disabled(\"flaky\")", ".disabled(if: true)", ".disabled(if: (true), \"flaky\")",
        ".enabled(if: false)", "ConditionTrait.disabled(\"flaky\")", ".tags(.slow), .disabled()",
    ])
    func off(trait: String) throws {
        let row = try Self.row(Self.suite("@Test"), Self.suite("@Test(\(trait))"))
        #expect(row.changeClass == .silenced && row.isSwitchedOff)
        let suite = try Self.row(Self.suite("@Test"), Self.suite("@Test", suite: "@Suite(\(trait))"))
        #expect(suite.changeClass == .silenced && suite.isSwitchedOff)
    }

    @Test("A condition, or what may be one", arguments: [
        ".disabled(if: isCI)", ".disabled(if: false)",
        ".disabled(if: 1 > 2)", ".enabled(if: true)", ".enabled(if: isCI)",
        ".disabled(\"flaky\") { isCI }", ".disabled(\"flaky\", isCI)", ".disabled(isCI)", ".enabled { false }",
    ])
    func conditional(trait: String) throws {
        let row = try Self.row(Self.suite("@Test"), Self.suite("@Test(\(trait))"))
        #expect(row.changeClass == .silenced && !row.isSwitchedOff)
    }

    @Test("Code that is never compiled, and a suite around the test's own")
    func placement() throws {
        let plain = Self.suite("@Test")
        #expect(try Self.row(plain, "#if false\n\(plain)\n#endif").isSwitchedOff)
        #expect(try !Self.row(plain, "#if DEBUG\n\(plain)\n#endif").isSwitchedOff)
        let outer = { (suite: String) in "\(suite) enum Outer {\n\(plain)\n}" }
        let nested = try Self.row(outer("@Suite"), outer("@Suite(.disabled())"), test: "AppTests.Outer.S/price()")
        #expect(nested.isSwitchedOff)
    }

    @Test("A suite declared in each branch of an #if is off only when it is off in every branch that is compiled")
    func conditionalSuite() throws {
        let test = "extension S { @Test func price() { #expect(f(1) == 2) } }"
        func isOff(_ condition: String, _ first: String, _ second: String) throws -> Bool {
            let head = "#if \(condition)\n\(first) struct S {}\n#else\n\(second) struct S {}\n#endif\n\(test)"
            let row = try Self.row("struct S {}\n\(test)", head)
            #expect(row.changeClass == .silenced)
            return row.isSwitchedOff
        }
        let off = "@Suite(.disabled())"
        #expect(try !isOff("os(Linux)", off, ""))
        #expect(try !isOff("os(Linux)", "", off))
        #expect(try isOff("os(Linux)", off, off))
        #expect(try !isOff("false", off, ""))
        #expect(try isOff("false", "", off))
    }

    @Test("A test that was off before isn't switched off by another marker")
    func alreadyOff() throws {
        let row = try Self.row(Self.suite("@Test(.disabled())"), Self.suite("@Test(.disabled(), .enabled(if: isCI))"))
        #expect(row.changeClass == .silenced && !row.isSwitchedOff)
    }

    @Test("An inherited XCTest method goes off with its subclass")
    func inherited() throws {
        func source(_ subclass: String) -> String {
            "class Base: XCTestCase { func testPrice() { XCTAssertEqual(f(1), 2) } }\n\(subclass)"
        }
        let subclass = "final class Sub: Base {}"
        let head = source("#if false\n\(subclass)\n#endif")
        let row = try Self.row(source(subclass), head, test: "AppTests.Sub/testPrice")
        #expect(row.changeClass == .silenced && row.isSwitchedOff)
        // Compiled in the other branch.
        let both = source("#if false\n\(subclass)\n#else\n\(subclass)\n#endif")
        #expect(try !Self.row(source(subclass), both, test: "AppTests.Sub/testPrice").isSwitchedOff)
    }
}

import TDReviewCore
import TDReviewSwiftProfile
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

    @Test("E147: a test that was plainly off can't be silenced, whatever replaces or joins the trait", arguments: [
        ".enabled(if: isCI)", ".enabled(if: 1 < 2)", ".disabled(), .enabled(if: isCI)", ".enabled(if: false)",
    ])
    func alreadyOff(trait: String) throws {
        for off in [".disabled(\"off\")", ".disabled(if: true)"] {
            let row = try Self.row(Self.suite("@Test(\(off))"), Self.suite("@Test(\(trait))"))
            #expect(row.changeClass == .supportAffected && !row.isSwitchedOff && row.silenceMarkers.isEmpty)
            #expect(row.supportCauses == [SupportCause(kind: .trait, path: Self.path)])
            let suite = try Self.row(
                Self.suite("@Test", suite: "@Suite(\(off))"), Self.suite("@Test", suite: "@Suite(\(trait))")
            )
            #expect(suite.changeClass == .supportAffected && !suite.isSwitchedOff)
        }
    }

    @Test("E147: a test that is off in one branch of an #if only isn't plainly switched off")
    func liveTwinAtHead() throws {
        func head(_ first: String, _ second: String) -> String {
            "#if os(Linux)\n\(Self.suite(first))\n#else\n\(Self.suite(second))\n#endif"
        }
        func rows(_ base: String, _ first: String, _ second: String) -> [ClassifiedRow] {
            RevisionPairFixture.classifyFile(
                Self.path, base: "import Testing\n" + Self.suite(base),
                head: "import Testing\n" + head(first, second)
            )
            .rows
        }
        for (first, second) in [("@Test(.disabled())", "@Test"), ("@Test", "@Test(.disabled())")] {
            #expect(rows("@Test(.disabled(if: isCI))", first, second).allSatisfy { !$0.isSwitchedOff })
        }
        let off = rows("@Test", "@Test(.disabled())", "@Test(.disabled())")
        #expect(off.contains { $0.changeClass == .silenced && $0.isSwitchedOff })
    }

    @Test("E147: a condition that becomes plainly off silences the test, by the marker that does it", arguments: [
        (".disabled(if: isCI)", ".disabled(\"off\")", "disabled"),
        (".disabled(if: 1 > 2)", ".disabled(if: true)", "disabled"),
        (".enabled(if: isCI)", ".enabled(if: false)", "enabled-if"),
        (".disabled(if: isCI), .enabled(if: isMac)", ".disabled(), .enabled(if: isMac)", "disabled"),
    ])
    func conditionToOff(before: String, after: String, marker: String) throws {
        let row = try Self.row(Self.suite("@Test(\(before))"), Self.suite("@Test(\(after))"))
        #expect(row.changeClass == .silenced && row.isSwitchedOff)
        #expect(row.silenceMarkers == [marker])
        let suite = try Self.row(
            Self.suite("@Test", suite: "@Suite(\(before))"), Self.suite("@Test", suite: "@Suite(\(after))")
        )
        #expect(suite.changeClass == .silenced && suite.isSwitchedOff && suite.silenceMarkers == [marker])
    }

    @Test("E147: every marker that switches the test off for good is named", arguments: [
        ("", ".disabled(\"off\"), .enabled(if: isMac)"),
        ("@Suite(.disabled(\"off\"))", ".disabled(if: isCI), .enabled(if: isMac)"),
    ])
    func everyMarker(suite: String, trait: String) throws {
        let row = try Self.row(Self.suite("@Test(.disabled(if: isCI))"), Self.suite("@Test(\(trait))", suite: suite))
        #expect(row.changeClass == .silenced && row.silenceMarkers == ["disabled", "enabled-if"])
    }

    @Test("E147: a reason that isn't a literal may be a condition, so rewording it silences nothing", arguments: [
        "why", "Comment(rawValue: \"flaky\")", "nil", "\"a\" + \"b\"",
    ])
    func unknownReason(reason: String) throws {
        let off = "@Test(.disabled(\"flaky, see 12\"))"
        let row = try Self.row(Self.suite("@Test(.disabled(\(reason)))"), Self.suite(off))
        #expect(row.changeClass == .supportAffected && row.silenceMarkers.isEmpty)
        let suite = try Self.row(
            Self.suite("@Test", suite: "@Suite(.disabled(\(reason)))"),
            Self.suite("@Test", suite: "@Suite(.disabled())")
        )
        #expect(suite.changeClass == .supportAffected)
        // A closure is a condition.
        let closure = try Self.row(Self.suite("@Test(.disabled(\"x\") { isCI })"), Self.suite(off))
        #expect(closure.changeClass == .silenced)
    }

    @Test("E147: beside a live test of its name, one that was off may be silenced: either may have run")
    func liveTwin() throws {
        func twins(_ condition: String, _ first: String) -> String {
            let body = "func price() { #expect(f(1) == 2) }"
            return "struct S {\n#if \(condition)\n\(first) \(body)\n#else\n@Test \(body)\n#endif\n}"
        }
        let result = RevisionPairFixture.classify(
            base: [Self.path: twins("os(Linux)", "@Test(.disabled(\"linux\"))")],
            head: [Self.path: twins("os(Linux) || os(macOS)", "@Test(.enabled(if: isCI))")]
        )
        #expect(result.rows.contains { $0.changeClass == .silenced && $0.silenceMarkers.contains("enabled-if") })
        let same = twins("false", "@Test")
        #expect(RevisionPairFixture.classify(base: [Self.path: same], head: [Self.path: same]).rows
            .allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("E147: one condition for another is still a trait change, as nobody can say which is stricter")
    func otherCondition() throws {
        let row = try Self.row(Self.suite("@Test(.disabled(if: isCI))"), Self.suite("@Test(.disabled(if: isMac))"))
        #expect(row.changeClass == .supportAffected && !row.isSwitchedOff)
    }

    @Test("E147: a test that was off and is now a known issue runs more than it did")
    func offToKnownIssue() throws {
        let head = "struct S {\n@Test func price() { withKnownIssue { #expect(f(1) == 2) } }\n}"
        #expect(try Self.row(Self.suite("@Test(.disabled())"), head).changeClass != .silenced)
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

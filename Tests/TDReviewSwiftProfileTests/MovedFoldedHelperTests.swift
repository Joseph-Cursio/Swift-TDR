import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106, #42: a test that moved with its text unchanged, to where its assertion helper folds on one side only or is
/// another suite's. What it reaches decides, never a one-sided fold.
@Suite("A test that moved and its assertion helper (E106, #42)")
struct MovedFoldedHelperTests {
    private static let strict = "#expect(value == 2)"
    private static let loose = "#expect(value > 0)"
    private static let moved = "@Test func moved() { check(rounded(2.7)) }"
    private static let lib = "Tests/LibTests/Old.swift"
    private static let core = "Tests/CoreTests/Old.swift"

    /// A suite with its own `check`, a test that calls it, so that it folds, and `test`.
    private static func suite(_ body: String, _ test: String = "", name: String = "Old", calls: Bool = true) -> String {
        """
        @Suite struct \(name) {
            func check(_ value: Int) { \(body) }
            @Test func own() { \(calls ? "check(rounded(1.\(name.count)))" : "#expect(rounded(1) == 1)") }
            \(test)
        }

        """
    }

    private static func row(
        _ key: String, base: [String: String], head: [String: String]
    ) throws -> ClassifiedRow {
        try RevisionPairFixture.row(key, in: RevisionPairFixture.classify(base: base, head: head))
    }

    @Test("To a target whose helper folds, from one that is gone")
    func foldsAtHead() throws {
        let row = try Self.row(
            "CoreTests.Old/moved()",
            base: [
                Self.lib: "@Suite struct Old {\nfunc check(_ value: Int) { \(Self.strict) }\n\(Self.moved)\n}",
                Self.core: Self.suite(Self.loose),
            ],
            head: [Self.core: Self.suite(Self.loose, Self.moved)]
        )
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses.contains(SupportCause(kind: .helper, path: Self.lib)))
        #expect(row.direction == nil)
    }

    @Test("To a new target with a copy of the helper", arguments: [
        (strict, ChangeClass.unchanged), (loose, ChangeClass.supportAffected),
        ("withKnownIssue { \(strict) }", ChangeClass.supportAffected),
    ])
    func foldsAtBase(copy: String, expected: ChangeClass) throws {
        let row = try Self.row(
            "CoreTests.Old/moved()",
            base: [Self.lib: Self.suite(Self.strict, Self.moved)],
            head: [Self.lib: Self.suite(Self.strict), Self.core: Self.suite(copy, Self.moved, calls: false)]
        )
        #expect(row.changeClass == expected)
        #expect(row.direction == nil)
    }

    @Test("From a target whose helper is a known issue, to a copy of it, is no change")
    func silencedCopy() throws {
        let row = try Self.row(
            "CoreTests.Old/moved()",
            base: [Self.lib: Self.suite(Self.known, Self.moved), Self.core: "@Suite struct Old {\n}"],
            head: [Self.lib: Self.suite(Self.known), Self.core: Self.suite(Self.known, Self.moved, calls: false)]
        )
        #expect(row.changeClass == .unchanged)
    }

    @Test("Between two targets' suites whose helpers both fold: the same text marks nothing, a looser one is an edit")
    func bothFold() throws {
        func files(_ body: String, moves: Bool) -> [String: String] {
            [
                Self.lib: Self.suite(Self.strict, moves ? "" : Self.moved, name: "First"),
                Self.core: Self.suite(body, moves ? Self.moved : "", name: "Other"),
            ]
        }
        func moved(to body: String) throws -> ClassifiedRow {
            try Self.row("CoreTests.Other/moved()", base: files(body, moves: false), head: files(body, moves: true))
        }
        #expect(try moved(to: Self.strict).changeClass == .unchanged)
        let looser = try moved(to: Self.loose)
        #expect(looser.changeClass == .modifiedAssertive)
        #expect(looser.direction != .stricter)
        #expect(looser.flags.contains(.foldedHelper))
    }

    private static let known = "withKnownIssue { \(strict) }"

    @Test("To a helper that is a known issue, folded there only, the test is silenced (D4)")
    func silencedAtHead() throws {
        let row = try Self.row(
            "CoreTests.Old/moved()",
            base: [Self.lib: Self.suite(Self.strict, Self.moved, calls: false), Self.core: Self.suite(Self.known)],
            head: [Self.lib: Self.suite(Self.strict, calls: false), Self.core: Self.suite(Self.known, Self.moved)]
        )
        #expect(row.changeClass == .silenced)
    }

    @Test("With new arguments too, the row still names the other helper", arguments: [
        (strict, []), (loose, [SupportCause(kind: .helper, path: core)]),
        (known, [SupportCause(kind: .helper, path: core)]),
    ])
    func newArguments(copy: String, causes: [SupportCause]) throws {
        func moving(_ value: String) -> String {
            "@Test(arguments: [\(value)]) func moved(_ x: Double) { check(rounded(x)) }"
        }
        let row = try Self.row(
            "CoreTests.Old/moved(_:)",
            base: [Self.lib: Self.suite(Self.strict, moving("2.7")), Self.core: Self.suite(copy, calls: false)],
            head: [Self.lib: Self.suite(Self.strict), Self.core: Self.suite(copy, moving("2.2"), calls: false)]
        )
        #expect(row.changeClass == .modifiedInput)
        #expect(row.supportCauses == causes)
    }

    @Test("A helper that folds at both and differs is compared as folded, beside one that folds at one only")
    func oneOfTwoFolds() throws {
        let second = "func audit(_ value: Int) { #expect(value < 9) }"
        let both = "@Test func moved() { check(rounded(2.7)); audit(rounded(3.1)) }"
        func result(_ body: String) throws -> ClassifiedRow {
            try Self.row(
                "CoreTests.Old/moved()",
                base: [Self.lib: Self.suite(Self.strict, second + "\n" + both), Self.core: Self.suite(body)],
                head: [Self.lib: Self.suite(Self.strict, second), Self.core: Self.suite(body, second + "\n" + both)]
            )
        }
        #expect(try result(Self.known).changeClass == .silenced)
        let edited = try result(Self.loose)
        #expect(edited.changeClass == .modifiedAssertive)
        #expect(edited.reasons.contains("assertion helper `Old.check` changed (E106)"))
        #expect(try result(Self.strict).direction == nil)
    }
}

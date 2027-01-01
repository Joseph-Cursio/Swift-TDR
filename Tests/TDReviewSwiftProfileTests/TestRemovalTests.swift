import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E145: which tests repair leaves out of a file, and what becomes of the file's text.
@Suite("Leaving tests out of a file (EX-4, E145)")
struct TestRemovalTests {
    private static func span(_ start: Int, _ end: Int) -> LineSpan { LineSpan(start: start, end: end) }

    private static let tests = [
        RepairTest(name: "M/one()", span: span(3, 5)), RepairTest(name: "M/two()", span: span(6, 6)),
        RepairTest(name: "M/three()", span: span(6, 6)),
    ]

    @Test("The tests that hold every error are left out; an error outside them all leaves the file out")
    func holders() {
        #expect(TestRemoval.holders(of: [4], in: Self.tests) == [Self.span(3, 5)])
        #expect(TestRemoval.holders(of: [3, 6], in: Self.tests) == [Self.span(3, 5), Self.span(6, 6)])
        #expect(TestRemoval.holders(of: [4, 7], in: Self.tests) == nil)
        #expect(TestRemoval.holders(of: [1], in: []) == nil)
    }

    @Test("A left-out test becomes blanks, with its attributes; every other character keeps its line and column")
    func text() throws {
        let source = "import Testing\r\n@Suite struct S {\r\n"
            + "    /// Why.\r\n    @Test(\"é 👍\", .tags(.a))\r\n    func one() {\r\n"
            + "        \"\"\"\r\n        }\r\n        \"\"\"\r\n"
            + "    } // end\r\n    @Test func two() {}\r\n}\r\n"
        let rest = try #require(TestRemoval.text(source, leavingOut: [Self.span(4, 9)]))
        #expect(rest.utf8.count == source.utf8.count)
        let (was, now) = (source.split(separator: "\r\n"), rest.split(separator: "\r\n"))
        #expect(now.count == was.count)
        #expect(Array(now[..<3]) == Array(was[..<3]))
        #expect(now[3...7].allSatisfy { line in line.allSatisfy { $0 == " " } })
        #expect(now[8] == "      // end")
        #expect(Array(now[9...]) == Array(was[9...]))
    }

    @Test("A span that no function is declared on leaves the file out")
    func noFunction() {
        #expect(TestRemoval.text("let one = 1\nfunc two() {}\n", leavingOut: [Self.span(1, 1)]) == nil)
        #expect(TestRemoval.text("let one = 1\nfunc two() {}\n", leavingOut: [Self.span(2, 3)]) == nil)
    }

    @Test("A test that overrides another leaves the file out: the inherited one would run in its place")
    func override() {
        let source = "class B: A {\n    override func testOne() {}\n    func testTwo() {}\n}\n"
        #expect(TestRemoval.text(source, leavingOut: [Self.span(2, 2)]) == nil)
        #expect(TestRemoval.text(source, leavingOut: [Self.span(3, 3)]) != nil)
    }

    @Test("An error that is there only because a test is gone", arguments: [
        ("Tests/A/F.swift", 20, "missing return", true), // outside the tests that are left
        ("Tests/A/F.swift", 6, "missing return", false),
        ("Tests/A/F.swift", 6, "cannot find 'one' in scope", true),
        ("Tests/A/F.swift", 6, "cannot find 'oneMore' in scope", false),
        ("Tests/A/G.swift", 9, "type 'S' has no member 'one'", true),
        ("Tests/A/G.swift", 2, "method does not override any method from its superclass", true),
        ("Tests/A/G.swift", 9, "cannot find 'other' in scope", false),
        ("Tests/A/G.swift", 3, "cannot find 'other' in scope", false), // another test of that name
        ("Tests/AB/G.swift", 9, "cannot find 'one' in scope", false),
    ])
    func needed(path: String, line: Int, message: String, expected: Bool) {
        let error = BuildError(path: path, line: line, column: 1, message: message, group: nil, isInPackage: true)
        let files = LeftOutTestUse.files(
            needing: ["Tests/A/F.swift": [Self.span(3, 5)]], tests: ["Tests/A/F.swift": Self.tests], errors: [error],
            target: { $0.hasPrefix("Tests/AB/") ? "AB" : "A" },
            line: { _, number in [2: "override func one() {", 3: "@Test func one() { other() }"][number] ?? "" }
        )
        #expect(files == (expected ? ["Tests/A/F.swift"] : []))
    }

    @Test("A test's function name", arguments: [
        ("M.S/total(of:)", "total"), ("M/`adds two`()", "adds two"), ("M.S/testTotal", "testTotal"),
    ])
    func functionName(test: String, name: String) {
        #expect(RepairTest(name: test, span: Self.span(1, 1)).functionName == name)
    }

    @Test("A file that is another one too, through a link, is left out whole")
    func sharedFiles() {
        var scope = Self.scope()
        scope.tests["Tests/AB/H.swift"] = Self.tests
        let shared = scope.sharedFilesWhole { $0 == "Tests/AB/G.swift" ? "Tests/A/F.swift" : $0 }
        #expect(shared.tests.keys.sorted() == ["Tests/AB/H.swift"])
    }

    private static func scope() -> RepairScope {
        var scope = RepairScope(testTargets: ["A": "Tests/A", "AB": "Tests/AB"], supportDependents: [:])
        scope.tests = ["Tests/A/F.swift": tests, "Tests/AB/G.swift": tests]
        return scope
    }

    private static func state(leftOutOf file: String?) -> WorkspaceState {
        var state = WorkspaceState()
        let left = file.map { [LeftOutTest(test: "M/one()", file: $0)] } ?? []
        state.rounds = [RepairRound(number: 1, target: nil, excluded: [], diagnostics: 1, leftOut: left)]
        return state
    }

    @Test("Repair is tried again with whole files only where leaving tests out may have cost the build")
    func coarser() throws {
        var state = Self.state(leftOutOf: "Tests/A/F.swift")
        #expect(SwiftWorkspace.coarser(Self.scope(), after: state) == nil)
        state.failedTargets = ["AB": "link error"]
        #expect(SwiftWorkspace.coarser(Self.scope(), after: state) == nil)
        state.failedTargets = ["A": "link error"]
        let coarser = try #require(SwiftWorkspace.coarser(Self.scope(), after: state))
        #expect(coarser.tests.keys.sorted() == ["Tests/AB/G.swift"])
        #expect(SwiftWorkspace.wholeFiles(after: state, coarser: coarser)
            == [WholeFileRepair(files: ["Tests/A/F.swift"], buildFailure: "link error")])
        state.failedTargets = [:]
        state.failedAfterRepair = true
        #expect(SwiftWorkspace.coarser(Self.scope(), after: state)?.tests.isEmpty == true)
        state.neededFiles = ["Tests/AB/G.swift"]
        #expect(SwiftWorkspace.coarser(Self.scope(), after: state)?.tests.keys.sorted() == ["Tests/A/F.swift"])
        state = Self.state(leftOutOf: nil)
        state.failedAfterRepair = true
        #expect(SwiftWorkspace.coarser(Self.scope(), after: state) == nil)
    }
}

import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E119, #34: WL-1's links of tests that share a key, from two commits' git objects.
@Suite("Links of tests that share a key are each test's own (WL-1, ID-3, E119)")
struct SharedKeyLinkageTests {
    private static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription
        let package = Package(name: "Lib", targets: [
            .target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"]),
        ])
        """

    private static func file(_ tests: String) -> String {
        "import Lib\nimport Testing\n\(tests)\n"
    }

    /// The classified rows and the links of two commits that also change `answer()`.
    private static func build(
        base: [String: String], head: [String: String]
    ) throws -> (rows: [ClassifiedRow], report: LinkageReport) {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public func answer() -> Int { 1 }\n")
        for (name, tests) in base { try fixture.write("Tests/LibTests/\(name)", file(tests)) }
        let first = try fixture.commit("base")
        try fixture.write("Sources/Lib/Lib.swift", "public func answer() -> Int { 2 }\n")
        for (name, tests) in head { try fixture.write("Tests/LibTests/\(name)", file(tests)) }
        let second = try fixture.commit("head")
        let analysis = try SwiftClassification.analyze(
            repository: fixture.repository, base: first, head: second, packagePrefix: ""
        )
        let report = try SwiftLinkage.build(SwiftLinkageInput(
            repository: fixture.repository, base: first, head: second, packagePrefix: "", analysis: analysis
        ))
        return (analysis.result.rows, report)
    }

    /// Each row as `<class> <base line>/<head line>`, with the sides it links the changed function from.
    private static func links(base: [String: String], head: [String: String]) throws -> [String: [Revision]] {
        let (classified, report) = try build(base: base, head: head)
        let rows = classified.map { row in
            let lines = [row.baseSpan, row.headSpan].map { $0.map { "\($0.start)" } ?? "-" }.joined(separator: "/")
            let sides = report.links(of: row.identity, changeClass: row.changeClass).flatMap(\.sides)
            return ("\(row.changeClass.rawValue) \(lines)", sides)
        }
        return try #require(rows.count == Set(rows.map(\.0)).count ? Dictionary(uniqueKeysWithValues: rows) : nil)
    }

    private static let ints = "@Test(arguments: [1]) func over(_ value: Int) { #expect(value > 0) }"
    private static let strings = "@Test(arguments: [\"a\"]) func over(_ value: String) { #expect(answer() == 1) }"

    @Test("Overloads in one file, in either order: only the one that calls the changed function links it")
    func overloads() throws {
        let first = ["T.swift": "\(Self.ints)\n\(Self.strings)"]
        #expect(try Self.links(base: first, head: first) == ["unchanged 3/3": [], "unchanged 4/4": [.base, .head]])
        let second = ["T.swift": "\(Self.strings)\n\(Self.ints)"]
        #expect(try Self.links(base: second, head: second) == ["unchanged 3/3": [.base, .head], "unchanged 4/4": []])
    }

    @Test("The branches of an #if each link what their own body names")
    func twins() throws {
        let source = [
            "T.swift": """
                #if DEBUG
                @Test func twin() { #expect(Bool(true)) }
                #else
                @Test func twin() { #expect(answer() == 1) }
                #endif
                """,
        ]
        #expect(try Self.links(base: source, head: source) == ["unchanged 4/4": [], "unchanged 6/6": [.base, .head]])
    }

    @Test("A test that gains an overload at head keeps its base version's links, edited or not")
    func gainsOverload() throws {
        let base = ["T.swift": Self.strings]
        #expect(try Self.links(base: base, head: ["T.swift": "\(Self.strings)\n\(Self.ints)"])
            == ["unchanged 3/3": [.base, .head], "new -/4": []])
        let edited = Self.strings.replacingOccurrences(of: "== 1", with: "== 2")
        #expect(try Self.links(base: base, head: ["T.swift": "\(edited)\n\(Self.ints)"])
            == ["dropped 3/-": [.base], "new -/3": [.head], "new -/4": []])
    }

    @Test("A test that gains a namesake in another file keeps its base version's links")
    func gainsNamesake() throws {
        let test = "@Test private func same() { #expect(answer() == 1) }"
        let other = "\n@Test private func same() { #expect(Bool(true)) }"
        #expect(try Self.links(base: ["T.swift": test], head: ["U.swift": other])
            == ["unchanged 3/3": [.base, .head], "new -/4": []])
        #expect(try Self.links(base: ["T.swift": test], head: ["A.swift": "@Test private func same() {}"])
            == ["unchanged 3/3": [.base, .head], "new -/3": []])
    }

    @Test("An overload is no helper: a test that uses a member with its name does not link what it calls")
    func overloadIsNoHelper() throws {
        let source = [
            "T.swift": """
                struct Cart { var over = 3 }
                \(Self.ints)
                \(Self.strings)
                @Test func uses() { #expect(Cart().over == 3) }
                """,
        ]
        #expect(try Self.links(base: source, head: source)
            == ["unchanged 4/4": [], "unchanged 5/5": [.base, .head], "unchanged 6/6": []])
    }

    @Test("A possible split names the lines of the copies, not of another new test with their name (D2, E46)")
    func splitLines() throws {
        let body = "{ #expect(answer() == 1) }"
        let base = "@Test func one() \(body)\n@Test func two() \(body)"
        let head = """
            @Test(arguments: [1]) func over(_ value: Int) \(body)
            @Test(arguments: ["a"]) func over(_ value: String) { #expect(answer() > 1) }
            """
        let rows = try Self.build(base: ["T.swift": base], head: ["T.swift": head]).rows
        let dropped = rows.filter { $0.changeClass == .dropped }
        #expect(dropped.count == 2)
        #expect(dropped.allSatisfy { $0.links.map(\.targetSpans) == [[LineSpan(start: 3, end: 3)]] })
        let encoded = try JSONEncoder().encode(dropped.flatMap(\.links))
        #expect(try #require(String(bytes: encoded, encoding: .utf8)).contains("Spans") == false)
    }

    @Test("X3: dropped overloads keep their own compiler errors, from the matrix rows to the hunks (E46)")
    func diagnostics() {
        let rows = [(3, "gone"), (4, "lost")].map { line, name in
            let key = TestKey(module: "LibTests", suitePath: [], name: "over(_:)", tieBreakerFile: "T.swift")
            let error = IssueEvidence(location: nil, message: "cannot find '\(name)' in scope")
            var row = MatrixRow(
                key: key, baseKey: key, headKey: nil, changeClass: .dropped, framework: "swift-testing",
                file: "T.swift", cells: [ArmCell(arm: .r10, cell: CellResult(outcome: .dncUnit, issues: [error]))]
            )
            row.baseTest = TestDeclaration(key: key, span: LineSpan(start: line, end: line), namesakes: 2, twins: 2)
            return row
        }
        let kept = (1...12).map { "public let kept\($0) = \($0)\n" }.joined()
        let hunks = LinkageFixture.hunks(
            path: "Sources/Ledger/A.swift", base: "public func gone() {}\n\(kept)public func lost() {}\n", head: kept
        )
        let inputs = SwiftMatrixPipeline.diagnosticInputs(rows, scrubber: RunPathScrubber(scratch: "/var/T/x"))
        let named = SwiftLinkage.diagnosticHunks(inputs, hunks: hunks)
        #expect(hunks.count == 2)
        #expect(named.map(\.row) == rows.map(\.identity))
        #expect(named.map(\.hunks) == hunks.map { [$0.id] })
    }
}

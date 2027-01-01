import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// EX-2, EX-9 (E104, #25): a selection cut into several `--filter` batches gives each batch only the
/// tests its own patterns select, so a batch that writes no readable results never leaves another
/// batch's tests pending. The runner's processes here fail at once (their package directory does not
/// exist), so every batch is a run with no reading.
@Suite("EX-2 batches: each batch's candidates are its own tests (E104)")
struct FilterBatchTests {
    @Test("TestSelection.batches: every selected key in exactly one batch of its framework, with its patterns")
    func partition() throws {
        let entries = Self.side.snapshot.entries
        let free = try #require(entries.first { $0.key.name == "a()" }).key
        let other = try #require(entries.first { $0.key.name == "b()" }).key
        let method = try #require(entries.first { $0.key.name == "testA" }).key
        // A key with ID-3's tie-breaker is one batch's test by its bare key.
        let tied = TestKey(module: free.module, suitePath: free.suitePath, name: free.name, tieBreakerFile: "T.swift")
        let selection = TestSelection(
            rowKeys: [tied, other, method],
            swiftTesting: [
                .init(SwiftTestFilter.swiftTesting(tied), key: tied),
                .init(SwiftTestFilter.swiftTesting(other), key: other),
            ],
            xctest: [.init(SwiftTestFilter.xctest(method), key: method)]
        )

        let small = selection.batches(SwiftArmRunner.swiftTesting, limit: 1)
        #expect(small.map(\.filter) == SwiftTestFilter.batches(selection.swiftTesting, limit: 1))
        #expect(small.map(\.tests) == [[.init(key: free)], [.init(key: other)]])
        #expect(small[0].contains(free, file: "Any.swift", line: 9), "a prefix pattern holds the key in every file")
        #expect(!small[0].contains(other, file: "T.swift", line: 3))

        let whole = selection.batches(SwiftArmRunner.swiftTesting)
        #expect(whole.map(\.filter) == SwiftTestFilter.batches(selection.swiftTesting))
        #expect(whole.map(\.tests) == [[.init(key: free), .init(key: other)]])

        let xctest = selection.batches(SwiftArmRunner.xctest, limit: 1)
        #expect(xctest.map(\.filter) == [SwiftTestFilter.xctest(method)])
        #expect(xctest.map(\.tests) == [[.init(key: method)]])
        #expect(TestSelection(rowKeys: [], swiftTesting: [], xctest: []).batches(SwiftArmRunner.swiftTesting).isEmpty)
    }

    @Test("SwiftTestFilter.groups: the patterns of each batch, in batches' order")
    func groups() {
        let patterns = ["^cccc$", "^aaaa$", "^bbbb$", "^aaaa$"]
        #expect(SwiftTestFilter.groups(patterns, limit: 13) == [["^aaaa$", "^bbbb$"], ["^cccc$"]])
        #expect(SwiftTestFilter.groups(patterns, limit: 1) == [["^aaaa$"], ["^bbbb$"], ["^cccc$"]])
        #expect(SwiftTestFilter.groups([]).isEmpty)
        for limit in [1, 6, 13, 20, 100] {
            #expect(SwiftTestFilter.groups(patterns, limit: limit).map { $0.joined(separator: "|") }
                == SwiftTestFilter.batches(patterns, limit: limit))
        }
    }

    @Test("A selection in one batch per test where no batch writes results: each test is rerun once, by its batch")
    func blindBatches() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let entries = Self.side.snapshot.entries
        let key = { (name: String) in try #require(entries.first { $0.key.name == name }).key }
        let selected = try ["a()", "b()", "testA", "testB"].map(key)
        let preassigned = try key("c()")
        let preassignedResult = try #require(entries.first { $0.key == preassigned }.map(Self.uncompiled))
        let selection = TestSelection(
            rowKeys: selected + [preassigned],
            swiftTesting: selected.prefix(2).map { .init(SwiftTestFilter.swiftTesting($0), key: $0) }
                + [.init(SwiftTestFilter.swiftTesting(preassigned), key: preassigned)],
            xctest: selected.suffix(2).map { .init(SwiftTestFilter.xctest($0), key: $0) }
        )
        var runner = SwiftMatrixPipeline.runner(
            for: .r11, packageRoot: FilePath.join(root, "missing-package"), context: Self.context(root: root)
        )
        runner.filterBatchLimit = 1

        let phase = runner.run(selection: selection, preassigned: [preassignedResult])
        let timing = runner.takeTiming()

        // Three Swift Testing batches (c()'s too: its pattern is in the selection) and two XCTest ones.
        #expect(timing.runs[SwiftArmRunner.swiftTesting]?.times == 3)
        #expect(timing.runs[SwiftArmRunner.xctest]?.times == 2)
        // Before E104 each batch reran every candidate of the selection: 2 × 2 + 2 × 2 alone runs, plus
        // c()'s batch's 2, and two cells per test.
        #expect(phase.reruns == 4)
        #expect(timing.reruns.times == 4)
        let names = phase.tests.map(\.key.name).sorted()
        #expect(names == ["a()", "b()", "testA", "testB"], "one cell per selected test, none for c(), d() or e()")
        #expect(phase.tests.allSatisfy { $0.cell?.outcome == .crash })
    }

    @Test("ID-3 ties: two runner-ID patterns of one bare key, cut apart, each hold only their own file's test")
    func tiedRunnerIDs() throws {
        let tied = Self.side.snapshot.entries.filter { $0.key.name == "e()" }
        try #require(tied.count == 2 && tied[0].file != tied[1].file)
        let rows = tied.map { entry in
            TestKey(module: entry.key.module, suitePath: entry.key.suitePath, name: "e()", tieBreakerFile: entry.file)
        }
        // Whole runner IDs, as the partner's reading would give them.
        let patterns = zip(rows, tied).map { key, entry in
            TestSelection.Pattern(
                SwiftTestFilter.swiftTesting(PendingTest(entry)) + "/" + entry.file + ":1:2$", key: key,
                file: key.tieBreakerFile
            )
        }
        let selection = TestSelection(rowKeys: rows, swiftTesting: patterns, xctest: [])
        let batches = selection.batches(SwiftArmRunner.swiftTesting, limit: 1)
        try #require(batches.count == 2)
        for (batch, entry) in zip(batches, tied.sorted { $0.file < $1.file }) {
            #expect(batch.contains(entry.key, file: entry.file, line: entry.span.start))
            #expect(batch.tests.count == 1)
        }
        #expect(!batches[0].contains(tied[0].key, file: "Elsewhere.swift", line: 6))

        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var runner = SwiftMatrixPipeline.runner(
            for: .r11, packageRoot: FilePath.join(root, "missing-package"), context: Self.context(root: root)
        )
        runner.filterBatchLimit = 1
        let phase = runner.run(selection: selection, preassigned: [])
        // Before: both blind batches took both e() tests, so each was rerun twice and had two cells.
        #expect(phase.reruns == 2)
        #expect(phase.tests.compactMap(\.file).sorted() == tied.map(\.file).sorted())
    }

    @Test("ID-3 ties: two overloads in one file, cut apart, each belong to their own batch (E119)")
    func tiedOverloads() throws {
        let overloads = Self.side.snapshot.entries.filter { $0.key.name == "o()" }
        try #require(overloads.map(\.span.start) == [2, 3] && Set(overloads.map(\.file)).count == 1)
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var context = Self.context(root: root)
        // The partner's full run located both.
        context.results[.r11] = ArmResult(arm: .r11, status: .ran, tests: overloads.map { entry in
            var ran = PendingTest(entry)
            ran.runnerID += "/O.swift:\(entry.span.start):2"
            return ran.result(CellResult(outcome: .pass))
        })
        let rows = overloads.map { entry in
            MatrixRow(
                key: entry.key, baseKey: nil, headKey: entry.key, changeClass: .new, framework: entry.framework,
                file: entry.file, cells: [],
                headTest: TestDeclaration(key: entry.key, span: entry.span, namesakes: 2, twins: 2)
            )
        }
        let selection = SwiftMatrixPipeline.selection(for: .r01, rows: rows, context: context)
        #expect(selection.batches(SwiftArmRunner.swiftTesting, limit: 1).count == 2)

        var runner = SwiftMatrixPipeline.runner(
            for: .r01, packageRoot: FilePath.join(root, "missing-package"), context: context
        )
        runner.filterBatchLimit = 1
        let phase = runner.run(selection: selection, preassigned: [])
        // Before: each blind batch took both, so each was rerun twice and had two cells.
        #expect(phase.reruns == 2)
        #expect(phase.tests.compactMap(\.line).sorted() == [2, 3])
    }

    @Test("ID-3 ties: a runner ID beside a namesake's prefix pattern is left out, so its test runs once (#38)")
    func tiedRunnerIDAndPrefix() throws {
        let tied = Self.side.snapshot.entries.filter { $0.key.name == "e()" }.sorted { $0.file < $1.file }
        try #require(tied.count == 2)
        let other = try #require(Self.side.snapshot.entries.first { $0.key.name == "a()" }).key
        let rows = tied.map { entry in
            TestKey(module: entry.key.module, suitePath: entry.key.suitePath, name: "e()", tieBreakerFile: entry.file)
        }
        // The partner's reading located one of the two only.
        let located = SwiftTestFilter.swiftTesting(tied[0].key) + "/T\\.swift:6:2$"
        let prefix = SwiftTestFilter.swiftTesting(rows[1])
        let selection = TestSelection(
            rowKeys: rows + [other],
            swiftTesting: [
                .init(located, key: rows[0], file: tied[0].file), .init(prefix, key: rows[1]),
                .init(SwiftTestFilter.swiftTesting(other) + "/T\\.swift:2:2$", key: other),
            ],
            xctest: []
        )
        let batches = selection.batches(SwiftArmRunner.swiftTesting, limit: 1)
        for entry in tied {
            let holding = batches.filter { $0.contains(entry.key, file: entry.file, line: entry.span.start) }
            #expect(holding.map(\.filter) == [prefix])
        }
        #expect(batches.count == 2, "a() keeps its runner ID: no prefix pattern selects it")
        #expect(selection.rowKeys.count == 3)

        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var runner = SwiftMatrixPipeline.runner(
            for: .r11, packageRoot: FilePath.join(root, "missing-package"), context: Self.context(root: root)
        )
        runner.filterBatchLimit = 1
        let phase = runner.run(selection: selection, preassigned: [])
        // Before: the located test was in both batches, so it was rerun twice and had two cells.
        #expect(phase.reruns == 3)
        #expect(phase.tests.filter { $0.key.name == "e()" }.compactMap(\.file).sorted() == tied.map(\.file))
    }

    @Test("ID-3 ties: a test that has a cell from repair keeps only itself from the run, not its namesakes (E119)")
    func preassignedNamesake() throws {
        let tied = Self.side.snapshot.entries.filter { $0.key.name == "e()" }
        try #require(tied.count == 2)
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        for (assigned, waiting) in [(tied[0], tied[1]), (tied[1], tied[0])] {
            var runner = SwiftMatrixPipeline.runner(
                for: .r11, packageRoot: FilePath.join(root, "missing-package"), context: Self.context(root: root)
            )
            let phase = runner.run(selection: nil, preassigned: [Self.uncompiled(assigned)])
            #expect(phase.tests.filter { $0.key.name == "e()" }.map(\.file) == [waiting.file])
        }
    }

    // MARK: - Fixtures

    private static func uncompiled(_ entry: InventoryEntry) -> TestRunResult {
        PendingTest(entry).result(CellResult(outcome: .dncUnit))
    }

    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """

    private static let files = [
        "Package.swift": manifest,
        "Sources/Lib/L.swift": "public let one = 1\n",
        "Tests/LibTests/T.swift": "import Testing\n@Test func a() {}\n@Test func b() {}\n@Test func c() {}\n"
            + "@Test func d() {}\n@Test func e() {}\n",
        "Tests/LibTests/O.swift": "import Testing\n@Test func o() {}\n@Test func o() async {}\n",
        "Tests/LibTests/U.swift": "import Testing\n@Test func e() {}\n",
        "Tests/LibTests/X.swift": "import XCTest\nfinal class X: XCTestCase {\n    func testA() {}\n"
            + "    func testB() {}\n    func testC() {}\n}\n",
    ]

    private static var side: SwiftRevisionAnalysis.Side {
        let paths = files.keys.sorted()
        let package = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
        let sources = paths.filter { $0.hasPrefix("Tests/") }.map { SourceFile(path: $0, contents: files[$0] ?? "") }
        return SwiftRevisionAnalysis.Side(
            snapshot: SwiftTestInventory.snapshot(of: sources), sources: sources, package: package
        )
    }

    private static func context(root: String) -> ArmContext {
        let tree = side
        let tests = Dictionary(uniqueKeysWithValues: tree.sources.map { ($0.path, $0.contents) })
        let analysis = SwiftRevisionAnalysis(
            result: RevisionPairFixture.classify(base: tests, head: tests), base: tree, head: tree
        )
        let request = MatrixRequest(
            repository: GitRepository(root: root),
            selection: RevisionSelection(base: "b", baseSelection: "given", head: "b", headSelection: "given"),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: root), toolVersion: "test"
        )
        return ArmContext(
            scratch: root, analysis: analysis, streamVersion: "6.4",
            toolchain: "Apple Swift version 6.4.1 (swiftlang-6.4.1.0.1 clang-1700.0.0.1)", request: request
        )
    }

    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-batch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
}

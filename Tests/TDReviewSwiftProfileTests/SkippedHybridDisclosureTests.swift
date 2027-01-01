import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E92 (EX-2, EX-6, E86, E88): the provenance names only runs and swaps that happened. A hybrid
/// E88 skipped is read as skipped, its partner reruns nothing for it, E86's swap line names only
/// hybrids that swapped, and meaningful rows that had a cell from repair or a gate are counted
/// apart from the ones the hybrid ran (swift-algorithms #224, swift-system #367).
@Suite("Skipped and empty hybrid selections in the provenance (E92)")
struct SkippedHybridDisclosureTests {
    static func key(_ name: String) -> TestKey {
        TestKey(module: "LibTests", suitePath: [], name: name)
    }

    static func row(_ name: String, _ changeClass: ChangeClass) -> MatrixRow {
        let key = key(name)
        return MatrixRow(
            key: key, baseKey: changeClass == .new ? nil : key, headKey: changeClass == .dropped ? nil : key,
            changeClass: changeClass, framework: SwiftArmRunner.swiftTesting, file: "Tests/LibTests/T.swift", cells: []
        )
    }

    static func result(_ name: String, _ outcome: Outcome) -> TestRunResult {
        TestRunResult(
            key: key(name), runnerID: name, file: "Tests/LibTests/T.swift", cell: CellResult(outcome: outcome)
        )
    }

    private static func skipped(_ arm: Arm) -> ArmResult {
        ArmResult(
            arm: arm, status: .ran,
            statusDetail: "no row is meaningful in \(arm.rawValue), so its test tree was not swapped in (EX-2)"
        )
    }

    static let staleSentence = "ran the same selection"

    /// `pure`'s result after it ran `hybrid`'s selection (EX-6), each selected test passing.
    static func partner(_ pure: Arm, for hybrid: ArmResult, status: ArmStatus = .ran) -> ArmResult {
        let tests = (hybrid.selection?.keys ?? []).map { key in
            TestRunResult(key: key, runnerID: key.name, file: nil, cell: CellResult(outcome: .pass))
        }
        return ArmResult(arm: pure, status: status, selection: hybrid.selection, selectionTests: tests)
    }

    @Test("E92: a skipped hybrid reads skipped, with no selection rerun (swift-system #367's shape)")
    func skippedLine() {
        let rows = [Self.row("a()", .unchanged), Self.row("b()", .unchanged)]
        let lines = HybridSelectionDisclosure.lines([Self.skipped(.r01), Self.skipped(.r10)], rows: rows)
        #expect(lines == [
            "R01 was skipped: no row is meaningful in it, so its test tree was not swapped in, no test ran in it "
                + "and R11 ran no selection for it (EX-2, EX-6)",
            "R10 was skipped: no row is meaningful in it, so its test tree was not swapped in, no test ran in it "
                + "and R00 ran no selection for it (EX-2, EX-6)",
        ])
        #expect(!lines.contains { $0.contains(Self.staleSentence) })
    }

    @Test("E92: only R10 skipped beside an R01 that ran (swift-log #522's shape)")
    func oneSkipped() {
        let rows = [Self.row("a()", .new), Self.row("b()", .unchanged)]
        let r01 = ArmResult(
            arm: .r01, status: .ran, tests: [Self.result("a()", .pass)],
            selection: SelectionSummary(hybrid: .r01, keys: [Self.key("a()")], isFull: false)
        )
        let arms = [r01, Self.skipped(.r10), Self.partner(.r11, for: r01)]
        let lines = HybridSelectionDisclosure.lines(arms, rows: rows)
        #expect(lines.count == 2)
        #expect(lines.first == "R01 ran 1 test(s), the rows meaningful in it (EX-2); R11 ran the same selection, "
            + "and those rows compare its selection cells (EX-6)")
        #expect(lines.last?.hasPrefix("R10 was skipped: ") == true)
    }

    @Test("E92: every meaningful row preassigned DNC reads as such, not as 0 tests run (swift-algorithms #224)")
    func allPreassigned() {
        let names = (1...12).map { "new\($0)()" }
        let rows = names.map { Self.row($0, .new) } + [Self.row("old()", .unchanged)]
        let r01 = ArmResult(
            arm: .r01, status: .ran, tests: names.map { Self.result($0, .dncUnit) },
            selection: SelectionSummary(hybrid: .r01, keys: [], isFull: false), overlay: nil
        )
        let line = HybridSelectionDisclosure.line(r01, partner: nil, rows: rows)
        #expect(line == "R01 ran none of the 12 row(s) meaningful in it (EX-2): 12 read DNC after repair (EX-4), "
            + "so R11 ran no selection for it (EX-6)")
    }

    @Test("E92: a partial selection counts the rows repair and a gate gave a cell")
    func partlyPreassigned() {
        let rows = [
            Self.row("ran1()", .supportAffected), Self.row("ran2()", .new), Self.row("dnc1()", .new),
            Self.row("dnc2()", .supportAffected), Self.row("gated()", .new), Self.row("same()", .unchanged),
        ]
        let gate = Outcome.harnessIncompatible(reason: "ExtraTests: target-missing (SW-9)")
        let r01 = ArmResult(
            arm: .r01, status: .ran,
            tests: [
                Self.result("ran1()", .pass), Self.result("ran2()", .pass), Self.result("dnc1()", .dncUnit),
                Self.result("dnc2()", .dncCollateral), Self.result("gated()", gate),
            ],
            selection: SelectionSummary(hybrid: .r01, keys: [Self.key("ran1()"), Self.key("ran2()")], isFull: false)
        )
        let line = HybridSelectionDisclosure.line(r01, partner: Self.partner(.r11, for: r01), rows: rows)
        #expect(line == "R01 ran 2 of the 5 row(s) meaningful in it (EX-2); the other 3 were not run: 2 read DNC "
            + "after repair (EX-4) and 1 read HARNESS-INCOMPATIBLE from a gated target (SW-9); R11 ran the same "
            + "selection, and those rows compare its selection cells (EX-6)")
    }

    @Test("E92: the run disclosures carry the skipped line in place of EX-6's selection sentence")
    func runDisclosures() {
        let context = Self.context(root: "/nonexistent")
        let rows = [Self.row("t()", .unchanged)]
        let lines = SwiftMatrixPipeline.runDisclosures(
            tier: .two, arms: [Self.skipped(.r01), Self.skipped(.r10)], rows: rows, analysis: context.analysis
        )
        #expect(lines.contains { $0.hasPrefix("R01 was skipped: ") })
        #expect(!lines.contains { $0.contains(Self.staleSentence) })
    }

    @Test("E92: E86's line names only the hybrids that swapped, and is left out when none did")
    func unchangedManifestLine() {
        let drift = Self.unreadUnchangedDrift()
        #expect(drift.unreadButUnchanged)
        #expect(SwiftMatrixPipeline.manifestDisclosures(drift, swapped: []).isEmpty)
        let one = SwiftMatrixPipeline.manifestDisclosures(drift, swapped: [.r01])
        #expect(one.count == 1)
        #expect(one.first?.contains("; R01 swaps the test roots found by SwiftPM convention") == true)
        #expect(one.first?.contains("the hybrids swap") == false)
        #expect(SwiftMatrixPipeline.manifestDisclosures(drift, swapped: [.r01, .r10])
            == [SwiftMatrixPipeline.unchangedManifestDisclosure])
        #expect(SwiftMatrixPipeline.unchangedManifestDisclosure.contains("; the hybrids swap the test roots"))
    }

    @Test("E92: a skipped hybrid records no selection, and its partner reruns nothing for it")
    func skipRecordsNoSelection() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var context = Self.context(root: root)
        context.results[.r11] = ArmResult(arm: .r11, status: .ran)
        context.workspaces[.head] = Self.workspace(.head, at: root)
        context.runners[.r11] = SwiftMatrixPipeline.runner(for: .r11, packageRoot: root, context: context)
        let rows = [Self.row("t()", .unchanged)]

        #expect(SwiftMatrixPipeline.skipSwap(.r10, rows: rows, packageRoot: root, context: &context))
        #expect(context.selections[.r10] == nil)
        #expect(context.results[.r10]?.selection == nil)

        // R01 entered with an empty selection (every meaningful row preassigned): R11 reruns nothing.
        context.results[.r01] = ArmResult(arm: .r01, status: .ran)
        context.selections[.r01] = TestSelection(rowKeys: [], swiftTesting: [], xctest: [])
        SwiftMatrixPipeline.runPartnerSelection(.r11, for: .r01, context: &context)
        let partner = try #require(context.results[.r11])
        #expect(partner.selection == nil)
        #expect(partner.selectionTests.isEmpty)
        #expect(!MatrixRenderer.armDetailLines(partner).contains { $0.contains("selection run for") })
    }

    @Test("E102: a skipped hybrid's fingerprint gives the run's locale reading and spawns no probe")
    func skippedFingerprintReadsTheRunLocale() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var context = Self.context(root: root)
        let reading = LocaleReading.read(LocaleProbeReport(identifier: "de_DE", sample: "1.234,5", runnerSettings: []))
        context.locale = reading
        context.results[.r11] = ArmResult(arm: .r11, status: .ran)
        context.workspaces[.head] = Self.workspace(.head, at: root)
        context.runners[.r11] = SwiftMatrixPipeline.runner(for: .r11, packageRoot: root, context: context)
        let rows = [Self.row("t()", .unchanged)]

        #expect(SwiftMatrixPipeline.skipSwap(.r01, rows: rows, packageRoot: root, context: &context))
        let r01 = try #require(context.results[.r01])
        #expect(r01.fingerprint["locale"] == reading.fingerprintValue)
        #expect(!FileManager.default.fileExists(atPath: FilePath.join(root, "R01/probe")))
    }

    @Test("E92: the new lines carry no deny-listed wording (FI-9)")
    func denyList() {
        let rows = (1...3).map { Self.row("n\($0)()", .new) }
        let partial = ArmResult(
            arm: .r01, status: .ran,
            tests: [Self.result("n2()", .dncUnit), Self.result("n3()", .harnessIncompatible(reason: "x"))],
            selection: SelectionSummary(hybrid: .r01, keys: [Self.key("n1()")], isFull: false)
        )
        let none = ArmResult(
            arm: .r10, status: .ran, tests: [],
            selection: SelectionSummary(hybrid: .r10, keys: [], isFull: true)
        )
        let lines = HybridSelectionDisclosure.lines([Self.skipped(.r01), partial, none], rows: rows)
            + SwiftMatrixPipeline.manifestDisclosures(Self.unreadUnchangedDrift(), swapped: [.r10])
            + [HybridSelectionDisclosure.reasonClause([Self.key("n2()")], tests: partial.tests)]
        #expect(lines.count == 5)
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    // MARK: - Fixtures

    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """

    /// A manifest whose targets are not read (a file-scope `for` over a local array), the same
    /// at both revisions.
    private static func unreadUnchangedDrift() -> ManifestDrift {
        let dynamic = """
            // swift-tools-version: 6.0
            import PackageDescription
            var targets: [Target] = [.target(name: "Lib")]
            for name in ["LibTests"] { targets.append(.testTarget(name: name, dependencies: ["Lib"])) }
            let package = Package(name: "Lib", targets: targets)
            """
        let paths = ["Package.swift", "Sources/Lib/L.swift", "Tests/LibTests/T.swift"]
        let side = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: dynamic, paths: paths), manifest: dynamic,
            manifestName: "Package.swift", paths: paths
        )
        return ManifestDrift(base: side, head: side)
    }

    static func context(root: String) -> ArmContext {
        let path = "Tests/LibTests/T.swift"
        let files = [path: "import Testing\n@Test func t() {}\n"]
        let paths = ["Package.swift", "Sources/Lib/L.swift", path]
        let package = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
        let sources = files.keys.sorted().map { SourceFile(path: $0, contents: files[$0] ?? "") }
        let side = SwiftRevisionAnalysis.Side(
            snapshot: SwiftTestInventory.snapshot(of: sources), sources: sources, package: package
        )
        let analysis = SwiftRevisionAnalysis(
            result: RevisionPairFixture.classify(base: files, head: files), base: side, head: side
        )
        let request = MatrixRequest(
            repository: GitRepository(root: root),
            selection: RevisionSelection(base: "b", baseSelection: "given", head: "h", headSelection: "given"),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: root), toolVersion: "test"
        )
        return ArmContext(
            scratch: root, analysis: analysis, streamVersion: "6.4",
            toolchain: "Apple Swift version 6.4.1 (swiftlang-6.4.1.0.1 clang-1700.0.0.1)", request: request
        )
    }

    static func workspace(_ revision: Revision, at root: String) -> SwiftWorkspace {
        SwiftWorkspace(
            production: revision, workspaceRoot: root, packageRoot: root, logDirectory: root,
            settings: ArmSettings(scratchRoot: root)
        )
    }

    static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-e92-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
}

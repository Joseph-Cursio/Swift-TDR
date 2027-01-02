import Foundation
import Synchronization
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// NFR-15, SM-8 (E94): the pipeline times every phase with the request's monotonic clock and books it
/// to the arm whose test tree it served. The processes here fail at once (their package directory
/// does not exist), so each takes exactly one tick of the injected clock.
@Suite("Pipeline timing: each phase booked to its arm (NFR-15, SM-8, E94)")
struct PipelineTimingTests {
    /// A clock that reads one second later each time it is read.
    final class Ticker: Sendable {
        private let value = Mutex(0.0)

        var clock: RunClock {
            RunClock { [self] in value.withLock { $0 += 1; return $0 } }
        }
    }

    @Test("SwiftArmRunner: the channel's run, EX-9's reruns and EX-5's repeats are timed apart, per process")
    func runnerProcesses() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let context = Self.context(root: root, clock: Ticker().clock)
        var runner = SwiftMatrixPipeline.runner(for: .r11, packageRoot: Self.missing(root), context: context)

        _ = runner.run(selection: nil, preassigned: [])
        let run = runner.takeTiming()
        // One run of the channel, read nothing, so the test reran alone (EX-9).
        #expect(run.runs == [SwiftArmRunner.swiftTesting: PhaseTime(seconds: 1, times: 1)])
        #expect(run.reruns == PhaseTime(seconds: 1, times: 1))
        #expect(run.repeats.isEmpty)
        #expect(runner.takeTiming() == TestProcessTiming())

        let test = PendingTest(try #require(context.analysis.head.snapshot.entries.first))
        _ = runner.repeated([test], times: 2)
        let repeats = runner.takeTiming()
        #expect(repeats.repeats == PhaseTime(seconds: 2, times: 2))
        #expect(repeats.runs.isEmpty && repeats.reruns.isEmpty)
        #expect(runner.activity == .run)
    }

    @Test("SwiftWorkspace: every swift build process is timed; ArmContext books repair as the arm's build")
    func workspaceBuilds() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let clock = Ticker().clock
        var context = Self.context(root: root, clock: clock)
        var workspace = Self.workspace(.head, root: root, clock: clock)
        _ = workspace.build(["--show-bin-path"], label: "bin-path")
        #expect(workspace.buildTime == PhaseTime(seconds: 1, times: 1))
        #expect(workspace.takeBuildTime() == PhaseTime(seconds: 1, times: 1))
        #expect(workspace.takeBuildTime().isEmpty)

        let before = workspace.builds
        let scope = RepairScope(PackageTargets(context.analysis.head.package))
        let state = context.repair(.r11, scope, workspace: &workspace)
        let builds = workspace.builds - before
        #expect(builds >= 3, "the bin-path query, the first round and the final build at least")
        let timing = try #require(context.timing[.r11])
        // The wall time of repair: two ticks per build process, plus the start and end readings.
        #expect(timing.build == PhaseTime(seconds: Double(2 * builds + 1), times: builds))
        #expect(timing.repairRounds == state.rounds.count)
        #expect(timing.tests.isEmpty && timing.swap.isEmpty && timing.rebuild.isEmpty)
    }

    @Test("A swap back books its re-entry build as rebuild and the rest as swap; a tree on disk books nothing")
    func swapBack() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        for (path, text) in Self.files {
            try fixture.write(path, text)
        }
        let commit = try fixture.commit("base")
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let clock = Ticker().clock
        var context = Self.context(root: root, clock: clock, repository: fixture.repository, commit: commit)
        let package = context.analysis.base.package
        context.plans[.r01] = OverlayPlan(production: package, tests: package, gated: [:])
        var workspace = Self.workspace(.base, root: root, clock: clock)

        #expect(SwiftMatrixPipeline.timedSwap(&workspace, to: .r00, context: &context))
        #expect(context.timing.isEmpty)

        // R01's tree is on disk; R00's was entered before, so going back re-enters it with a build.
        workspace.testsOnDisk = .head
        workspace.states[.base] = WorkspaceState()
        let ready = SwiftMatrixPipeline.timedSwap(&workspace, to: .r00, context: &context)
        #expect(!ready, "the re-entry build cannot run in a missing package directory")
        #expect(workspace.testsOnDisk == .base)
        let timing = try #require(context.timing[.r00])
        // Ticks: start, two builds (bin-path query and re-entry) of two ticks each, end.
        #expect(timing.rebuild == PhaseTime(seconds: 2, times: 2))
        #expect(timing.swap == PhaseTime(seconds: 3, times: 1))
        #expect(timing.build.isEmpty)
        #expect(context.timing[.r01] == nil)
    }

    @Test("EX-6: a pure arm's run of its partner's selection is booked as its selection runs, not its own")
    func partnerSelection() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let clock = Ticker().clock
        var context = Self.context(root: root, clock: clock)
        let entry = try #require(context.analysis.head.snapshot.entries.first)
        let key = PendingTest(entry).key
        context.results[.r01] = ArmResult(arm: .r01, status: .ran)
        context.selections[.r01] = TestSelection(
            rowKeys: [key], swiftTesting: [.init(SwiftTestFilter.swiftTesting(key), key: key)], xctest: []
        )
        context.results[.r11] = ArmResult(arm: .r11, status: .ran)
        context.workspaces[.head] = Self.workspace(.head, root: root, clock: clock)
        context.runners[.r11] = SwiftMatrixPipeline.runner(for: .r11, packageRoot: Self.missing(root), context: context)

        SwiftMatrixPipeline.runPartnerSelection(.r11, for: .r01, context: &context)
        let timing = try #require(context.timing[.r11])
        #expect(timing.selectionTests == [SwiftArmRunner.swiftTesting: PhaseTime(seconds: 1, times: 1)])
        #expect(timing.tests.isEmpty)
        #expect(timing.reruns == PhaseTime(seconds: 1, times: 1))
        #expect(timing.swap.isEmpty, "R11's tree was already on disk")
    }

    @Test("A workspace that cannot be written still books its export (NFR-4)")
    func exportBooked() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let repository = GitRepository(root: Self.missing(root))
        var context = Self.context(root: root, clock: Ticker().clock, repository: repository)
        SwiftMatrixPipeline.runPure(.base, context: &context)
        #expect(context.results[.r00]?.status == .infra)
        let timing = try #require(context.timing[.r00])
        #expect(timing.export == PhaseTime(seconds: 1, times: 1))
        #expect(timing.build.isEmpty && timing.resolution.isEmpty)
    }

    @Test("SM-8: the block lists the tier's arms in order and takes head build+test from R11 only when it ran")
    func runTiming() {
        var context = Self.context(root: "/nonexistent", clock: Ticker().clock)
        context.book(.r11) { timing in
            timing.export.add(5)
            timing.resolution.add(2)
            timing.build.add(30, times: 3)
            timing.tests[SwiftArmRunner.swiftTesting] = PhaseTime(seconds: 8, times: 1)
            timing.selectionTests[SwiftArmRunner.swiftTesting] = PhaseTime(seconds: 4, times: 1)
            timing.repeats.add(6)
        }
        context.book(.r00) { $0.build.add(20) }
        let ran = SwiftMatrixPipeline.timing(
            context, classificationSeconds: 1, findingsSeconds: 1, totalSeconds: 100, headRan: true
        )
        #expect(ran.arms.map(\.arm) == [.r00, .r01, .r10, .r11])
        #expect(ran.arms[1].isEmpty && ran.arms[2].isEmpty)
        #expect(ran.headBuildTestSeconds == 40)
        #expect(ran.multiplier == 2.5)
        let failed = SwiftMatrixPipeline.timing(
            context, classificationSeconds: 1, findingsSeconds: 1, totalSeconds: 100, headRan: false
        )
        #expect(failed.headBuildTestSeconds == nil)
        #expect(failed.multiplier == nil)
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

    private static let files = [
        "Package.swift": manifest,
        "Sources/Lib/L.swift": "public let one = 1\n",
        "Tests/LibTests/T.swift": "import Testing\n@Test func t() {}\n",
    ]

    static func context(
        root: String,
        clock: RunClock,
        repository: GitRepository? = nil,
        commit: String = "b",
        testFiles: [String: String]? = nil
    ) -> ArmContext {
        let contents = files.filter { testFiles == nil || !$0.key.hasPrefix("Tests/") }
            .merging(testFiles ?? [:]) { $1 }
        let paths = contents.keys.sorted()
        let package = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
        let sources = paths.filter { $0.hasPrefix("Tests/") }.map { SourceFile(path: $0, contents: contents[$0] ?? "") }
        let side = SwiftRevisionAnalysis.Side(
            snapshot: SwiftTestInventory.snapshot(of: sources), sources: sources, package: package
        )
        let tests = Dictionary(uniqueKeysWithValues: sources.map { ($0.path, $0.contents) })
        let analysis = SwiftRevisionAnalysis(
            result: RevisionPairFixture.classify(base: tests, head: tests), base: side, head: side
        )
        var request = MatrixRequest(
            repository: repository ?? GitRepository(root: root),
            selection: RevisionSelection(base: commit, baseSelection: "given", head: commit, headSelection: "given"),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: root), toolVersion: "test"
        )
        request.clock = clock
        return ArmContext(
            scratch: root, analysis: analysis, streamVersion: "6.4",
            toolchain: "Apple Swift version 6.4.1 (swiftlang-6.4.1.0.1 clang-1700.0.0.1)", request: request
        )
    }

    /// A workspace whose files go to `root` and whose builds run in a directory that does not exist.
    private static func workspace(_ revision: Revision, root: String, clock: RunClock) -> SwiftWorkspace {
        SwiftWorkspace(
            production: revision, workspaceRoot: root, packageRoot: missing(root), logDirectory: root,
            settings: ArmSettings(scratchRoot: root), clock: clock
        )
    }

    private static func missing(_ root: String) -> String {
        FilePath.join(root, "missing-package")
    }

    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-e94-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
}

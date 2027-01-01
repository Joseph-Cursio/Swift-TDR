import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E101 through the real pipeline (#21, #22): a head that adds a free Swift Testing function that traps.
/// Its key sorts after every suite test's, so before E101 it fell past the rerun limit and read
/// UNATTRIBUTED with its neighbours. A small limit keeps each run short. Builds both commits, so it runs
/// only with `TD_REVIEW_E2E=1`. Cells and findings only; process counts depend on the machine's width.
@Suite(
    "EX-9 reruns end to end: a free trap past the old limit is CRASH (E101, TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct CrashRerunEndToEndTests {
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            platforms: [.macOS(.v14)],
            targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """

    /// `count` suite tests, each running `body` before a passing expectation.
    private static func crowd(_ count: Int, async: Bool, body: String) -> String {
        let tests = (0..<count).map { index in
            "    @Test func t\(String(1_000 + index).dropFirst())() \(async ? "async throws " : ""){\n"
                + "        \(body)\n        #expect(one == 1)\n    }"
        }
        return "import Foundation\nimport Lib\nimport Testing\n\n@Suite struct Crowd {\n"
            + tests.joined(separator: "\n") + "\n}\n"
    }

    /// Runs tier 0 on a base with `crowd` and a head adding `trap`, with a limit of `limit` rerun processes.
    private static func report(crowd: String, trap: String, limit: Int) throws -> MatrixReport {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/L.swift", "public let one = 1\n")
        try fixture.write("Tests/LibTests/Crowd.swift", crowd)
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/Traps.swift", trap)
        let head = try fixture.commit("head")
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-e101-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let request = MatrixRequest(
            repository: fixture.repository,
            selection: RevisionSelection(base: base, baseSelection: "given", head: head, headSelection: "given"),
            packagePrefix: "", tier: .zero,
            settings: ArmSettings(scratchRoot: scratch.path, rerunProcessLimit: limit), toolVersion: "test"
        )
        return try SwiftMatrixPipeline.run(request)
    }

    private static func check(_ report: MatrixReport, crowd count: Int) throws {
        let trap = try #require(report.rows.first { $0.key.name == "traps()" && $0.key.suitePath.isEmpty })
        #expect(trap.key.description == "LibTests/traps()")
        #expect(trap.outcome(.r11) == .crash)
        #expect(trap.verdict?.primary == .n04)
        let crowd = report.rows.filter { $0.key.suitePath == ["Crowd"] }
        #expect(crowd.count == count)
        let notPassing = crowd.filter { $0.outcome(.r11) != .pass }.map { row in
            "\(row.key): \(String(describing: row.outcome(.r11)))"
        }
        #expect(notPassing.isEmpty, "\(notPassing)")
        #expect(report.findings?.runFindings.contains { $0.rule == .cr1 } == false)
        let warnings = report.arms.first { $0.arm == .r11 }?.warnings ?? []
        #expect(!warnings.contains { $0.contains("UNATTRIBUTED") }, "\(warnings)")
    }

    @Test("(a) sync: 40 suite tests sleeping 0.5 s, a free trap, a limit of 16 rerun processes")
    func sync() throws {
        let trap = "import Testing\n\n@Test func traps() {\n    fatalError(\"planted\")\n}\n"
        let report = try Self.report(
            crowd: Self.crowd(40, async: false, body: "Thread.sleep(forTimeInterval: 0.5)"), trap: trap, limit: 16
        )
        try Self.check(report, crowd: 40)
    }

    @Test("(b) async: 60 suite tests sleeping 1 s, a free trap after 200 ms, limit 20 rerun processes (halving)")
    func async() throws {
        let trap = "import Testing\n\n@Test func traps() async throws {\n"
            + "    try await Task.sleep(for: .milliseconds(200))\n    fatalError(\"planted\")\n}\n"
        let report = try Self.report(
            crowd: Self.crowd(60, async: true, body: "try await Task.sleep(for: .seconds(1))"), trap: trap, limit: 20
        )
        try Self.check(report, crowd: 60)
    }
}

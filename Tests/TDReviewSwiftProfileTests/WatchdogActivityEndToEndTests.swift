import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E110 and E111 through the real pipeline, each with a 5 s watchdog. Builds both commits, so it runs only with
/// `TD_REVIEW_E2E=1`.
///
/// E110: under `--build-system swiftbuild` SwiftPM writes the channel file and the console only when `swift test`
/// exits, so before E110 a Swift Testing target that ran longer than the watchdog was stopped though its tests kept
/// ending. A target of six serialized 2 s tests (12 s), and a second target with one test silent for 8 s, which must
/// still read TIMEOUT. Which tests run alone depends on timing (a helper that starts just before the watchdog fires
/// is killed with it, so its first test may become a suspect), but the six always end in one together run of about
/// 12 s, which E110 must not stop.
///
/// E111: once the watchdog fired, SwiftPM starts the remaining targets' helpers, each killed at the next session
/// scan; tests one started before that were read as running when the run was stopped. A target of two serialized
/// silent tests that SwiftPM runs first (it runs targets in reverse order of name), and one of four 1 s tests: before
/// E111 the four read UNATTRIBUTED in both arms and 6 tests ran alone.
@Suite(
    "SW-20's watchdog end to end: long targets go on, later helpers are not suspects (E110, E111, TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct WatchdogActivityEndToEndTests {
    private static let steady: String = {
        let tests = (1...6).map { index in
            "    @Test func step\(index)() async throws {\n"
                + "        try await Task.sleep(for: .seconds(2))\n        #expect(one == 1)\n    }"
        }
        return "import Lib\nimport Testing\n\n@Suite(.serialized) struct Steady {\n"
            + tests.joined(separator: "\n") + "\n}\n"
    }()

    private static let slow = "import Lib\nimport Testing\n\n@Test func silent() async throws {\n"
        + "    try await Task.sleep(for: .seconds(8))\n    #expect(one == 1)\n}\n"

    /// Tier 0 of `files` (base), with `headNote` added at head, under a 5 s watchdog.
    private func report(
        _ files: [String: String],
        manifest: String,
        headNote: String,
        rerunProcessLimit: Int = 100,
        overtimeProcessLimit: Int = 300
    ) throws -> MatrixReport {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/L.swift", "public let one = 1\n")
        for (path, contents) in files.sorted(by: { $0.key < $1.key }) {
            try fixture.write(path, contents)
        }
        let base = try fixture.commit("base")
        try fixture.write(headNote, "// head\n")
        let head = try fixture.commit("head")
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-watchdog-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let request = MatrixRequest(
            repository: fixture.repository,
            selection: RevisionSelection(base: base, baseSelection: "given", head: head, headSelection: "given"),
            packagePrefix: "", tier: .zero,
            settings: ArmSettings(
                scratchRoot: scratch.path, watchdog: 5, rerunProcessLimit: rerunProcessLimit,
                overtimeProcessLimit: overtimeProcessLimit
            ),
            toolVersion: "test"
        )
        return try SwiftMatrixPipeline.run(request)
    }

    private static func manifest(_ targets: [String]) -> String {
        let lines = targets.map { name in
            "        .testTarget(name: \"\(name)\", dependencies: [\"Lib\"]),"
        }
        let tests = lines.joined(separator: "\n")
        return """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Lib",
                platforms: [.macOS(.v14)],
                targets: [
                    .target(name: "Lib"),
            \(tests)
                ]
            )
            """
    }

    @Test("Six 2 s tests in one target pass under a 5 s watchdog; an 8 s silent test still reads TIMEOUT")
    func longTarget() throws {
        let report = try report(
            ["Tests/LibTests/Steady.swift": Self.steady, "Tests/SlowTests/Slow.swift": Self.slow],
            manifest: Self.manifest(["LibTests", "SlowTests"]), headNote: "Tests/LibTests/Note.swift"
        )
        for arm in [Arm.r00, .r11] {
            let rows = report.rows.filter { $0.key.suitePath == ["Steady"] }
            #expect(rows.count == 6)
            let notPassing = rows.filter { $0.outcome(arm) != .pass }.map { row in
                "\(row.key): \(String(describing: row.outcome(arm)))"
            }
            #expect(notPassing.isEmpty, "\(arm): \(notPassing)")
            let silent = try #require(report.rows.first { $0.key.name == "silent()" })
            #expect(silent.outcome(arm) == .timeout, "\(arm)")
            let result = try #require(report.arms.first { $0.arm == arm })
            #expect(!result.warnings.contains { $0.contains("UNATTRIBUTED") }, "\(arm): \(result.warnings)")
            // silent(), and step1() if its helper started just before the watchdog fired (one started after is not
            // a suspect, E111). Before E110 each stopped together run of the six made its running test a suspect too.
            #expect(result.isolatedReruns <= 2, "\(arm): \(result.isolatedReruns) tests ran alone")
        }
    }

    private static let silentPair: String = {
        let tests = ["x", "y"].map { name in
            "    @Test func \(name)() async throws {\n"
                + "        try await Task.sleep(for: .seconds(8))\n        #expect(one == 1)\n    }"
        }
        return "import Lib\nimport Testing\n\n@Suite(.serialized) struct Silent {\n"
            + tests.joined(separator: "\n") + "\n}\n"
    }()

    private static let quick: String = {
        let tests = (1...4).map { index in
            "    @Test func q\(index)() async throws {\n"
                + "        try await Task.sleep(for: .seconds(1))\n        #expect(one == 1)\n    }"
        }
        return "import Lib\nimport Testing\n\nstruct Quick {\n" + tests.joined(separator: "\n") + "\n}\n"
    }()

    @Test("Four 1 s tests in a target run after stopped ones pass, and only the two silent tests run alone")
    func laterHelper() throws {
        // ZTests runs before BTests (reverse order of name).
        let report = try report(
            ["Tests/ZTests/Silent.swift": Self.silentPair, "Tests/BTests/Quick.swift": Self.quick],
            manifest: Self.manifest(["ZTests", "BTests"]), headNote: "Tests/BTests/Note.swift"
        )
        for arm in [Arm.r00, .r11] {
            let quickRows = report.rows.filter { $0.key.suitePath == ["Quick"] }
            #expect(quickRows.count == 4)
            let notPassing = quickRows.filter { $0.outcome(arm) != .pass }.map { row in
                "\(row.key): \(String(describing: row.outcome(arm)))"
            }
            #expect(notPassing.isEmpty, "\(arm): \(notPassing)")
            let silent = report.rows.filter { $0.key.suitePath == ["Silent"] }
            #expect(silent.map { $0.outcome(arm) } == [.timeout, .timeout], "\(arm)")
            let result = try #require(report.arms.first { $0.arm == arm })
            #expect(!result.warnings.contains { $0.contains("UNATTRIBUTED") }, "\(arm): \(result.warnings)")
            #expect(result.isolatedReruns == 2, "\(arm): \(result.isolatedReruns) tests ran alone")
        }
    }

    @Test("XCTest: the test that hung is rerun before failures the console does not explain (E112)")
    func stoppedXCTestRun() throws {
        // A process that exits in `class func setUp` leaves nothing on the console, as one killed there does.
        let silent = "    override class func setUp() { exit(3) }\n    func testA() {}\n    func testB() {}\n"
        let source = "import Foundation\nimport XCTest\n\nfinal class Silent: XCTestCase {\n\(silent)}\n\n"
            + "final class ZHang: XCTestCase {\n    func testHang() { sleep(600) }\n}\n"
        let report = try report(
            ["Tests/LibTests/Tests.swift": source], manifest: Self.manifest(["LibTests"]),
            headNote: "Tests/LibTests/Note.swift", rerunProcessLimit: 1, overtimeProcessLimit: 0
        )
        for arm in [Arm.r00, .r11] {
            let outcomes = Dictionary(uniqueKeysWithValues: report.rows.map { ($0.key.name, $0.outcome(arm)) })
            #expect(outcomes == ["testA": .unattributed, "testB": .unattributed, "testHang": .timeout], "\(arm)")
            let result = try #require(report.arms.first { $0.arm == arm })
            #expect(result.isolatedReruns == 1, "\(arm)")
        }
    }
}

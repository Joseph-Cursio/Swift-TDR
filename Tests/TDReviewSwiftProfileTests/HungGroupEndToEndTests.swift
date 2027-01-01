import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E121 (#48) through the real pipeline: a test that blocks the main thread holds every `@MainActor` test of its
/// process, so all of them were running when the watchdog stopped it. A small rerun limit keeps the crowds small.
/// Builds both commits, so it runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "EX-9 end to end: hangs past the rerun limit, and tests that hang only together (E121, TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct HungGroupEndToEndTests {
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            platforms: [.macOS(.v14)],
            targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """

    /// 30 tests on the main actor, each waiting 200 ms.
    private static let crowd: String = {
        let tests = (10..<40).map { index in
            "    @Test func t\(index)() async throws {\n"
                + "        try await Task.sleep(for: .milliseconds(200))\n        #expect(one == 1)\n    }"
        }
        return "import Lib\nimport Testing\n\n@MainActor @Suite struct Crowd {\n"
            + tests.joined(separator: "\n") + "\n}\n"
    }()

    private static func hang(_ suite: String) -> String {
        "import Foundation\nimport Testing\n\n@MainActor @Suite struct \(suite) {\n"
            + "    @Test func hang() { Thread.sleep(forTimeInterval: 9_000) }\n}\n"
    }

    /// `waits()` hangs only when `starts()` begins in the same process.
    private static let pair = """
        import Foundation
        import Testing

        final class Flag: @unchecked Sendable {
            private let lock = NSLock()
            private var set = false
            func raise() { lock.withLock { set = true } }
            var isRaised: Bool { lock.withLock { set } }
        }
        let started = Flag()

        @MainActor @Suite struct APair {
            @Test func waits() {
                for _ in 0..<20 where !started.isRaised { Thread.sleep(forTimeInterval: 0.1) }
                if started.isRaised { Thread.sleep(forTimeInterval: 9_000) }
            }
        }

        @Suite struct ZPair {
            @Test func starts() async throws {
                started.raise()
                try await Task.sleep(for: .seconds(3))
            }
        }

        """

    /// Tier 0 of a base with `files` and a head that adds `added`, under a 5 s watchdog.
    private static func report(
        _ files: [String: String], added: [String: String], limit: Int
    ) throws -> MatrixReport {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/L.swift", "public let one = 1\n")
        for (path, contents) in files.sorted(by: { $0.key < $1.key }) {
            try fixture.write(path, contents)
        }
        let base = try fixture.commit("base")
        for (path, contents) in added.sorted(by: { $0.key < $1.key }) {
            try fixture.write(path, contents)
        }
        let head = try fixture.commit("head")
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-e121-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let request = MatrixRequest(
            repository: fixture.repository,
            selection: RevisionSelection(base: base, baseSelection: "given", head: head, headSelection: "given"),
            packagePrefix: "", tier: .zero,
            settings: ArmSettings(scratchRoot: scratch.path, watchdog: 5, rerunProcessLimit: limit),
            toolVersion: "test"
        )
        return try SwiftMatrixPipeline.run(request)
    }

    /// R11's rows whose outcome is not PASS, by key.
    private static func notPassing(_ report: MatrixReport) -> [String: Outcome?] {
        let rows = report.rows.filter { $0.outcome(.r11) != .pass }
        return Dictionary(rows.map { ($0.key.description, $0.outcome(.r11)) }) { first, _ in first }
    }

    private static func warnings(_ report: MatrixReport) -> [String] {
        report.arms.first { $0.arm == .r11 }?.warnings ?? []
    }

    @Test("A hang in each half of 32 running tests, a limit of 12 reruns: both TIMEOUT, the crowd passes")
    func bothHalves() throws {
        let report = try Self.report(
            ["Tests/LibTests/Crowd.swift": Self.crowd],
            added: ["Tests/LibTests/A.swift": Self.hang("AHang"), "Tests/LibTests/Z.swift": Self.hang("ZHang")],
            limit: 12
        )
        #expect(Self.notPassing(report) == [
            "LibTests.AHang/hang()": .timeout, "LibTests.ZHang/hang()": .timeout,
        ])
        #expect(!Self.warnings(report).contains { $0.contains("UNATTRIBUTED") }, "\(Self.warnings(report))")
    }

    @Test("A test that hangs only after another in its process: both named, it is UNATTRIBUTED, the others pass")
    func pair() throws {
        let report = try Self.report(
            ["Tests/LibTests/Crowd.swift": Self.crowd], added: ["Tests/LibTests/Pair.swift": Self.pair], limit: 28
        )
        // `starts()` had ended, passing, when the watchdog fired.
        #expect(Self.notPassing(report) == ["LibTests.APair/waits()": .unattributed])
        #expect(Self.warnings(report).contains {
            $0.hasSuffix("LibTests.APair/waits(), LibTests.ZPair/starts()")
        }, "\(Self.warnings(report))")
    }

    @Test("XCTest: 60 tests past a limit of 2 reruns run together, and pass")
    func xctest() throws {
        // More hangs than SwiftPM has workers, so it does not start the crowd before the watchdog fires.
        let count = ProcessInfo.processInfo.activeProcessorCount + 2
        let hangs = (10..<(10 + count)).map { "    func test\($0)() { if stuck { sleep(9_000) } }" }
        let quick = (10..<70).map { "    func test\($0)() { XCTAssertEqual(one, 1) }" }
        let file = { (name: String, body: [String]) in
            "import Foundation\nimport Lib\nimport XCTest\n\nfinal class \(name): XCTestCase {\n"
                + body.joined(separator: "\n") + "\n}\n"
        }
        let report = try Self.report(
            [
                "Tests/LibTests/Crowd.swift": file("Crowd", quick), "Tests/LibTests/A.swift": file("AHang", hangs),
                "Tests/LibTests/Stuck.swift": "let stuck = false\n",
            ],
            added: ["Tests/LibTests/Stuck.swift": "let stuck = true\n"], limit: 2
        )
        let crowdRows = report.rows.filter { $0.key.suitePath == ["Crowd"] }
        let stuck = report.rows.filter { $0.key.suitePath == ["AHang"] }
        #expect(crowdRows.count == 60)
        let passed = crowdRows.filter { $0.outcome(.r11) == .pass }.count
        let timeouts = stuck.filter { $0.outcome(.r11) == .timeout }.count
        #expect(passed == 60 && timeouts >= 4, "\(passed) pass, \(timeouts) time out; \(Self.warnings(report))")
    }
}

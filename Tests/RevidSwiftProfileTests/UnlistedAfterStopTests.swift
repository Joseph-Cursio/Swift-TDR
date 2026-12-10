import RevidCore
@testable import RevidSwiftProfile
import Testing

/// E111: after a stopped first run, only the candidates of a module no test process listed wait in the pool.
@Suite("E111: candidates a stopped run's reading does not list")
struct UnlistedAfterStopTests {
    private static func entry(_ module: String, _ name: String) -> InventoryEntry {
        InventoryEntry(
            key: TestKey(module: module, suitePath: ["S"], name: name),
            file: "Tests/\(module)/S.swift",
            span: LineSpan(start: 1, end: 2),
            framework: "swift-testing",
            bodyHash: "h"
        )
    }

    @Test("A module whose process died before or while listing its tests is pending; a listed one's gap is not")
    func unlistedModules() {
        let listed = Self.result("ATests", "a()", .startedWhenProcessDied)
        let partial = Self.result("CTests", "c1()", .notStartedWhenProcessDied)
        let reading = RunReading(
            channel: SwiftTestingStreamReader.channel,
            channelVersion: "6.4",
            capabilities: SwiftChannelCapabilities.swiftTesting(assertionSite: false),
            tests: [listed, partial],
            processes: [
                ProcessSegment(index: 0, modules: ["ATests"], completed: false, testCount: 1),
                ProcessSegment(index: 1, modules: ["CTests"], completed: false, testCount: 1, listedAll: false),
            ],
            warnings: []
        )
        // ATests listed a() and started its run, so its compiled-out entry is not pending. BTests's process listed
        // nothing; CTests's died while listing, so c2() is pending and c1(), already in the reading, is not repeated.
        let candidates = [
            Self.entry("BTests", "q2()"), Self.entry("ATests", "a()"), Self.entry("ATests", "linuxOnly()"),
            Self.entry("CTests", "c2()"), Self.entry("CTests", "c1()"), Self.entry("BTests", "q1()"),
        ]
        let pending = SwiftArmRunner.unlistedAfterStop(candidates, reading: reading)
        #expect(pending.map(\PendingTest.key.description) == ["BTests.S/q1()", "BTests.S/q2()", "CTests.S/c2()"])
        #expect(pending.allSatisfy { !$0.running })
    }

    private static func result(_ module: String, _ name: String, _ reason: UnresolvedReason) -> TestRunResult {
        TestRunResult(
            key: TestKey(module: module, suitePath: ["S"], name: name),
            runnerID: "\(module).S/\(name)/S.swift:1:2",
            file: "Tests/\(module)/S.swift",
            unresolved: reason
        )
    }
}

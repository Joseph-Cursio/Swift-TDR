import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-3, SW-26, E112: the XCTest console of `Probes/XCTestConsoleProbe`, captured on macOS and Linux
/// with Swift 6.4.4.
@Suite("XCTest consoles of macOS and Linux (SW-26)")
struct XCTestConsoleProbeTests {
    enum Platform: String, CaseIterable {
        case macOS = "swift-6.4.4"
        case linux = "swift-6.4.4-linux"
    }

    private static let root = StreamProbeCaptures.probeRoot
        .deletingLastPathComponent().appendingPathComponent("XCTestConsoleProbe", isDirectory: true)
    private static let shapes = "Tests/FirstTests/Shapes.swift"

    /// What both platforms read; where they differ, see ``differences``.
    private static let expected: [String: String] = [
        "FirstTests.SameNames/testThrows": "ERROR",
        "FirstTests.SameNames/testExits": "CRASH",
        "FirstTests.SameNames/testTraps": "CRASH",
        "FirstTests.SameNames/testFails": "FAIL@A",
        "FirstTests.SameNames/testFailsInOne": "PASS",
        "SecondTests.SameNames/testThrows": "ERROR",
        "SecondTests.SameNames/testExits": "CRASH",
        "SecondTests.SameNames/testTraps": "CRASH",
        "SecondTests.SameNames/testFails": "FAIL@A",
        "SecondTests.SameNames/testFailsInOne": "FAIL@A",
        "FirstTests.Shapes/testUnwrap": "FAIL@A",
        "FirstTests.Shapes/testAssertionThrows": "FAIL@A",
        "FirstTests.Shapes/testTimeout": "FAIL@A",
        "FirstTests.Shapes/testAssertionThenThrows": "FAIL@A",
        "FirstTests.Shapes/testTwoFailures": "FAIL@A",
        "FirstTests.Shapes/testAsyncThrows": "ERROR",
        "FirstTests.Shapes/testAsyncFails": "FAIL@A",
        "FirstTests.Shapes/testMainActorFails": "FAIL@A",
        "FirstTests.Shapes/testFailsWithoutMessage": "FAIL@A",
        "FirstTests.Shapes/testMessageLooksLikeAnIssue": "FAIL@A",
        "FirstTests.Shapes/testInHelper": "FAIL(outside)",
        "FirstTests.Shapes/testSkipsThenNothing": "PASS",
        "FirstTests.Shapes/testExitsWithZero": "PASS",
        "FirstTests.Shapes/testInAnExtension": "FAIL@A",
        "FirstTests.Base/testInherited": "FAIL@A",
        "FirstTests.Crashes/testTrapsOnAnotherThread": "CRASH",
        "FirstTests.Crashes/testDeepTrap": "CRASH",
        "FirstTests.Crashes/testAborts": "CRASH",
        "FirstTests.Crashes/testKilled": "CRASH",
        "FirstTests.Crashes/testFailsThenTraps": "CRASH",
        "FirstTests.Lookalikes/testPrintsAnotherTest": "FAIL@A",
        "FirstTests.Lookalikes/testPrintsAnIssueWithAPath": "FAIL@A",
        "FirstTests.Unfinished/testBeforeTheIssue": "FAIL@A",
        "FirstTests.Unfinished/testBeforeTheLastLine": "FAIL@A",
        "FirstTests.Unfinished/testAroundEveryLine": "FAIL@A",
        "FirstTests.Unfinished/testNamesAFileFirst": "FAIL@A",
        "FirstTests.Unfinished/testThenThrows": "ERROR",
        "FirstTests.Unfinished/testThenExits": "CRASH",
        "FirstTests.Unfinished/testThenTraps": "CRASH",
        "FirstTests.UnfinishedAroundTheTest/testFails": "FAIL@A",
        "FirstTests.UnfinishedAroundTheTest/testExits": "CRASH",
        "FirstTests.FailsInSetUp/testAfterSetUp": "FAIL(setup)",
        "FirstTests.ThrowsInTearDown/testBeforeTearDown": "ERROR",
        "FirstTests.SkipsInSetUp/testSkippedInSetUp": "PASS",
    ]

    private static let differences: [Platform: [String: String]] = [
        .macOS: [
            "FirstTests.Derived/testInherited": "FAIL@A",
            "FirstTests.FailsInClassSetUp/testAfterClassSetUp": "FAIL(outside)",
            // E9 takes any other issue beside an unexpected failure for an exception.
            "FirstTests.Shapes/testTimeoutThenThrows": "ERROR",
        ],
        .linux: [
            // On Linux `swift test` skips `Derived`, which declares no test of its own, and XCTest
            // drops the failure of a class `setUp`.
            "FirstTests.FailsInClassSetUp/testAfterClassSetUp": "PASS",
            "FirstTests.Shapes/testTimeoutThenThrows": "FAIL@A",
        ],
    ]

    private static func read(_ platform: Platform) throws -> RunReading {
        let captures = root.appendingPathComponent("Captures/\(platform.rawValue)")
        let reader = XCTestResultReader(
            packageRoot: "/private/tmp/revid-xctest-probe",
            locator: try StreamProbeCaptures.locator(inPackageAt: root),
            dialect: platform == .linux ? .corelibs : .darwin
        )
        return try reader.read(
            xunit: Data(contentsOf: captures.appendingPathComponent("xctest.xml")),
            console: String(contentsOf: captures.appendingPathComponent("xctest.console.txt"), encoding: .utf8)
        )
    }

    private static func cell(_ id: String, in reading: RunReading) throws -> CellResult {
        try #require(reading.tests.first { $0.runnerID == id }?.cell)
    }

    @Test("Every probe reads its outcome", arguments: Platform.allCases)
    func outcomes(platform: Platform) throws {
        let reading = try Self.read(platform)
        let labels = Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.outcome?.label ?? "none") })
        #expect(labels == Self.expected.merging(Self.differences[platform] ?? [:]) { $1 })
        #expect(reading.warnings.isEmpty)
    }

    @Test("E113: text without a line end is not part of an issue's path", arguments: Platform.allCases)
    func unfinishedText(platform: Platform) throws {
        let reading = try Self.read(platform)
        let file = "Tests/FirstTests/Unfinished.swift"
        for (test, lines) in [
            ("Unfinished/testBeforeTheIssue", [14]), ("Unfinished/testAroundEveryLine", [24, 26]),
            ("Unfinished/testNamesAFileFirst", [32]), ("UnfinishedAroundTheTest/testFails", [60]),
        ] {
            let cell = try Self.cell("FirstTests.\(test)", in: reading)
            #expect(cell.issues.map(\.location) == lines.map { IssueLocation(path: file, line: $0) })
        }
    }

    @Test("Same-named tests of two modules keep their own evidence on Linux, which names no module")
    func sameNames() throws {
        let reading = try Self.read(.linux)
        for module in ["First", "Second"] {
            let tests = "\(module)Tests.SameNames/"
            let file = "Tests/\(module)Tests/SameNames.swift"
            let fails = try #require(try Self.cell(tests + "testFails", in: reading).issues.first)
            #expect(fails.message == "failed - failure in \(module)")
            #expect(fails.location == IssueLocation(path: file, line: 21))
            #expect(try Self.cell(tests + "testExits", in: reading).log?.contains("exit in \(module)\n") == true)
            let traps = try Self.cell(tests + "testTraps", in: reading)
            #expect(traps.log?.contains("Fatal error: trap in \(module)\n") == true)
            #expect(traps.log?.contains("at \(file):17") == true)
            let crash = "\(tests)testTraps' exited with unexpected signal code 5"
            #expect(traps.issues.first?.message.contains(crash) == true)
        }
    }

    @Test("NO-2: an error thrown on Linux is located at the test's declaration, and says so")
    func thrownError() throws {
        let cell = try Self.cell("FirstTests.Shapes/testAsyncThrows", in: Self.read(.linux))
        let issue = try #require(cell.issues.first)
        #expect(cell.issues.count == 1)
        #expect(issue.message == #"threw error "LibError()""#)
        #expect(issue.location == IssueLocation(path: Self.shapes, line: 35))
        #expect(issue.details == [XCTestResultReader.declarationDetail])
        #expect(issue.site == nil)
    }

    @Test("Lines a test prints are not taken for XCTest's on Linux")
    func lookalikes() throws {
        let reading = try Self.read(.linux)
        let printed = try Self.cell("FirstTests.Lookalikes/testPrintsAnotherTest", in: reading)
        #expect(printed.issues.map(\.message) == ["failed - the real failure"])
        let path = try Self.cell("FirstTests.Lookalikes/testPrintsAnIssueWithAPath", in: reading)
        #expect(path.issues.map(\.message) == ["failed - after printed lines"])
        let unwrap = try Self.cell("FirstTests.Shapes/testUnwrap", in: reading)
        #expect(unwrap.issues.map(\.location?.line) == [9])
        let message = try Self.cell("FirstTests.Shapes/testMessageLooksLikeAnIssue", in: reading)
        #expect(message.issues.map(\.message) == ["failed - a : b"])
        #expect(message.issues.first?.details == ["/x/Y.swift:3: error: Shapes.testOther : not this test"])
    }

    @Test("NO-2, E112: a Linux crash log keeps the fatal error and the crashed thread's first frames", arguments: [
        ("testTrapsOnAnotherThread", "Fatal error: trap in a task"),
        ("testDeepTrap", "Fatal error: deep trap"),
        ("testFailsThenTraps", "Fatal error: after a failure"),
    ])
    func crashLog(test: String, error: String) throws {
        let log = try #require(try Self.cell("FirstTests.Crashes/\(test)", in: Self.read(.linux)).log)
        #expect(log.contains(error))
        #expect(log.contains("at Sources/ConsoleLib/ConsoleLib.swift:11"))
        #expect(log.utf8.count <= CellResult.logLimit)
        #expect(!log.contains("[log truncated]"))
        #expect(!log.contains("Registers:"))
        // NFR-1: no address of this run.
        #expect(log.firstMatch(of: /0x[0-9a-f]{6,}/) == nil)
    }
}

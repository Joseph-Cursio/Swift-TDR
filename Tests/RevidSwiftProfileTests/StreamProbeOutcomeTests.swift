import Foundation
import RevidCore
import RevidSwiftProfile
import Testing

/// SW-1, SW-1a, SW-1b, SW-3, SW-19, NO-1–NO-3 against the streams the M0 probe captured on
/// Swift 6.4 (`Probes/StreamProbe/Captures/swift-6.4`).
@Suite("M0 probe captures: every probe test reads the outcome its display name states")
struct StreamProbeOutcomeTests {
    /// Each Swift Testing probe's function name and expected outcome label.
    static let swiftTestingExpected: [String: String] = [
        "passes()": "PASS",
        "failsAtExpect()": "FAIL@A",
        "failsAtRequire()": "FAIL@A",
        "failsTwice()": "FAIL@A",
        "recordsIssue()": "FAIL@A",
        "recordsError()": "FAIL@A",
        "throwsError()": "ERROR",
        "disabled()": "SKIPPED",
        "conditionFalse()": "SKIPPED",
        "knownIssueRecorded()": "XFAIL",
        "knownIssueThrown()": "XFAIL",
        "knownIssueNotRecorded()": "XPASS",
        "intermittentNotRecorded()": "PASS",
        "intermittentRecorded()": "XFAIL",
        "warningOnly()": "PASS",
        "parameterised(value:)": "FAIL@A",
        "parameterisedPass(value:)": "PASS",
        "afterFailingInit()": "ERROR",
        "nested()": "PASS",
        "freeFunction()": "PASS",
        "afterRecordingInit()": "FAIL(setup)",
        "insideDisabledSuite()": "SKIPPED",
        "failsInHelper()": "FAIL(outside)",
        "cancels()": "CANCELLED",
        "insideCancelledSuite()": "CANCELLED",
        "afterScopeIssue()": "FAIL(setup)",
        "cancelsOneCase(value:)": "CANCELLED",
        "conditionThrows()": "ERROR",
        "`PASS: a raw identifier / with a slash and v1.2`()": "PASS",
        "`PASS in a raw-named suite`()": "PASS",
    ]

    private static func labels(_ reading: RunReading) -> [String: String] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.key.name, $0.outcome?.label ?? "unresolved") })
    }

    @Test("Every Swift Testing probe maps to its outcome, at stream versions 6.4 and 6.3", arguments: ["6.4", "6.3"])
    func swiftTestingOutcomes(version: String) throws {
        let reading = try StreamProbeCaptures.readStream("stream-\(version)", version: version)
        #expect(Self.labels(reading) == Self.swiftTestingExpected)
        #expect(reading.warnings.isEmpty)
        #expect(reading.unresolved.isEmpty)
        let completed = reading.processes.map(\.completed)
        #expect(!completed.contains(false))
        #expect(reading.capabilities.assertionSite)
        #expect(!reading.capabilities.stackFrames)
        #expect(reading.channelVersion == version)
    }

    @Test("Evidence: location relative to the package, headline, sub-expression values, site (NO-2, NO-3)")
    func evidence() throws {
        let reading = try StreamProbeCaptures.readStream("stream-6.4")
        let row = try #require(reading.tests.first { $0.key.name == "failsAtExpect()" })
        #expect(row.file == "Tests/SwiftTestingProbeTests/OutcomeProbes.swift")
        let issue = try #require(row.cell?.issues.first)
        let file = "Tests/SwiftTestingProbeTests/OutcomeProbes.swift"
        #expect(issue.location == IssueLocation(path: file, line: 12, column: 9))
        #expect(issue.message == "Expectation failed: ProbeLib.double(2) == 5")
        #expect(issue.details == ["ProbeLib.double(2) == 5 → false", "ProbeLib.double(2) → 4"])
        #expect(issue.site == .assertion)
        #expect(issue.provenance == .author)

        let twice = try #require(reading.tests.first { $0.key.name == "failsTwice()" })
        #expect(twice.cell?.issues.map(\.location?.line) == [21, 22])

        let thrown = try #require(reading.tests.first { $0.key.name == "throwsError()" })
        #expect(thrown.cell?.issues.map(\.message) == ["Caught error: ProbeError()"])
        #expect(thrown.cell?.issues.first?.site == nil)

        let xpass = try #require(reading.tests.first { $0.key.name == "knownIssueNotRecorded()" })
        #expect(xpass.cell?.issues.map(\.message) == ["Known issue was not recorded"])

        let skipped = try #require(reading.tests.first { $0.key.name == "disabled()" })
        #expect(skipped.cell?.issues.map(\.message) == [#"Test "SKIPPED: disabled" skipped: "probe""#])
        let raw = try #require(reading.tests.first { $0.key.name == "`PASS in a raw-named suite`()" })
        #expect(raw.key.suitePath == ["`Raw.Suite`"])
    }

    @Test("SW-19: a trap ends the process's stream early; the started test is left for an isolated rerun")
    func crashedProcess() throws {
        let reading = try StreamProbeCaptures.readStream("crash-6.4")
        #expect(Self.labels(reading) == ["bystander()": "PASS", "traps()": "unresolved"])
        let traps = try #require(reading.unresolved.first)
        #expect(traps.unresolved == .startedWhenProcessDied)
        #expect(reading.processes.map(\.completed) == [true, true, false])
        #expect(reading.processes.last?.modules == ["CrashProbeTests"])
    }

    @Test("SW-2: version 0 is not read, and a stream is read only at the version it was written in")
    func versionPinning() throws {
        #expect(throws: StreamFormatError.unsupportedVersion("0")) {
            try SwiftTestingStreamReader(version: "0", packageRoot: nil, locator: nil)
        }
        #expect(throws: StreamFormatError.versionMismatch(expected: "6.4", found: "6.3.0", line: 1)) {
            try StreamProbeCaptures.readStream("stream-6.3", version: "6.4")
        }
        #expect(throws: StreamFormatError.versionMismatch(expected: "6.4", found: "0", line: 1)) {
            try StreamProbeCaptures.readStream("stream-0", version: "6.4")
        }
        #expect(SwiftTestingStreamVersion.pinned(forToolchain: "6.4") == "6.4")
        #expect(SwiftTestingStreamVersion.pinned(forToolchain: "6.3.1") == "6.3")
        #expect(SwiftTestingStreamVersion.pinned(forToolchain: "6.5") == "6.4")
        #expect(SwiftTestingStreamVersion.pinned(forToolchain: "6.2") == nil)
    }

    @Test("SW-3: XCTest under --parallel xUnit; skips and matched expected failures read PASS")
    func xctestOutcomes() throws {
        let reading = try StreamProbeCaptures.readXCTest("xctest-parallel")
        #expect(Self.labels(reading) == [
            "testPasses": "PASS",
            "testFails": "FAIL@A",
            "testThrows": "ERROR",
            "testSkips": "PASS",
            "testExpectedFailure": "PASS",
            "testUnmatchedStrictExpectedFailure": "XPASS",
            "testAfterFailingSetUp": "ERROR",
            "testStrictWithoutReason": "XPASS",
            "testMultiLineMessage": "FAIL@A",
            "testObjectiveCException": "ERROR",
            "testInNestedClass": "NOT-RUN",
            "testInPrivateClass": "NOT-RUN",
        ])
        #expect(reading.warnings.count == 2)
        let multiLine = try #require(reading.tests.first { $0.key.name == "testMultiLineMessage" })
        #expect(multiLine.cell?.issues.first?.message == "failed - first line")
        #expect(multiLine.cell?.issues.first?.details == ["second line"])
        let privateClass = try #require(reading.tests.first { $0.key.name == "testInPrivateClass" })
        #expect(privateClass.key.suitePath == ["XCTestPrivateProbes"])
        #expect(!reading.capabilities.reportsSkipped)
        #expect(!reading.capabilities.reportsExpectedFailure)
        let fails = try #require(reading.tests.first { $0.key.name == "testFails" })
        let file = "Tests/XCTestProbeTests/XCTestProbes.swift"
        #expect(fails.cell?.issues.first?.location == IssueLocation(path: file, line: 11))
        #expect(fails.cell?.issues.first?.message == #"XCTAssertEqual failed: ("4") is not equal to ("5")"#)
    }

    @Test("SW-3: an XCTest trap under --parallel is a CRASH of that test alone, with a bounded log")
    func xctestCrash() throws {
        let reading = try StreamProbeCaptures.readXCTest("xctest-crash")
        #expect(Self.labels(reading) == ["testTraps": "CRASH", "testBystander": "PASS", "testExits": "CRASH"])
        let traps = try #require(reading.tests.first { $0.key.name == "testTraps" })
        #expect(traps.cell?.log?.contains("Fatal error: probe trap") == true)
        #expect(traps.cell?.log?.contains(StreamProbeCaptures.capturedRoot) == false)
        // exit(3): no signal line, and the log keeps what followed a blank line.
        let exits = try #require(reading.tests.first { $0.key.name == "testExits" })
        #expect(exits.cell?.log?.contains("after blank") == true)
    }

    @Test("NO-2: every FAIL cell in the committed captures has a location and a message", arguments: [
        "stream-6.4", "crash-6.4", "xctest-parallel", "xctest-crash",
    ])
    func failCellsCarryEvidence(capture: String) throws {
        let reading = capture.hasPrefix("xctest")
            ? try StreamProbeCaptures.readXCTest(capture)
            : try StreamProbeCaptures.readStream(capture)
        let failing = reading.tests.filter { test in
            if case .fail = test.outcome { true } else { false }
        }
        if !capture.contains("crash") {
            #expect(!failing.isEmpty)
        }
        for test in failing {
            let issues = test.cell?.issues ?? []
            #expect(!issues.isEmpty, "\(test.key.description) has no evidence")
            #expect(issues.allSatisfy { $0.location != nil && !$0.message.isEmpty }, "\(test.key.description)")
        }
    }

    @Test("NFR-1: reading a capture twice gives identical JSON")
    func deterministic() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let first = try encoder.encode(StreamProbeCaptures.readStream("stream-6.4"))
        let second = try encoder.encode(StreamProbeCaptures.readStream("stream-6.4"))
        #expect(first == second)
        let decoded = try JSONDecoder().decode(RunReading.self, from: first)
        #expect(decoded == (try StreamProbeCaptures.readStream("stream-6.4")))
    }
}

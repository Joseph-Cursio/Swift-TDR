import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

private typealias Stream = SyntheticStream

/// SW-1, SW-1a, SW-1b, SW-19, NO-1, NO-3 and E1–E7, one rule at a time, on synthetic streams.
@Suite("Swift Testing stream → outcomes: mapping rules, precedence, processes, malformed input")
struct SwiftTestingOutcomeMappingTests {
    /// A test `t()` declared at lines 10–14 of the file, and an `init` at lines 3–5.
    private static let entry = InventoryEntry(
        key: TestKey(module: "LibTests", suitePath: ["S"], name: "t()"),
        file: Stream.file,
        span: LineSpan(start: 10, end: 14),
        framework: "swift-testing",
        bodyHash: "h"
    )
    private static let locator = FailureSiteLocator(
        entries: [entry],
        setupSpans: [Stream.file: [LineSpan(start: 3, end: 5)]]
    )
    private static let testID = Stream.id("t()", line: 10)
    private static let declared = Stream.location(line: 10, column: 6)
    private static let inBody = Stream.location(line: 12, column: 9)
    private static let inSetup = Stream.location(line: 4, column: 9)
    private static let elsewhere = Stream.location(line: 40, column: 9)

    private func read(
        _ events: [String], died: Bool = false, locator: FailureSiteLocator? = locator
    ) throws -> RunReading {
        let lines = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.event("testStarted", Self.testID)] + events,
            died: died
        )
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: locator)
        return try reader.read(Stream.data(lines))
    }

    private func outcome(_ events: [String], died: Bool = false) throws -> Outcome? {
        try read(events, died: died).tests.first?.outcome
    }

    private static let ended = Stream.event("testEnded", testID)

    private static func failure(at location: String, message: String = "Expectation failed: x") -> String {
        Stream.issue(testID, failure: true, at: location, message: message)
    }

    @Test("SW-1: testEnded with no issue is PASS; a warning does not change it")
    func pass() throws {
        #expect(try outcome([Self.ended]) == .pass)
        let warning = Stream.issue(
            Self.testID, failure: false, at: Self.inBody, message: "Issue recorded", severity: "warning"
        )
        #expect(try outcome([warning, Self.ended]) == .pass)
    }

    @Test("NO-3: a failure in the body is FAIL@A; in setup FAIL(setup); elsewhere FAIL(outside)")
    func failureSites() throws {
        #expect(try outcome([Self.failure(at: Self.inBody), Self.ended]) == .fail(site: .assertion))
        #expect(try outcome([Self.failure(at: Self.inSetup), Self.ended]) == .fail(site: .setup))
        #expect(try outcome([Self.failure(at: Self.elsewhere), Self.ended]) == .fail(site: .outside))
    }

    @Test("E2: an issue at the test's own declaration is a thrown error: ERROR")
    func thrown() throws {
        let thrown = Self.failure(at: Self.declared, message: "Caught error: E()")
        #expect(try outcome([thrown, Self.ended]) == .error)
    }

    @Test("E3, E43: precedence FAIL(setup) > FAIL@A > ERROR > FAIL(outside), whatever the order recorded")
    func redPrecedence() throws {
        let thrown = Self.failure(at: Self.declared, message: "Caught error: E()")
        let atAssertion = Self.failure(at: Self.inBody)
        let setup = Self.failure(at: Self.inSetup)
        let outside = Self.failure(at: Self.elsewhere)
        #expect(try outcome([thrown, atAssertion, Self.ended]) == .fail(site: .assertion))
        #expect(try outcome([atAssertion, thrown, Self.ended]) == .fail(site: .assertion))
        #expect(try outcome([outside, thrown, Self.ended]) == .error)
        #expect(try outcome([outside, setup, Self.ended]) == .fail(site: .setup))
        // E43: a failure in setup outranks one at an assertion (NO-3: N1i, not N1).
        #expect(try outcome([atAssertion, setup, Self.ended]) == .fail(site: .setup))
        #expect(try outcome([setup, thrown, Self.ended]) == .fail(site: .setup))
        let reading = try read([outside, atAssertion, Self.ended])
        #expect(reading.tests.first?.cell?.issues.map(\.location?.line) == [12, 40])
    }

    @Test("E2: a .timeLimit overrun sits at the declaration but is not a thrown error: FAIL(outside)")
    func timeLimit() throws {
        let overrun = Self.failure(at: Self.declared, message: "Time limit was exceeded: 60.000 seconds")
        #expect(try outcome([overrun, Self.ended]) == .fail(site: .outside))
    }

    @Test("NO-2: an unlocated failure is placed at the test's declaration, its site still outside")
    func unlocatedFailure() throws {
        let unlocated = Self.failure(at: "null")
        for inventory in [Self.locator, nil] {
            let cell = try #require(read([unlocated, Self.ended], locator: inventory).tests.first?.cell)
            #expect(cell.outcome == .fail(site: .outside))
            let issue = try #require(cell.issues.first)
            #expect(issue.location == IssueLocation(path: Stream.file, line: 10, column: 6))
            #expect(issue.message == "Expectation failed: x")
            #expect(issue.details == ["x → false", Self.declarationDetail])
        }
        #expect(DenyList.violations(in: Self.declarationDetail).isEmpty)
    }

    private static let declarationDetail = "location: the test's declaration; the runner gave none (NO-2)"

    @Test("SW-1a: a known issue is XFAIL; one that was not recorded is XPASS")
    func knownIssues() throws {
        let known = Stream.issue(Self.testID, failure: false, at: Self.inBody, known: true)
        #expect(try outcome([known, Self.ended]) == .xfail)
        let notRecorded = Self.failure(at: Self.inBody, message: "Known issue was not recorded")
        #expect(try outcome([notRecorded, Self.ended]) == .xpass)
        #expect(try outcome([known, notRecorded, Self.ended]) == .xpass)
        // A real failure outranks the unrecorded known issue.
        let failure = Self.failure(at: Self.inBody)
        #expect(try outcome([notRecorded, failure, Self.ended]) == .fail(site: .assertion))
    }

    @Test("SW-1a: only the issue's headline names an unrecorded known issue")
    func xpassNeedsHeadline() throws {
        let lookalike = Self.failure(at: Self.inBody, message: "Issue recorded")
        #expect(try outcome([lookalike, Self.ended]) == .fail(site: .assertion))
    }

    @Test("SW-1b: testCancelled is CANCELLED; a failure recorded before it still reads red")
    func cancelled() throws {
        let cancel = Stream.event("testCancelled", Self.testID)
        #expect(try outcome([cancel, Self.ended]) == .cancelled)
        let failure = Self.failure(at: Self.inBody)
        #expect(try outcome([failure, cancel, Self.ended]) == .fail(site: .assertion))
    }

    @Test("NO-1: an unknown event kind, or an issue without isFailure, is INFRA with the raw value")
    func unknownIsInfra() throws {
        #expect(try outcome([Stream.event("testExploded", Self.testID), Self.ended])
            == .infra(raw: "unknown event kind: testExploded"))
        let unreadable = #"{"kind":"event","payload":{"kind":"issueRecorded","testID":"\#(Self.testID)","#
            + #""issue":{"isKnown":false},"messages":[]},"version":"6.4.0"}"#
        #expect(try outcome([unreadable, Self.ended]) == .infra(raw: "issue without isFailure or isKnown"))
        // Known kinds that carry no outcome change nothing.
        #expect(try outcome([Stream.event("valueAttached", Self.testID), Self.ended]) == .pass)
    }

    @Test("E5: a dead process leaves its unfinished tests for an isolated rerun; finished ones keep their outcome")
    func processDied() throws {
        let lines = Stream.process(
            records: [
                Stream.suite(), Stream.function("t()", line: 10), Stream.function("u()", line: 20),
                Stream.function("v()", line: 30),
            ],
            events: [
                Stream.event("testStarted", Self.testID),
                Stream.event("testStarted", Stream.id("u()", line: 20)),
                Stream.event("testEnded", Stream.id("u()", line: 20)),
            ],
            died: true
        )
        let reading = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: nil)
            .read(Stream.data(lines))
        let byName = Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.key.name, $0) })
        #expect(byName["t()"]?.unresolved == .startedWhenProcessDied)
        #expect(byName["u()"]?.outcome == .pass)
        #expect(byName["v()"]?.unresolved == .notStartedWhenProcessDied)
        #expect(reading.processes.map(\.completed) == [false])
        #expect(reading.unresolved.map(\.key.name) == ["t()", "v()"])
    }

    @Test("E5: in a process that finished, a test that never ended is INFRA, not left unresolved")
    func neverEndedInCompletedProcess() throws {
        #expect(try outcome([]) == .infra(raw: "testStarted without testEnded"))
    }

    @Test("E5: each runStarted after a run began starts a new process; a dead process does not swallow the next")
    func processSegments() throws {
        let second = Stream.id("w()", line: 5, suite: "T")
        let lines = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.event("testStarted", Self.testID)],
            died: true
        ) + Stream.process(
            records: [Stream.suite("T"), Stream.function("w()", line: 5, suite: "T")],
            events: [Stream.event("testStarted", second), Stream.event("testEnded", second)]
        )
        let reading = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: nil)
            .read(Stream.data(lines))
        #expect(reading.processes.map(\.completed) == [false, true])
        #expect(reading.tests.map(\.key.name) == ["t()", "w()"])
        #expect(reading.tests.map(\.outcome) == [nil, .pass])
    }

    @Test("E111: after the watchdog fired, a process that started later leaves its started tests not started")
    func startedAfterStop() throws {
        let second = Stream.id("w()", line: 5, suite: "T")
        let third = Stream.id("x()", line: 7, suite: "U")
        let lines = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.event("testStarted", Self.testID)],
            died: true, startedAt: 1_000
        ) + Stream.process(
            records: [Stream.suite("T"), Stream.function("w()", line: 5, suite: "T")],
            events: [Stream.event("testStarted", second)],
            died: true, startedAt: 1_130.25
        ) + Stream.process(
            records: [Stream.suite("U"), Stream.function("x()", line: 7, suite: "U")],
            events: [Stream.event("testStarted", third)],
            died: true
        )
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: nil)
        let reasons = { (stop: Double?) in
            try reader.read(Stream.data(lines), stoppedAt: stop).tests.map { test in
                "\(test.key.name) \(test.unresolved?.rawValue ?? "-")"
            }
        }
        // The hung process began before the stop; the next began after it; the last has no time and stays running.
        #expect(try reasons(1_130) == [
            "t() started-when-process-died", "w() not-started-when-process-died", "x() started-when-process-died",
        ])
        // Without a stop, or with a stop after every start, nothing changes.
        let unchanged = ["t()", "w()", "x()"].map { "\($0) started-when-process-died" }
        #expect(try reasons(nil) == unchanged)
        #expect(try reasons(2_000) == unchanged)
    }

    @Test("E7: a skipped suite skips the tests under it that never started; a suite issue reads as setup")
    func suiteEvents() throws {
        let skipped = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.event("testSkipped", "LibTests.S")]
        )
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: Self.locator)
        #expect(try reader.read(Stream.data(skipped)).tests.first?.outcome == .skipped)

        let failing = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.issue("LibTests.S", failure: true, at: Self.elsewhere)]
        )
        #expect(try reader.read(Stream.data(failing)).tests.first?.outcome == .fail(site: .setup))
    }

    @Test("Without an inventory every failure reads outside and assertion_site is false (NO-4)")
    func noLocator() throws {
        let reading = try read([Self.failure(at: Self.inBody), Self.ended], locator: nil)
        #expect(reading.tests.first?.outcome == .fail(site: .outside))
        #expect(!reading.capabilities.assertionSite)
    }

    @Test("A partial last line is ignored; a malformed line before it is an error")
    func malformedLines() throws {
        var lines = Stream.process(records: [Stream.suite(), Stream.function("t()", line: 10)], events: [
            Stream.event("testStarted", Self.testID), Self.ended,
        ])
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: nil)
        let truncated = Data((lines.joined(separator: "\n") + "\n{\"kind\":\"ev").utf8)
        #expect(try reader.read(truncated).tests.first?.outcome == .pass)
        lines.insert("not json", at: 1)
        #expect(throws: StreamFormatError.malformedRecord(line: 2)) {
            try reader.read(Stream.data(lines))
        }
    }

    @Test("SW-2: a record from another stream version is refused")
    func versionMismatch() throws {
        let lines = [Stream.event("runStarted", version: "6.3.0")]
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: nil, locator: nil)
        let found = UnreadRecords(versions: ["6.3.0"], modules: [], endedEarly: true)
        #expect(throws: StreamFormatError.versionMismatch(expected: "6.4", found: found, line: 1)) {
            try reader.read(Stream.data(lines))
        }
    }

    @Test("Paths: /tmp and /private/tmp spell one root; paths outside the package keep the file ID")
    func pathSpellings() throws {
        let lines = Stream.process(records: [Stream.suite(), Stream.function("t()", line: 10)], events: [
            Stream.event("testStarted", Self.testID),
            Self.failure(at: #"{"fileID":"Dep/X.swift","filePath":"/elsewhere/X.swift","line":3,"column":1}"#),
            Self.ended,
        ])
        let root = "/private" + Stream.root + "/"
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: root, locator: nil)
        let row = try #require(try reader.read(Stream.data(lines)).tests.first)
        #expect(row.file == Stream.file)
        #expect(row.cell?.issues.first?.location == IssueLocation(path: "Dep/X.swift", line: 3, column: 1))
    }
}

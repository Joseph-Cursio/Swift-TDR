import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: Linux console lines, and which test each output belongs to.
@Suite("XCTest's Linux console: lines and attribution (SW-26)")
struct CorelibsConsoleTests {
    /// One process's output for `name` (`Class.method`) failing with `message` at `line`.
    private static func output(_ name: String, line: Int, _ message: String) -> String {
        """
        Test Suite 'Selected tests' started at 2026-12-15 22:07:01.458
        Test Suite 'A' started at 2026-12-15 22:07:01.459
        Test Case '\(name)' started at 2026-12-15 22:07:01.459
        /w/Tests/T/A.swift:\(line): error: \(name) : \(message)
        Test Case '\(name)' failed (0.001 seconds)
        Test Suite 'A' failed at 2026-12-15 22:07:01.460
        \t Executed 1 test, with 1 failure (0 unexpected) in 0.001 (0.001) seconds

        """
    }

    private static func read(failing: [String], console: String, passing: [String] = []) throws -> RunReading {
        let cases = failing.map { ($0, #"<failure message="failure"></failure>"#) } + passing.map { ($0, "") }
        let xml = cases.map { id, body in
            let parts = id.split(separator: "/")
            return #"<testcase classname="\#(parts[0])" name="\#(parts[1])">\#(body)</testcase>"#
        }
        return try XCTestResultReader(packageRoot: "/w", locator: nil, dialect: .corelibs).read(
            xunit: Data("<testsuites><testsuite>\(xml.joined())</testsuite></testsuites>".utf8), console: console
        )
    }

    private static func outcomes(_ reading: RunReading) -> [String: String] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.outcome?.label ?? "") })
    }

    private static func messages(_ reading: RunReading) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.cell?.issues.map(\.message) ?? []) })
    }

    @Test("Lines give the test, location and message, wherever on the line they start", arguments: ["", "printed "])
    func lines(before: String) {
        let issue = CorelibsConsoleLine.issue(
            in: Substring(before + "/w/A.swift:11: error: A.testX : XCTAssertTrue failed - "), of: "A/testX"
        )
        #expect(issue == .init(path: Substring(before + "/w/A.swift"), line: 11, message: "XCTAssertTrue failed - "))
        let started = "Test Case 'A.testX' started at 2026-12-15 22:07:01.459"
        #expect(CorelibsConsoleLine.mark(in: Substring(before + started))
            == .init(kind: .started, id: "A/testX", prefix: Substring(before)))
        #expect(CorelibsConsoleLine.mark(in: Substring(before + "Test Case 'A.testX' failed (0.001 seconds)"))
            == .init(kind: .finished, id: "A/testX", prefix: Substring(before)))
        let crash = "error: Process '/my builds/T-test-runner T.A/testX' exited with unexpected signal code 5"
        let read = CorelibsConsoleLine.crash(in: Substring(before + crash + "printed"))
        #expect(read?.id == "T.A/testX")
        #expect(read?.text == crash)
    }

    @Test("Other lines are ignored", arguments: [
        "error: Process '/b/T-test-runner --filter T.A/testX' exited with unexpected signal code 5",
        "error: Process '/b/T-test-runner /w/x.jsonl' exited with unexpected signal code 5",
        "error: Process '/b/T-test-runner' exited with unexpected signal code 5",
        "<unknown>:0: A.testX : Test skipped: threw error \"E\"",
        "/w/A.swift:3: error: cannot find 'x' in scope",
        "/w/A.swift:3: error: B.testX : another test's",
        "/w/A.swift: error: A.testX : no line",
        "Test Case '-[T.A testX]' started.",
        "Test Case 'A.testX' started at last",
        "Test Case 'A.testX' failed (0.1 seconds) and more",
        "Test Case 'A.testX' measured [Time, seconds]",
        "Test Suite 'Selected tests' started at last",
    ])
    func ignored(line: String) {
        #expect(CorelibsConsoleLine.mark(in: Substring(line)) == nil)
        #expect(CorelibsConsoleLine.processStart(in: Substring(line)) == nil)
        #expect(CorelibsConsoleLine.issue(in: Substring(line), of: "A/testX") == nil)
        #expect(CorelibsConsoleLine.crash(in: Substring(line)) == nil)
    }

    @Test("Outputs of one name go to xUnit's failures of that name in order, a passing namesake aside")
    func order() throws {
        let console = Self.output("A.testX", line: 3, "failed - one") + Self.output("A.testY", line: 4, "failed - y")
            + Self.output("A.testX", line: 5, "failed - two")
        let reading = try Self.read(
            failing: ["U.A/testX", "T.A/testY", "T.A/testX"], console: console, passing: ["V.A/testX"]
        )
        #expect(Self.messages(reading) == [
            "U.A/testX": ["failed - one"], "T.A/testX": ["failed - two"], "T.A/testY": ["failed - y"], "V.A/testX": [],
        ])
        #expect(reading.warnings.isEmpty)
    }

    @Test("When a namesake's output is missing none is attributed, with a warning")
    func missingOutput() throws {
        let reading = try Self.read(
            failing: ["U.A/testX", "T.A/testX"], console: Self.output("A.testX", line: 3, "failed - one")
        )
        #expect(Self.messages(reading) == ["U.A/testX": ["failure"], "T.A/testX": ["failure"]])
        #expect(reading.warnings == [
            "console outputs of A/testX: 1, failures: 2; none is attributed to T.A/testX, U.A/testX",
        ])
    }

    @Test("A failure with no output at all is warned about, unless a crash line explains it; warnings are sorted")
    func noOutput() throws {
        let crash = "error: Process '/b/T-test-runner T.C/testX' exited with unexpected signal code 5\n"
        let reading = try Self.read(failing: ["T.D/testX", "T.B/testX", "T.C/testX", "T.A/testX"], console: crash)
        #expect(reading.warnings == ["A", "B", "D"].map {
            "console outputs of \($0)/testX: 0, failures: 1; none is attributed to T.\($0)/testX"
        })
        #expect(Self.outcomes(reading)["T.C/testX"] == "CRASH")
    }

    @Test("An output xUnit does not list is warned about")
    func unlisted() throws {
        let reading = try Self.read(failing: [], console: Self.output("A.testX", line: 3, "failed - one"))
        #expect(reading.warnings == ["console reports A/testX, which the xUnit file does not list"])
    }

    @Test("A process that ends early does not take the next test's output")
    func endedEarly() throws {
        let lines = Self.output("A.testX", line: 3, "failed - one").split(separator: "\n")
        let cut = lines.prefix(4).joined(separator: "\n") + "\n\n"
        let reading = try Self.read(
            failing: ["T.A/testX", "T.A/testY"], console: cut + Self.output("A.testY", line: 4, "failed - y")
        )
        #expect(reading.tests.map { $0.outcome?.label } == ["CRASH", "FAIL(outside)"])
        #expect(Self.messages(reading)["T.A/testY"] == ["failed - y"])
    }

    @Test("The dialect is the platform's, not guessed: each ignores the other's lines")
    func dialects() throws {
        let darwin = "/w/A.swift:3: error: -[T.A testX] : failed - one"
        #expect(Self.messages(try Self.read(failing: ["T.A/testX"], console: darwin)) == ["T.A/testX": ["failure"]])
        let index = ConsoleIndex(Self.output("A.testX", line: 3, "failed - one"), dialect: .darwin, cases: [])
        #expect(index.issues.isEmpty)
    }
}

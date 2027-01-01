import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: the shapes of ``CorelibsEvidenceTests`` where SwiftPM's crash lines, XCTest's lines or the
/// runtime's reports are not where, or not whose, they seem.
@Suite("XCTest's Linux console: lines that mislead (SW-26)")
struct CorelibsMisleadingLinesTests {
    typealias Console = CorelibsConsoleText

    private static let ended = "the test's process ended without a test result"
    private static let unowned = "Fatal error: Attempted to read an unowned reference but object 0xaaab0fa122e0 "
        + "was already destroyed\n"

    /// A backtrace as a log parser's test prints it: it names no program.
    private static let sample = "*** Program crashed: Bad pointer ***\n\nThread 0 crashed:\n\n0 f() in y\n\n"
        + "Backtrace took 0.10s\n\n\n"

    /// The runtime's stack trace of its own error (`second` frame unnamed) or of a trap.
    private static func stack(_ frame: String, second: String = "<unavailable> + 4304388") -> String {
        """
        Current stack trace:
        0    libswiftCore.so                    0x0000ffff8f75cac8 swift_reportError + 44
        1    libswiftCore.so                    0x0000ffff8fa1ae04 \(second)
        2    T.so                               0x0000ffff8fd2c720 \(frame)() + 168
        3    T-test-runner                      0x0000aaaadee546fc <unavailable> + 18172

        """
    }

    private static func messages(_ reading: RunReading) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.cell?.issues.map(\.message) ?? []) })
    }

    private static func outcomes(_ reading: RunReading) -> [String: String] {
        Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.outcome?.label ?? "") })
    }

    @Test("A failed test that died at its exit without a report is CRASH wherever SwiftPM's line stands")
    func signalAtExit() throws {
        let crash = Console.crashLine("T.K/testA", signal: 13)
        let other = Console.start("K.testB") + Console.failed("K.testB")
        let own = Console.start("K.testA") + Console.failed("K.testA")
        for place in stride(from: 0, through: other.count, by: 7) {
            let index = other.index(other.startIndex, offsetBy: place)
            let console = other[..<index] + crash + other[index...] + own
            let reading = try Console.read(String(console), failing: ["T.K/testB", "T.K/testA"])
            #expect(Self.outcomes(reading) == ["T.K/testA": "CRASH", "T.K/testB": "FAIL(outside)"], "at \(place)")
            #expect(Self.messages(reading)["T.K/testB"] == ["failed - real"], "at \(place)")
        }
    }

    @Test("A test that died before its first line is CRASH though another prints a line that says it failed")
    func printedLastLine() throws {
        let console = Console.start("K.testB") + "Test Case 'S.testS' failed (0.1 seconds)\n"
            + Console.crashLine("T.S/testS") + Console.failed("K.testB") + Console.opening("S") + "\n"
        let reading = try Console.read(console, failing: ["T.K/testB", "T.S/testS"])
        #expect(Self.outcomes(reading) == ["T.K/testB": "FAIL(outside)", "T.S/testS": "CRASH"])
    }

    @Test("With no backtrace an error the runtime found stays with the test it aborted")
    func runtimesOwnError() throws {
        let console = Console.crashLine("T.K/testA", signal: 6) + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + Self.unowned + Self.stack("K.testA") + "a\n\n"
            + Console.start("K.testB") + "b\n" + Console.trap("b", 2)
            + Self.stack("K.testB", second: "_swift_stdlib_reportFatalErrorInFile + 128") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        let blanked = "a\nFatal error: Attempted to read an unowned reference but object 0x… was already"
        #expect(logs["T.K/testA"]?.hasPrefix(blanked) == true)
        #expect(logs["T.K/testA"]?.contains("K.testA()") == true)
        #expect(logs["T.K/testB"]?.hasPrefix("b\nT/K.swift:2: Fatal error: b 2!\nCurrent stack trace:") == true)
        #expect(logs["T.K/testB"]?.contains("K.testA()") == false)
    }

    @Test("A test that called `abort()` does not take the next one's trap")
    func abortBeforeTrap() throws {
        let trap = Console.trap("b", 2) + Self.stack("K.testB", second: "_swift_stdlib_reportFatalErrorInFile + 128")
        let console = Console.crashLine("T.K/testA", signal: 6) + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "a\n\n" + trap + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "a\n" + Console.crashLine("T.K/testA", signal: 6).dropLast())
        #expect(logs["T.K/testB"]?.contains("K.testB()") == true)
    }

    @Test("A printed backtrace does not end the output of a test whose namesake crashed")
    func printedBacktrace() throws {
        let console = Console.crashLine("U.K/testA")
            + Console.start("K.testA") + Self.sample + Console.failed("K.testA")
            + Console.start("K.testA") + Console.trap("u", 3) + "\n" + Console.signal(5) + Console.dump("K.testU")
            + "\n"
        let reading = try Console.read(console, failing: ["T.K/testA", "U.K/testA"])
        #expect(Self.outcomes(reading) == ["T.K/testA": "FAIL(outside)", "U.K/testA": "CRASH"])
        #expect(Self.messages(reading)["T.K/testA"] == ["failed - real"])
        #expect(reading.tests.last?.cell?.log?.contains("K.testU()") == true)
        #expect(reading.warnings.isEmpty)
    }

    @Test("A crashed test's output ends at its backtrace, not at the summary of one whose first lines are missing")
    func summaryAfterBacktrace() throws {
        let console = Console.crashLine("T.K/testA") + Console.start("K.testA") + Console.trap("a", 1) + "\n"
            + Console.signal(5) + Console.dump("K.testA") + "\nrest\n" + Console.failed("K.testB")
            + Console.start("K.testC") + Console.failed("K.testC")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.K/testB", "T.K/testC"])
        #expect(reading.tests.first?.cell?.log?.contains("rest") == false)
        #expect(reading.tests.last?.cell?.issues.map(\.message) == ["failed - real"])
    }

    @Test("A printed log that names a test which died in `class func setUp`", arguments: [1, 2])
    func printedLogOfDeadTest(modules: Int) throws {
        let log = Console.start("S.testS") + "Test Case 'S.testS' failed (0.002 seconds)\n" + Console.summary("S")
        let printing = Console.start("K.testA") + log + Console.failed("K.testA")
        let dead = Console.opening("S") + Console.trap("up", 1) + "\n" + Console.signal(5)
            + Console.dump("S.setUp") + "\n"
        let ids = ["T.K/testA", "U.K/testA"].prefix(modules)
        let console = Console.crashLine("T.S/testS") + ids.map { _ in printing }.joined() + dead
        let reading = try Console.read(console, failing: ids + ["T.S/testS"])
        for id in ids {
            #expect(Self.outcomes(reading)[id] == "FAIL(outside)")
            #expect(Self.messages(reading)[id] == ["failed - real"])
        }
        #expect(Self.outcomes(reading)["T.S/testS"] == "CRASH")
        let report = try #require(reading.tests.first { $0.runnerID == "T.S/testS" }?.cell?.log)
        #expect(report.contains("Fatal error: up 1!") && report.contains("S.setUp()") && !report.contains("real"))
    }

    @Test("Another test's printed last line does not end the running test")
    func printedLastLineOfAnother() throws {
        let console = Console.start("K.testA") + "Test Case 'S.testZ' failed (0.1 seconds)\n" + Console.opening("S")
            + Console.failed("K.testA") + Console.start("K.testB") + Console.failed("K.testB")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.K/testB"])
        #expect(Self.messages(reading) == ["T.K/testA": ["failed - real"], "T.K/testB": ["failed - real"]])
        #expect(reading.warnings.isEmpty)
    }

    @Test("Another test's printed summary is not the count of the test's own failures")
    func printedSummary() throws {
        // SwiftPM dropped the test's own issue line.
        let own = Console.failed("K.testA").split(separator: "\n", omittingEmptySubsequences: false).dropFirst()
        let console = Console.start("K.testA") + Console.summary("S", unexpected: 1) + own.joined(separator: "\n")
        let reading = try Console.read(console, failing: ["T.K/testA"])
        #expect(Self.outcomes(reading) == ["T.K/testA": "FAIL(outside)"])
    }

    @Test("A stack trace cut off before it names a program is its test's")
    func stackWithoutProgram() throws {
        let frame = "0    libswiftCore.so                    0x0000ffff8f75cac8 swift_reportError + 44\n"
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + Console.trap("a", 1) + "Current stack trace:\n" + frame
            + "after\n\n"
            + Console.start("K.testB") + Console.trap("b", 2) + Console.stack("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.hasPrefix("after\nT/K.swift:1: Fatal error: a 1!\nCurrent stack") == true)
        #expect(logs["T.K/testB"]?.hasPrefix("T/K.swift:2: Fatal error: b 2!\nCurrent stack trace:") == true)
    }

    @Test("With no backtrace an overflow leaves nothing: the trap after it is the next process's")
    func overflowWithoutReport() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "a\n\n" + Console.trap("b", 2) + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "a\n" + Console.crashLine("T.K/testA").dropLast())
        #expect(logs["T.K/testB"] == Console.trap("b", 2) + Console.crashLine("T.K/testB").dropLast())
    }

    @Test("What an exiting process printed right after its first lines is its own")
    func errorRightAfterStart() throws {
        let console = Console.crashLine("T.K/testB") + Console.start("K.testA") + "Fatal error: usage\n\n"
            + Console.trap("b", 2) + "\n" + Console.signal(5) + Console.dump("K.testB")
            + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "Fatal error: usage\n\(Self.ended)")
        #expect(logs["T.K/testB"]?.hasPrefix("T/K.swift:2: Fatal error: b 2!\n*** Signal 5") == true)
    }

    @Test("A failed test's report before its closing summary ends nothing before the summary")
    func trapReportedEarly() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + Console.trap("a", 1) + "\n" + Console.signal(5) + Console.dump("K.testA")
            + Console.failed("K.testA") + "note\n\n" + Console.trap("b", 2) + "\n" + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.contains("Fatal error: a 1!") == true)
        #expect(logs["T.K/testA"]?.contains("Fatal error: b 2!") == false)
        let expected = "note\n" + Console.trap("b", 2) + Console.crashLine("T.K/testB").dropLast()
        #expect(logs["T.K/testB"] == expected)
    }

    @Test("A second trace's heading ends a stack trace")
    func twoStackTraces() {
        let cut = Self.stack("f").split(separator: "\n").prefix(2)
        let lines = cut + Self.stack("g").split(separator: "\n")
        let report = CorelibsRuntimeReport(Array(lines), programs: ["T-test-runner"])
        #expect(report.dumps.map(\.heading) == [0, 2])
        #expect(report.dumps.map(\.end) == [1, 6])
    }

    @Test("A process whose backtrace came before its first line does not take the next one's")
    func twoEarlyBacktraces() throws {
        func report(_ name: String, _ line: Int) -> String {
            Console.trap(name, line) + "\n" + Console.signal(5) + Console.dump("K.\(name)")
        }
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testC") + Console.failed("K.testC")
            + report("a", 1) + Console.start("K.testA") + "a\n\n" + report("b", 2) + Console.start("K.testB") + "b\n\n"
        let logs = try Console.logs(console, failing: "T.K/testC", "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.hasPrefix("a\nT/K.swift:1: Fatal error: a 1!") == true)
        #expect(logs["T.K/testA"]?.contains("K.b()") == false)
        #expect(logs["T.K/testB"]?.hasPrefix("b\nT/K.swift:2: Fatal error: b 2!") == true)
    }

    @Test("What a process that left no trap printed as one is its own", arguments: [11, 6])
    func printedErrorBeforeSignal(signal: Int) throws {
        let line = Console.crashLine("T.K/testA", signal: signal)
        let console = line + Console.start("K.testA") + "Fatal error: usage\nmore\n\n"
            + Console.start("K.testB") + Console.failed("K.testB")
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "Fatal error: usage\nmore\n" + line.dropLast())
    }

    @Test("A trap whose signal line is missing does not take the next one's")
    func trapWithoutSignalLine() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "a\n" + Console.trap("a", 1) + "\n"
            + Console.trap("b", 2) + "\n*** Signal 5: Backtracing from 0xffff9320d824...\n"
            + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "a\n" + Console.trap("a", 1) + Console.crashLine("T.K/testA").dropLast())
        #expect(logs["T.K/testB"]?.contains("T/K.swift:2: Fatal error: b 2!\n") == true)
    }

    @Test("Where SwiftPM dropped a namesake's output, the other's crash still ends its own")
    func missingNamesake() throws {
        let console = Console.crashLine("U.K/testA") + Console.start("K.testA") + "a\n\n" + Console.trap("u", 3) + "\n"
            + Console.signal(5) + Console.dump("K.testU") + "\n" + Console.start("K.testC") + "c\n\n"
        let reading = try Console.read(console, failing: ["T.K/testA", "U.K/testA", "T.K/testC"])
        let last = reading.tests.first { $0.runnerID == "T.K/testC" }
        #expect(last?.cell?.log == "c\n\(Self.ended)")
    }
}

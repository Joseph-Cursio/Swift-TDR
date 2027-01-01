import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: where one test process's output ends and the next one's early stderr begins, and what a
/// crash's log holds. The shapes are those of real 6.4.4 runs.
@Suite("XCTest's Linux console: where an output ends (SW-26)")
struct CorelibsOutputEndTests {
    typealias Console = CorelibsConsoleText

    @Test("A child's backtrace before the test's own: each test keeps its own report")
    func childCrashes() throws {
        let child = Console.trap("child", 1) + Console.signal(5) + Console.dump("K.child", thread: "Crasher")
        let console = Console.crashLine("T.K/testA", signal: 6) + Console.crashLine("T.K/testC")
            + Console.start("K.testA") + child + Console.signal(6) + Console.dump("K.testA") + "\n"
            + Console.start("K.testB") + child + "b\n\n"
            + Console.start("K.testC") + child + Console.trap("own", 3)
            + Console.signal(5) + Console.dump("K.testC") + "\n"
            + Console.start("K.testD") + "d\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB", "T.K/testC", "T.K/testD")
        #expect(logs["T.K/testA"]?.contains("K.testA()") == true)
        #expect(logs["T.K/testB"]?.contains("K.testA()") == false)
        #expect(logs["T.K/testC"]?.contains("K.testC()") == true)
        #expect(logs["T.K/testC"]?.contains("Fatal error: own") == true)
        #expect(logs["T.K/testD"] == "d\nthe test's process ended without a test result")
    }

    @Test("The next test's whole report before its first line", arguments: [true, false])
    func earlyReport(isBacktrace: Bool) throws {
        func report(_ number: Int) -> String {
            let trap = Console.trap("boom", number)
            return isBacktrace ? trap + "\n" + Console.signal(5) + Console.dump("K.test\(number)")
                : trap + Console.stack("K.test\(number)")
        }
        let console = Console.crashLine("T.K/test2") + Console.crashLine("T.K/test3")
            + Console.start("K.test1") + "one\n\n"
            + report(2) + Console.start("K.test2") + "two\n\nstill two\n\n"
            + report(3) + Console.start("K.test3") + "\n"
            + Console.start("K.test4") + "four\n\n"
        let logs = try Console.logs(console, failing: "T.K/test1", "T.K/test2", "T.K/test3", "T.K/test4")
        #expect(logs["T.K/test1"] == "one\nthe test's process ended without a test result")
        let second = try #require(logs["T.K/test2"])
        #expect(second.hasPrefix("two\n\nstill two\nT/K.swift:2: Fatal error: boom 2!\n"))
        #expect(second.contains("K.test2()"))
        #expect(!second.contains("K.test3()"))
        #expect(!second.contains("boom 3!"))
        #expect(logs["T.K/test3"]?.contains("K.test3()") == true)
        #expect(logs["T.K/test4"]?.contains("boom") == false)
    }

    @Test("What a failed test wrote to stderr and SwiftPM read after its summary is not the next test's")
    func lateErrorOutput() throws {
        let console = Console.start("K.testA") + Console.failed("K.testA").dropLast() + "late\n\nlater\n\n"
            + Console.start("K.testB") + "b\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testB"] == "b\nthe test's process ended without a test result")
    }

    @Test("A trap in `class func tearDown` or `setUp` keeps its message and frames, and the next test its own")
    func classFixtures() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.S/testS") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "Test Case 'K.testA' passed (0.1 seconds)\n"
            + Console.trap("down", 1) + "\n" + Console.signal(5) + Console.dump("K.tearDown") + "\n"
            + Console.opening("S") + Console.trap("up", 2) + "\n" + Console.signal(5) + Console.dump("S.setUp") + "\n"
            + Console.trap("b", 3) + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.S/testS", "T.K/testB")
        #expect(logs["T.K/testA"]?.hasPrefix("T/K.swift:1: Fatal error: down 1!\n") == true)
        #expect(logs["T.K/testA"]?.contains("K.tearDown()") == true)
        #expect(logs["T.S/testS"]?.hasPrefix("T/K.swift:2: Fatal error: up 2!\n") == true)
        #expect(logs["T.S/testS"]?.contains("S.setUp()") == true)
        #expect(logs["T.K/testB"] == "T/K.swift:3: Fatal error: b 3!\n" + Console.crashLine("T.K/testB").dropLast())
    }

    @Test("A long print does not push the trap's message out of the log, wherever it stands")
    func messageKept() throws {
        let printed = (1...200).map { "printed line \($0) of many\n" }.joined()
        let console = Console.crashLine("T.K/testA") + Console.start("K.testA") + "cut: "
            + Console.trap("boom", 1) + "short\n" + printed + Console.signal(5)
            + Console.dump("K.testA") + printed + "\n"
        let log = try #require(try Console.logs(console, failing: "T.K/testA")["T.K/testA"])
        #expect(log.hasPrefix("[log truncated]\n"))
        #expect(log.contains("printed line 200 of many\nT/K.swift:1: Fatal error: boom 1!\n*** Signal 5: "))
        #expect(log.contains("K.testA()"))
        #expect(log.hasSuffix(Console.crashLine("T.K/testA").dropLast()))
    }

    @Test("A trap's message of several lines stays whole")
    func longMessage() throws {
        let console = Console.crashLine("T.K/testA") + "[1/1] Testing T.K/testA\n"
            + Console.trap("one\ntwo\nthree", 1) + "\n" + Console.signal(5)
            + Console.start("K.testA") + "printed\n" + Console.dump("K.testA") + "\n"
        let log = try #require(try Console.logs(console, failing: "T.K/testA")["T.K/testA"])
        #expect(log.hasPrefix("printed\nT/K.swift:1: Fatal error: one\ntwo\nthree 1!\n"))
    }

    @Test("SwiftPM's closing note is no test's output")
    func closingNote() throws {
        let console = Console.start("K.testA") + "a\n\n\nNote: Some test targets reported failures:\n  - T (XCTest)\n"
        let log = try Console.logs(console, failing: "T.K/testA")["T.K/testA"]
        #expect(log?.contains("Note:") == false)
        #expect(log?.hasPrefix("a\n") == true)
    }

    @Test("A process that ended by itself did not crash, whatever line SwiftPM dropped", arguments: [
        (unexpected: 0, outcome: Outcome.fail(site: .outside)), (unexpected: 1, outcome: .error),
    ])
    func droppedLines(unexpected: Int, outcome: Outcome) throws {
        let summary = Console.summary("K", unexpected: unexpected)
        // The issue and the last line are gone; then everything before the summary.
        let console = Console.start("K.testA") + "' failed (0.1 seconds)\n" + summary
            + Console.start("K.testB") + Console.failed("K.testB") + "rest of a line\n" + summary
            + Console.start("K.testD") + Console.failed("K.testD")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.K/testB", "T.K/testC", "T.K/testD"])
        let cells = reading.tests.map(\.cell)
        #expect(cells.map { $0?.outcome } == [outcome, .fail(site: .outside), outcome, .fail(site: .outside)])
        #expect(cells.map { $0?.issues.first?.message } == ["failure", "failed - real", "failure", "failed - real"])
        #expect(reading.warnings == ["A", "C"].map {
            "console shows 0 of the 1 failures XCTest counted in T.K/test\($0): "
                + "SwiftPM drops output that is not valid UTF-8, or splits a character"
        })
    }

    @Test("A process that exits in `class func setUp` takes no namesake's evidence")
    func exitInClassSetUp() throws {
        let console = Console.opening("K") + "\n" + Console.start("K.testA") + Console.failed("K.testA")
        let reading = try Console.read(console, failing: ["T1.K/testA", "T2.K/testA"])
        #expect(reading.tests.map { $0.outcome?.label } == ["FAIL(outside)", "FAIL(outside)"])
        #expect(reading.tests.map { $0.cell?.issues.first?.message } == ["failure", "failed - real"])
        #expect(reading.warnings == ["the process of T1.K/testA ended before the test's first line"])
    }

    @Test("Many crash lines after a long unfinished line are read in linear time", .timeLimit(.minutes(1)))
    func manyCrashLines() throws {
        let ids = (0..<2_000).map { "T.K/test\($0)" }
        let console = Console.start("K.other") + String(repeating: "x", count: 1_000_000)
            + ids.map { Console.crashLine($0) }.joined() + "y\n\n"
        let reading = try Console.read(console, failing: ["T.K/other"] + ids)
        #expect(reading.tests.count { $0.outcome == .crash } == 2_001)
    }
}

import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: each test keeps its own outcome and evidence where its neighbours' output, its own late
/// output or a line SwiftPM dropped could take them. The shapes are those of real 6.4.4 runs.
@Suite("XCTest's Linux console: each test's own evidence (SW-26)")
struct CorelibsEvidenceTests {
    typealias Console = CorelibsConsoleText

    private static let ended = "the test's process ended without a test result"

    /// The end of a crashed process's output.
    private static func backtrace(_ frame: String) -> String { Console.signal(5) + Console.dump(frame) + "\n" }

    @Test("Text without a line end after the closing summary does not cost a failed test its result", arguments: [
        "bye\n", "progress... ", "bye\n\n",
    ])
    func lateTextAfterEmptyLine(late: String) throws {
        let console = Console.start("K.testA") + "hello\n\nworld\n" + Console.failed("K.testA").dropLast() + late
            + Console.start("K.testB") + Console.failed("K.testB")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.K/testB"])
        #expect(reading.tests.map { $0.outcome?.label } == ["FAIL(outside)", "FAIL(outside)"])
        #expect(reading.tests.map { $0.cell?.issues.first?.message } == ["failed - real", "failed - real"])
        #expect(reading.warnings.isEmpty)
    }

    @Test("SwiftPM's crash line inside another output: a failed test that then died is CRASH", arguments: [
        "Test Case 'K.testA' failed (0.1 seconds)\n", Console.failed("K.testA").dropLast(1).description,
    ])
    func crashAfterFailure(end: String) throws {
        let dying = Console.start("K.testA") + end + Console.trap("down", 1) + "\n" + Console.signal(5)
            + Console.dump("K.tearDown") + "\n"
        let console = Console.start("K.testB") + "noise li" + Console.crashLine("T.K/testA") + "ne\n"
            + Console.failed("K.testB") + dying
        let reading = try Console.read(console, failing: ["T.K/testB", "T.K/testA"])
        let cells = Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.cell) })
        #expect(cells["T.K/testA"]??.outcome == .crash)
        #expect(cells["T.K/testA"]??.log?.contains("Fatal error: down 1!") == true)
        #expect(cells["T.K/testB"]??.issues.map(\.message) == ["failed - real"])
        #expect(cells["T.K/testB"]??.issues.first?.details.contains { $0.contains("error: Process") } == false)
    }

    @Test("A process's signal is its own test's, not a namesake's")
    func namesakeSignals() throws {
        // T.K/testA exits, U.K/testA traps; the trap line after the first is the next process's.
        let console = Console.crashLine("U.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "a\n\n"
            + Console.trap("b", 2) + "\n" + Console.start("K.testB") + Self.backtrace("K.testB")
            + Console.start("K.testA") + Console.trap("u", 3) + "\n" + Self.backtrace("K.testU")
            + Console.start("K.testC") + "c\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB", "U.K/testA", "T.K/testC")
        #expect(logs["T.K/testA"] == "a\n\(Self.ended)")
        #expect(logs["T.K/testB"]?.hasPrefix("T/K.swift:2: Fatal error: b 2!\n") == true)
        #expect(logs["U.K/testA"]?.hasPrefix("T/K.swift:3: Fatal error: u 3!\n") == true)
        #expect(logs["U.K/testA"]?.contains("K.testU()") == true)
        #expect(logs["T.K/testC"] == "c\n\(Self.ended)")
    }

    @Test("A namesake that starts again does not finish the one that died")
    func namesakeDied() throws {
        let console = Console.start("K.testA") + "\n" + Console.start("K.testA") + Console.failed("K.testA")
        let reading = try Console.read(console, failing: ["T.K/testA", "U.K/testA"])
        #expect(reading.tests.map { $0.outcome?.label } == ["CRASH", "FAIL(outside)"])
        #expect(reading.tests.last?.cell?.issues.map(\.message) == ["failed - real"])
    }

    @Test("A namesake without its `started` line does not take the outputs between the two")
    func namesakeWithoutStart() throws {
        let headless = Console.start("K.testA").split(separator: "\n").dropLast().joined(separator: "\n") + "\nrest\n"
        let console = Console.start("K.testA") + "\n" + Console.opening("S") + "\n"
            + Console.start("K.testB") + Console.failed("K.testB") + headless + Console.failed("K.testA")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.S/testS", "T.K/testB", "U.K/testA"])
        let outcomes = Dictionary(uniqueKeysWithValues: reading.tests.map { ($0.runnerID, $0.outcome?.label) })
        #expect(outcomes["T.K/testA"] == "CRASH")
        let issues = reading.tests.filter { ["T.K/testB", "U.K/testA"].contains($0.runnerID) }.map(\.cell?.issues)
        #expect(issues.map { $0?.map(\.message) } == [["failed - real"], ["failed - real"]])
    }

    @Test("A trap in `class func setUp` whose lines part the process's first two", arguments: [true, false])
    func trapInsideOpening(isJoined: Bool) throws {
        let lines = Console.opening("S").split(separator: "\n").map { "\($0)\n" }
        let console = Console.crashLine("T.S/testS") + Console.crashLine("T.K/testB") + lines[0]
            + Console.trap("up", 1) + (isJoined ? "\n*** Signal 5: Backtracing from 0xffff9320d824..." : "") + lines[1]
            + (isJoined ? " done ***\n\n" : "\n" + Console.signal(5)) + Console.dump("S.setUp") + "\n"
            + Console.trap("b", 2) + "\n" + Console.start("K.testB") + Self.backtrace("K.testB")
        let logs = try Console.logs(console, failing: "T.S/testS", "T.K/testB")
        #expect(logs["T.S/testS"]?.contains("S.setUp()") == true)
        #expect(logs["T.S/testS"]?.contains("Fatal error: up 1!") == true)
        #expect(logs["T.S/testS"]?.contains("2026-") == false)
        #expect(logs["T.K/testB"]?.hasPrefix("T/K.swift:2: Fatal error: b 2!\n") == true)
        #expect(logs["T.K/testB"]?.contains("S.setUp()") == false)
    }

    @Test("A tool's own `Fatal error:` line before it exits is its test's", arguments: [true, false])
    func printedFatalError(isBeforeStart: Bool) throws {
        let line = "Fatal error: cannot read config\n"
        let start = Console.start("K.testA")
        let opening = isBeforeStart ? Console.opening("K") : start
        let first = opening + line + start.dropFirst(opening.count)
        let console = Console.crashLine("T.K/testB") + first + "\n"
            + Console.start("K.testB") + Console.trap("b", 2) + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "\(line)\(Self.ended)")
        #expect(logs["T.K/testB"]?.contains("config") == false)
    }

    @Test("With no backtrace each test keeps its own trap")
    func trapsWithoutBacktrace() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB") + Console.crashLine("T.K/testC")
            + Console.start("K.testA") + "x\n" + Console.trap("a", 1) + "\n"
            + Console.start("K.testB") + "x\n" + Console.trap("b", 2) + "\n"
            + Console.trap("c", 3) + Console.start("K.testC") + "x\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB", "T.K/testC")
        for (index, name) in ["a", "b", "c"].enumerated() {
            let id = "T.K/test\(name.uppercased())"
            #expect(logs[id] == "x\n" + Console.trap(name, index + 1) + Console.crashLine(id).dropLast())
        }
    }

    @Test("A signal line without its backtrace stays with its test")
    func signalLineAlone() throws {
        let console = Console.crashLine("T.K/testA") + Console.start("K.testA") + Console.trap("a", 1)
            + "\n*** Signal 5: Backtracing from 0xffff9320d824...\n" + Console.start("K.testB") + "b\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.contains("*** Signal 5: Backtracing from 0x…...\n") == true)
        #expect(logs["T.K/testB"] == "b\n\(Self.ended)")
    }

    @Test("A trap the compiler inlined has another heading")
    func inlinedTrap() throws {
        let heading = "Swift runtime failure: arithmetic overflow"
        let early = "\n" + Console.signal(5) + Console.dump("K.testB", heading: heading)
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "\n" + Console.signal(5) + Console.dump("K.testA", heading: heading) + "\n"
            + early + Console.start("K.testB") + "b\n\n"
            + Console.start("K.testC") + "c\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB", "T.K/testC")
        #expect(logs["T.K/testA"]?.contains("*** \(heading) ***") == true)
        #expect(logs["T.K/testA"]?.contains("K.testA()") == true)
        #expect(logs["T.K/testA"]?.contains(SwiftBacktraceTrimmer.omittedRest) == true)
        #expect(logs["T.K/testB"]?.hasPrefix("b\n*** Signal 5: Backtracing from 0x…... done ***") == true)
        #expect(logs["T.K/testB"]?.contains("K.testB()") == true)
        #expect(logs["T.K/testC"] == "c\n\(Self.ended)")
        #expect(logs.values.allSatisfy { !$0.contains("0x0000ffff") })
    }

    @Test("A backtrace right after text printed without a line end")
    func joinedHeading() throws {
        let console = Console.crashLine("T.K/testA") + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + Console.trap("a", 1) + "\n" + Console.signal(5) + "open "
            + Self.backtrace("K.testA").dropFirst(Console.signal(5).count)
            + Console.trap("b", 2) + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.contains("K.testA()") == true)
        #expect(logs["T.K/testA"]?.contains(SwiftBacktraceTrimmer.omittedRest) == true)
        #expect(logs["T.K/testB"] == Console.trap("b", 2) + Console.crashLine("T.K/testB").dropLast())
    }

    @Test("A backtrace whose end SwiftPM dropped stays with its test, cut and blanked", arguments: [true, false])
    func cutBacktrace(hasThread: Bool) throws {
        let dump = Console.dump("K.testA")
        let cut = try #require(dump.range(of: hasThread ? "Images" : "Thread 0"))
        let console = Console.crashLine("T.K/testA") + Console.start("K.testA") + Console.trap("a", 1) + "\n"
            + Console.signal(5) + dump[..<cut.lowerBound] + " x1 0x0000ffff9320d824  1\n\n"
            + Console.start("K.testB") + "b\n\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        let log = try #require(logs["T.K/testA"])
        #expect(log.hasPrefix("T/K.swift:1: Fatal error: a 1!\n*** Signal 5: Backtracing from 0x…... done ***\n"))
        #expect(log.contains("*** Program crashed: System trap at 0x… ***"))
        #expect(log.contains("K.testA()") == hasThread)
        #expect(log.components(separatedBy: SwiftBacktraceTrimmer.omittedRest).count == 2)
        #expect(!log.contains("0x0000ffff"))
        #expect(logs["T.K/testB"] == "b\n\(Self.ended)")
    }

    @Test("A child whose name starts as the runner's does is told by its image")
    func childOfSimilarName() throws {
        let runner = "QuiteLongModuleNameTests-test-runner"
        let kid = Console.trap("kid", 9) + "\n" + Console.signal(5)
            + Console.dump("K.kid", thread: "QuiteLongModule", program: "QuiteLongModuleKid")
        let own = Console.trap("own", 1) + "\n" + Console.signal(5)
            + Console.dump("K.own", thread: "QuiteLongModule", program: runner)
        let console = Console.crashLine("T.K/testB", runner: runner) + Console.start("K.testA") + kid + "a\n\n"
            + Console.start("K.testB") + kid + own + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"]?.contains("K.kid()") == true)
        #expect(logs["T.K/testB"]?.contains("Fatal error: own 1!\n*** Signal 5") == true)
        #expect(logs["T.K/testB"]?.contains("K.own()") == true)
    }

    @Test("The main thread's name is the first 15 bytes of the runner's")
    func longRunnerName() throws {
        let runner = "QuiteLongModuleNameTests-test-runner"
        func report(_ name: String, _ line: Int) -> String {
            Console.trap(name, line) + "\n" + Console.signal(5) + Console.dump("K.\(name)", thread: "QuiteLongModule")
        }
        let console = Console.crashLine("T.K/testB", runner: runner) + Console.start("K.testA") + "a\n\n"
            + report("b", 2) + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "a\n\(Self.ended)")
        #expect(logs["T.K/testB"]?.contains("K.b()") == true)
    }

    @Test("A failed test whose child crashed, beside one that crashed itself")
    func failureAfterChild() throws {
        let kid = Console.trap("kid", 9) + "\n" + Console.signal(5) + Console.dump("K.kid", thread: "Crasher")
        let console = Console.crashLine("T.K/testB") + Console.start("K.testA") + kid + Console.failed("K.testA")
            + Console.start("K.testB") + Console.trap("b", 2) + "\n" + Self.backtrace("K.testB")
        let reading = try Console.read(console, failing: ["T.K/testA", "T.K/testB"])
        #expect(reading.tests.map { $0.outcome?.label } == ["FAIL(outside)", "CRASH"])
        #expect(reading.tests.first?.cell?.issues.map(\.message) == ["failed - real"])
        #expect(reading.tests.last?.cell?.log?.contains("kid") == false)
    }

    @Test("A stack trace that printed text interrupts is one trace")
    func interruptedStack() throws {
        let frames = Console.stack("K.testB").split(separator: "\n").map { "\($0)\n" }
        let console = Console.crashLine("T.K/testB") + Console.start("K.testA") + "a\n\n"
            + Console.start("K.testB") + Console.trap("b", 2)
            + frames[0] + frames[1] + "printed\nmore " + frames[2] + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        let log = try #require(logs["T.K/testB"])
        #expect(log.hasPrefix("printed\nT/K.swift:2: Fatal error: b 2!\nCurrent stack trace:\n0    libswiftCore.so"))
        #expect(log.contains("K.testB()"))
        #expect(!log.contains("0x0000"))
    }

    @Test("The process that died of another signal did not write the trap's stack trace after it")
    func signalWithoutReport() throws {
        let console = Console.crashLine("T.K/testA", signal: 11) + Console.crashLine("T.K/testB")
            + Console.start("K.testA") + "a\n\n" + Console.trap("b\n\nsecond", 2) + Console.stack("K.testB")
            + Console.start("K.testB") + "\n"
        let logs = try Console.logs(console, failing: "T.K/testA", "T.K/testB")
        #expect(logs["T.K/testA"] == "a\n" + Console.crashLine("T.K/testA", signal: 11).dropLast())
        #expect(logs["T.K/testB"]?.contains("K.testB()") == true)
    }

    @Test("What stands after the last output is its test's")
    func afterLastOutput() throws {
        let console = Console.crashLine("T.K/testA") + Console.start("K.testA") + "a\n\n" + Console.trap("a", 1) + "\n"
            + "more\n"
        let log = try Console.logs(console, failing: "T.K/testA")["T.K/testA"]
        #expect(log?.contains("more\n") == true)
    }

    @Test("Many outputs without their first lines are read in linear time", .timeLimit(.minutes(1)))
    func manyHeadless() throws {
        let ids = (0..<2_000).map { "T.K/test\($0)" }
        let console = Console.start("K.test0") + Console.failed("K.test0")
            + ids.dropFirst().map { _ in "rest\n" + Console.summary("K") }.joined()
        let reading = try Console.read(console, failing: ids)
        #expect(reading.tests.count { $0.outcome == .fail(site: .outside) } == 2_000)
    }
}

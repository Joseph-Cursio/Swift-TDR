import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: on Linux a process's stderr and stdout reach the console in either order, and a test need
/// not end its lines. The shapes are those of real 6.4.4 runs.
@Suite("XCTest's Linux console: interleaved output (SW-26)")
struct CorelibsInterleavingTests {
    private static let start = "Test Suite 'Selected tests' started at 2026-12-15 22:46:12.100"
    private static let crash5 = "' exited with unexpected signal code 5"

    private static func started(_ name: String) -> String {
        "Test Suite 'K' started at 2026-12-15 22:46:12.101\nTest Case '\(name)' started at 2026-12-15 22:46:12.101\n"
    }

    private static func ended(_ name: String) -> String {
        """
        Test Case '\(name)' failed (0.002 seconds)
        Test Suite 'K' failed at 2026-12-15 22:46:12.103
        \t Executed 1 test, with 1 failure (0 unexpected) in 0.002 (0.002) seconds
        Test Suite 'Selected tests' failed at 2026-12-15 22:46:12.103
        \t Executed 1 test, with 1 failure (0 unexpected) in 0.002 (0.002) seconds


        """
    }

    private static func issue(_ name: String, line: Int = 3) -> String {
        "/w/Tests/T/K.swift:\(line): error: \(name) : failed - real\n"
    }

    private static func trap(_ number: Int) -> String { "T/K.swift:\(number): Fatal error: boom \(number)!\n\n" }

    /// A backtrace from its signal line's `... done ***` on, with the empty line the runtime ends it with.
    private static func dump(_ number: Int) -> String {
        """
        *** Program crashed: System trap at 0x0000ffff9320d824 ***

        Thread 0 "T-test-runner" crashed:

        0 [ra] 0x0000ffff936632cc K.testC\(number)() + 143 in T.so at /w/Tests/T/K.swift:\(number):19

        Images (20 omitted):

        Backtrace took 0.07s


        """
    }

    private static func crashLine(_ id: String) -> String { "error: Process '/b/T-test-runner \(id)\(crash5)\n" }

    private static func read(
        _ console: String, failing: [String], root: String? = "/w"
    ) throws -> [String: CellResult] {
        let xml = failing.map { id in
            let parts = id.split(separator: "/")
            return #"<testcase classname="\#(parts[0])" name="\#(parts[1])">"#
                + #"<failure message="failure"></failure></testcase>"#
        }
        let reading = try XCTestResultReader(packageRoot: root, locator: nil, dialect: .corelibs).read(
            xunit: Data("<testsuites><testsuite>\(xml.joined())</testsuite></testsuites>".utf8), console: console
        )
        #expect(reading.warnings.isEmpty)
        return Dictionary(uniqueKeysWithValues: reading.tests.compactMap { test in
            test.cell.map { (test.runnerID, $0) }
        })
    }

    @Test("A trap's lines printed before its process's first line stay with its own test")
    func crashesOutOfOrder() throws {
        let signal = "*** Signal 5: Backtracing from 0xffff9320d824..."
        let console = Self.crashLine("T.K/testC1") + Self.crashLine("T.K/testC2") + Self.crashLine("T.K/testC3")
            + "[3/3] Testing T.K/testC3\n"
            // 1: its trap before its first line, the dump after. 2: cut in the middle of the signal line.
            + Self.trap(1) + Self.start + "\n" + Self.started("K.testC1")
            + signal + " done ***\n\n" + Self.dump(1) + "\n"
            + Self.trap(2) + signal + Self.start + "\n" + Self.started("K.testC2")
            + " done ***\n\n" + Self.dump(2) + "\n"
            // 3: everything before its first line.
            + Self.trap(3) + signal + " done ***\n\n" + Self.dump(3)
            + Self.start + "\n" + Self.started("K.testC3") + "\n"
            + Self.start + "\n" + Self.started("K.testF") + Self.issue("K.testF") + Self.ended("K.testF")
        let cells = try Self.read(console, failing: ["T.K/testC1", "T.K/testC2", "T.K/testC3", "T.K/testF"])
        for number in 1...3 {
            let cell = try #require(cells["T.K/testC\(number)"])
            let log = try #require(cell.log)
            #expect(cell.outcome == .crash)
            #expect(log.components(separatedBy: "boom ").count == 2)
            #expect(log.contains("boom \(number)!"))
            #expect(log.contains("K.testC\(number)()"))
            #expect(log.contains("*** Signal 5: Backtracing from 0x…... done ***"))
            #expect(log.hasSuffix("T.K/testC\(number)\(Self.crash5)"))
        }
        #expect(cells["T.K/testF"]?.issues.map(\.message) == ["failed - real"])
        #expect(cells["T.K/testF"]?.issues.first?.details.isEmpty == true)
    }

    @Test("With no backtrace, the next test's trap is not the last test's")
    func crashesWithoutBacktrace() throws {
        let console = Self.start + "\n" + Self.started("K.testC1") + "T/K.swift:1: Fatal error: boom 1!\n\n"
            + "T/K.swift:2: Fatal error: boom 2!\n" + Self.start + "\n" + Self.started("K.testC2") + "\n"
        let cells = try Self.read(console, failing: ["T.K/testC1", "T.K/testC2"])
        #expect(cells["T.K/testC1"]?.log?.contains("boom 2!") == false)
        #expect(cells["T.K/testC2"]?.log?.contains("boom 2!") == true)
    }

    @Test("Output without a line end before XCTest's lines", arguments: ["connecting... ", "HTTP/1.1 200 OK\r\n"])
    func unterminatedOutput(printed: String) throws {
        let console = printed + Self.start + "\n" + Self.started("K.testA") + printed + Self.issue("K.testA")
            + printed + Self.ended("K.testA")
            + Self.start + "\n" + printed + Self.started("K.testB")
            + Self.issue("K.testB", line: 4) + Self.ended("K.testB")
        let cells = try Self.read(console, failing: ["T.K/testA", "T.K/testB"])
        #expect(cells["T.K/testA"]?.issues.map(\.message) == ["failed - real"])
        #expect(cells["T.K/testA"]?.issues.first?.location == IssueLocation(path: "Tests/T/K.swift", line: 3))
        #expect(cells["T.K/testB"]?.issues.first?.location == IssueLocation(path: "Tests/T/K.swift", line: 4))
        #expect(cells.values.allSatisfy { $0.outcome == .fail(site: .outside) })
    }

    @Test("A message that ends in a carriage return", arguments: [XCTestConsoleDialect.corelibs, .darwin])
    func carriageReturn(dialect: XCTestConsoleDialect) {
        let name = dialect == .darwin ? "-[T.K testA]" : "K.testA"
        let failure = "/w/K.swift:3: error: \(name) : failed - a\r\n"
        let console = dialect == .darwin
            ? "Test Case '\(name)' started.\n" + failure + "Test Case '\(name)' failed (0.1 seconds).\n"
            : Self.start + "\n" + Self.started(name) + failure + Self.ended(name)
        let cases = [XUnitTestCase(classname: "T.K", name: "testA", failureMessages: ["failure"])]
        let index = ConsoleIndex(console, dialect: dialect, cases: cases)
        #expect(index.issues["T.K/testA"]?.map(\.fullText) == ["failed - a"])
        #expect(index.unfinished.isEmpty)
    }

    @Test("A test that prints a whole XCTest log keeps its own result, and the test it names keeps its own")
    func printedLog() throws {
        let log = Self.start + "\n" + Self.started("K.testA") + "/x/Y.swift:3: error: K.testA : printed\n"
            + "Test Case 'K.testA' failed (0.1 seconds)\n" + Self.crashLine("X.K/testA")
        let console = Self.start + "\n" + Self.started("K.testP") + log + Self.issue("K.testP") + Self.ended("K.testP")
            + Self.start + "\n" + Self.started("K.testA") + Self.issue("K.testA") + Self.ended("K.testA")
        let cells = try Self.read(console, failing: ["T.K/testP", "T.K/testA"])
        #expect(cells["T.K/testP"]?.issues.map(\.message) == ["failed - real"])
        #expect(cells["T.K/testA"]?.issues.map(\.message) == ["failed - real"])
    }

    @Test("SwiftPM's crash line in the middle of another test's output")
    func crashLineInside() throws {
        let console = Self.start + "\n" + Self.started("K.testA") + Self.issue("K.testA") + "noise li"
            + Self.crashLine("T.K/testC") + "ne 1\n" + Self.ended("K.testA")
            + Self.start + "\n" + Self.started("K.testC") + "\n"
        let cells = try Self.read(console, failing: ["T.K/testA", "T.K/testC"])
        #expect(cells["T.K/testA"]?.issues.first?.details == ["noise line 1"])
        let crash = "error: Process '/b/T-test-runner T.K/testC\(Self.crash5)"
        #expect(cells["T.K/testC"]?.issues.map(\.message) == [crash])
    }

    @Test("A trap after the test's last line is still the test's crash")
    func crashInClassTearDown() throws {
        let console = Self.crashLine("T.K/testA") + Self.start + "\n" + Self.started("K.testA")
            + "Test Case 'K.testA' passed (0.1 seconds)\n\n"
        #expect(try Self.read(console, failing: ["T.K/testA"])["T.K/testA"]?.outcome == .crash)
        // The same with the crash line inside another test's output.
        let inside = Self.start + "\n" + Self.started("K.testB") + Self.issue("K.testB") + Self.crashLine("T.K/testA")
            + Self.ended("K.testB") + Self.start + "\n" + Self.started("K.testA")
            + "Test Case 'K.testA' passed (0.1 seconds)\n\n"
        let cells = try Self.read(inside, failing: ["T.K/testB", "T.K/testA"])
        #expect(cells["T.K/testA"]?.outcome == .crash)
        #expect(cells["T.K/testB"]?.issues.map(\.message) == ["failed - real"])
    }

    @Test("Where an issue's path starts", arguments: [
        ("/w/Tests/T/A.swift", "/w/Tests/T/A.swift"), ("50%.../w/Tests/T/A.swift", "/w/Tests/T/A.swift"),
        ("T/A.swift", "T/A.swift"), ("50% T/A.swift", "T/A.swift"), ("OtherT/A.swift", "OtherT/A.swift"),
        ("Lib/T/A.swift", "Lib/T/A.swift"), ("/usr/T/A.swift", "/usr/T/A.swift"), ("done<EXPR>", "<EXPR>"),
    ])
    func pathStart(text: String, path: String) {
        let paths = XCTestIssuePath(root: "/w", cases: [XUnitTestCase(classname: "T.K", name: "testA")])
        let split = paths.split(text)
        #expect(split.path == path)
        #expect(split.printed + split.path == text)
    }
}

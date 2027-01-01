import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-3, E113: XCTest's macOS lines after text a test left unfinished, and lines that only look like them.
/// The shapes are those of real 6.4.4 runs.
@Suite("XCTest's macOS console: unfinished and misleading lines (SW-3)")
struct DarwinConsoleTests {
    private static let time = "2026-12-16 03:38:13.576."
    private static let start = "Test Suite 'Selected tests' started at \(time)\nTest Suite 'K' started at \(time)\n"

    private static func started(_ test: String) -> String { "Test Case '-[T.K \(test)]' started.\n" }

    private static func issue(_ test: String, _ message: String = "failed - real") -> String {
        "/r/w/Tests/T/K.swift:12: error: -[T.K \(test)] : \(message)\n"
    }

    private static func last(_ test: String) -> String { "Test Case '-[T.K \(test)]' failed (0.002 seconds).\n" }

    private static func summary(unexpected: Int = 0) -> String {
        let counts = "\t Executed 1 test, with 1 failure (\(unexpected) unexpected) in 0.002 (0.002) seconds\n"
        return "Test Suite 'K' failed at \(time)\n\(counts)Test Suite 'Selected tests' failed at \(time)\n\(counts)"
    }

    /// The whole output of a failing test, with `SwiftPM`'s empty line.
    private static func output(_ test: String) -> String {
        start + started(test) + issue(test) + last(test) + summary() + "\n"
    }

    private static func crashLine(_ test: String) -> String {
        "error: Process '/X/xctest -XCTest T.K/\(test) /p/T.xctest' exited with unexpected signal code 5\n"
    }

    private static func read(_ console: String, failing: [String]) throws -> [String: CellResult] {
        let cases = failing.map { name in
            #"<testcase classname="T.K" name="\#(name)"><failure message="failure"></failure></testcase>"#
        }
        let xunit = "<testsuites><testsuite>\(cases.joined())</testsuite></testsuites>"
        let locator = FailureSiteLocator(
            entries: failing.map { name in
                InventoryEntry(
                    key: TestKey(module: "T", suitePath: ["K"], name: name), file: "Tests/T/K.swift",
                    span: LineSpan(start: 10, end: 14), framework: "xctest", bodyHash: "h"
                )
            },
            setupSpans: [:]
        )
        let reading = try XCTestResultReader(packageRoot: "/r/w", locator: locator, dialect: .darwin)
            .read(xunit: Data(xunit.utf8), console: console)
        return Dictionary(uniqueKeysWithValues: reading.tests.compactMap { test in
            test.cell.map { (String(test.runnerID.dropFirst("T.K/".count)), $0) }
        })
    }

    @Test("A failed assertion reads FAIL@A whatever the test left unfinished before XCTest's lines", arguments: [
        ("connecting... ", ""), ("", "closing... "), ("1", "2"), ("a\nb ", "\n\nc "), ("/usr/bin/tool", "50%"),
        ("reading /r/w/Tests/T/K.swift", ""), ("at /x/Y.swift:3: ", "Test Suite 'K' "), ("\r10%\r20%", "\r30%"),
    ])
    func unfinishedText(before: String, after: String) throws {
        let console = Self.start + Self.started("testA") + before + Self.issue("testA") + after + Self.last("testA")
            + Self.summary() + "\n" + Self.output("testB")
        let cells = try Self.read(console, failing: ["testA", "testB"])
        let cell = try #require(cells["testA"])
        #expect(cell.outcome == .fail(site: .assertion))
        #expect(cell.issues.map(\.message) == ["failed - real"])
        #expect(cell.issues.first?.location == IssueLocation(path: "Tests/T/K.swift", line: 12))
        #expect(cell.issues.first?.details.joined(separator: "\n") == after)
        #expect(cells["testB"]?.issues.first?.details.isEmpty == true)
    }

    @Test("A thrown error after unfinished text reads ERROR, its text kept out of the path")
    func thrownError() throws {
        let console = Self.start + Self.started("testA") + "opening... "
            + Self.issue("testA", "failed: caught error: \"E\"") + "x " + Self.last("testA")
            + Self.summary(unexpected: 1)
        let cell = try #require(try Self.read(console, failing: ["testA"])["testA"])
        #expect(cell.outcome == .error)
        #expect(cell.issues.first?.location?.path == "Tests/T/K.swift")
    }

    @Test("A process that ends without a result still reads CRASH, also after text from class setUp")
    func death() throws {
        for before in ["", "class setUp... "] {
            let console = Self.start + before + Self.started("testA") + "a " + Self.issue("testA") + "leaving... \n"
                + Self.output("testB")
            let cells = try Self.read(console, failing: ["testA", "testB"])
            let cell = try #require(cells["testA"])
            #expect(cell.outcome == .crash)
            #expect(cell.log?.contains("failed - real\nleaving... \n") == true)
            #expect(cells["testB"]?.outcome == .fail(site: .assertion))
        }
    }

    @Test("Text a process writes before XCTest's first line does not hide where the last one ended")
    func textBeforeTheProcess() throws {
        let console = Self.start + Self.started("testA") + "loaded " + Self.output("testB")
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .crash)
        #expect(cells["testA"]?.log?.contains("testB") == false)
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("XCTest's closing summary says a test ended when SwiftPM dropped its last line")
    func droppedLastLine() throws {
        let thrown = Self.start + Self.started("testA") + Self.summary(unexpected: 1) + "\n"
        let cells = try Self.read(
            thrown + Self.start + Self.started("testB") + Self.issue("testB") + "x " + Self.summary() + "\n",
            failing: ["testA", "testB"]
        )
        #expect(cells["testA"]?.outcome == .fail(site: .outside))
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("A running test is believed only about itself: a console it prints is its own text")
    func printedConsole() throws {
        let printed = "log: " + Self.start + Self.started("testB") + Self.issue("testB", "failed - printed")
            + Self.last("testB") + Self.summary(unexpected: 1)
        let first = Self.start + Self.started("testA") + Self.issue("testA") + printed + Self.last("testA")
            + Self.summary() + "\n"
        for console in [first + Self.output("testB"), Self.output("testB") + first] {
            let cells = try Self.read(console, failing: ["testA", "testB"])
            #expect(cells["testA"]?.outcome == .fail(site: .assertion))
            #expect(cells["testA"]?.issues.first?.details.count == 9)
            #expect(cells["testB"]?.issues.map(\.message) == ["failed - real"])
        }
    }

    @Test("A test that died keeps its CRASH when a later test prints its last line")
    func printedLastLine() throws {
        let console = Self.start + Self.started("testA") + "leaving\n" + Self.start + Self.started("testB")
            + "note " + Self.last("testA") + Self.issue("testB") + Self.last("testB") + Self.summary()
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .crash)
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("A test that died keeps its CRASH when SwiftPM dropped the first lines of the next output", arguments: [
        "", issue("testB"), issue("testB") + last("testB"), last("testB"), start, start + issue("testB"),
    ])
    func nextOutputWithoutFirstLine(rest: String) throws {
        // With nothing but the summary left, the console is one of testA's process ending by itself.
        let dies = rest.isEmpty ? Outcome.fail(site: .outside) : .crash
        let hasIssue = rest.contains("error:")
        let console = Self.start + Self.started("testA") + "leaving\n\n" + rest + Self.summary()
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == dies)
        #expect(cells["testB"]?.outcome == .fail(site: hasIssue ? .assertion : .outside))
        let failed = try Self.read(
            Self.start + Self.started("testA") + Self.issue("testA") + "\n" + rest + Self.summary(),
            failing: ["testA", "testB"]
        )
        #expect(failed["testA"]?.outcome == (rest.isEmpty ? .fail(site: .assertion) : .crash))
    }

    @Test("XCTest's lines that a test prints before it dies are text, whatever test they name", arguments: [
        started("testB"), issue("testB", "failed - printed"), last("testB"), started("testA"),
        started("testP"), issue("testP", "failed - printed"), last("testP"),
        started("testB") + issue("testB", "failed - printed") + last("testB"),
        "Test Suite 'Selected tests' failed at \(time)\n",
    ], ["", "log: "])
    func printedBeforeDeath(copy: String, before: String) throws {
        let dying = Self.start + Self.started("testA") + Self.issue("testA") + before + copy + "leaving\n\n"
        for console in [dying + Self.output("testB"), Self.output("testB") + dying] {
            let cells = try Self.read(console, failing: ["testA", "testB"])
            #expect(cells["testA"]?.outcome == .crash)
            #expect(cells["testB"]?.outcome == .fail(site: .assertion))
            #expect(cells["testB"]?.issues.map(\.message) == ["failed - real"])
            if !copy.hasPrefix("Test Suite") {
                let printed = "\(before)\(copy)leaving\n".replacingOccurrences(of: "/r/w/", with: "")
                #expect(cells["testA"]?.log?.contains(printed) == true)
            }
        }
    }

    @Test("A printed first line of another test ends nothing, though that test's own was dropped")
    func onlyFirstLineIsACopy() throws {
        let console = Self.start + Self.started("testA") + Self.issue("testA") + Self.started("testB")
            + Self.last("testA") + Self.summary() + "\n" + Self.start
            + Self.issue("testB") + Self.last("testB") + Self.summary()
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .fail(site: .assertion))
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("A test that prints a whole console and dies does not open a test again that ended")
    func printedConsoleBeforeDeath() throws {
        let console = Self.output("testB") + Self.start + Self.started("testA") + "log: " + Self.start
            + Self.started("testB") + "cut\n"
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .crash)
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("A test ends at its own last line, not at that of the same test in a process it ran")
    func sameTestInAChild() throws {
        let passed = "Test Case '-[T.K testA]' passed (0.001 seconds).\n"
        let counts = "\t Executed 1 test, with 0 failures (0 unexpected) in 0.001 (0.001) seconds\n"
        let child = Self.start + Self.started("testA") + "child " + passed
            + "Test Suite 'Selected tests' passed at \(Self.time)\n" + counts
        let console = Self.start + Self.started("testA") + child + "q " + Self.issue("testA", "why (E)")
            + Self.last("testA") + Self.summary(unexpected: 1) + "\n" + Self.output("testB")
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .error)
        #expect(cells["testA"]?.issues.map(\.message) == ["why (E)"])
        #expect(cells["testB"]?.outcome == .fail(site: .assertion))
    }

    @Test("A crash log keeps the text before an issue, and a message that ends like another test's first line")
    func crashLogText() throws {
        let message = "failed - Test Case '-[T.K testP]' started."
        let console = Self.start + Self.started("testA") + "connecting... " + Self.issue("testA", message) + "leaving\n"
        let cell = try #require(try Self.read(console, failing: ["testA"])["testA"])
        #expect(cell.outcome == .crash)
        #expect(cell.log?.contains("connecting... \n") == true)
        #expect(cell.log?.contains("\(message)\nleaving\n") == true)
    }

    @Test("A message that ends like a test's line is a message")
    func messageLikeALastLine() throws {
        for ending in ["failed (0.1 seconds).", "started."] {
            let message = "failed - Test Case '-[T.K testA]' \(ending)"
            let console = Self.start + Self.started("testA") + Self.issue("testA", message) + "x "
            let ended = try Self.read(console + Self.last("testA") + Self.summary(), failing: ["testA"])
            #expect(ended["testA"]?.outcome == .fail(site: .assertion))
            #expect(ended["testA"]?.issues.map(\.message) == [message])
            #expect(try Self.read(console, failing: ["testA"])["testA"]?.outcome == .crash)
        }
    }

    @Test("SwiftPM's crash line counts where it stands, and takes nothing from the test around it")
    func crashLines() throws {
        let console = Self.start + Self.started("testA") + "p " + Self.issue("testA") + Self.crashLine("testB")
            + "more\n" + Self.last("testA") + Self.summary() + "\n" + Self.start + "s " + Self.started("testB")
            + "bye T/K.swift:3: Fatal error: boom\n\n"
        let cells = try Self.read(console, failing: ["testA", "testB"])
        #expect(cells["testA"]?.outcome == .fail(site: .assertion))
        #expect(cells["testA"]?.issues.first?.details == ["more"])
        #expect(cells["testB"]?.outcome == .crash)
        #expect(cells["testB"]?.log?.hasPrefix("bye T/K.swift:3: Fatal error: boom\n") == true)
    }

    @Test("SW-1a: an expected failure nothing matched reads XPASS when the test prints after it", arguments: [
        "Expected failure but none recorded", "Expected failure 'known' but none recorded",
        "Expected failure 'known\nin two lines' but none recorded",
    ])
    func unmatchedExpectedFailure(message: String) throws {
        let console = Self.start + Self.started("testA") + "p " + Self.issue("testA", message) + "after\nq "
            + Self.last("testA") + Self.summary(unexpected: 1)
        #expect(try Self.read(console, failing: ["testA"])["testA"]?.outcome == .xpass)
    }

    @Test("Many tests that died, and one that prints the lines of them all, are read in linear time")
    func manyStarts() {
        let names = (0..<4_000).map { "test\($0)" }
        let console = names.map { Self.start + Self.started($0) + "\n" }.joined()
            + Self.start + Self.started("testZ") + names.map { Self.started($0) + Self.last($0) }.joined()
            + Self.issue("testZ") + Self.last("testZ") + Self.summary()
        let cases = (names + ["testZ"]).map { XUnitTestCase(classname: "T.K", name: $0, failureMessages: ["failure"]) }
        let index = ConsoleIndex(console, dialect: .darwin, cases: cases, root: "/r/w")
        #expect(index.unfinished.count == names.count)
        #expect(index.issues.keys.sorted() == ["T.K/testZ"])
    }

    @Test("Where an issue's path starts under a real root", arguments: [
        ("/private/tmp/p/A.swift", "/private/tmp/p/A.swift"), ("x/tmp/p/A.swift", "/tmp/p/A.swift"),
        ("x/private/tmp/p/A.swift", "/private/tmp/p/A.swift"), ("/tmp/p/A.swift/tmp/p/B.swift", "/tmp/p/B.swift"),
        ("in /tmp/p/a b/A.swift: /private/tmp/p/a b/B.swift", "/private/tmp/p/a b/B.swift"),
        ("p /opt/h/H.swift", "/opt/h/H.swift"), ("x /tmp/p/<unknown>", "/tmp/p/<unknown>"), ("x<unknown>", "<unknown>"),
    ])
    func pathStart(text: String, path: String) {
        for root in ["/tmp/p", "/private/tmp/p"] {
            let split = XCTestIssuePath(root: root, cases: []).split(text)
            #expect(split.path == path)
            #expect(split.printed + split.path == text)
        }
        #expect(XCTestIssuePath(root: "/app", cases: []).split("x /app/app/A.swift").path == "/app/app/A.swift")
    }
}

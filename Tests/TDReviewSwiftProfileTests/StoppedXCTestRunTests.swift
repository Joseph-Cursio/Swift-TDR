import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E111, E112: which XCTest results of a run the watchdog stopped stand, and the order of the reruns.
@Suite("A stopped XCTest run (E111)")
struct StoppedXCTestRunTests {
    private static func result(_ name: String, _ cell: CellResult) -> TestRunResult {
        let key = TestKey(module: "T", suitePath: ["K"], name: name)
        return TestRunResult(key: key, runnerID: "T.K/\(name)", file: nil, cell: cell)
    }

    private static func crash(_ message: String) -> CellResult {
        CellResult(outcome: .crash, issues: [IssueEvidence(location: nil, message: message)])
    }

    private static func run(timedOut: Bool) -> SwiftTestRun {
        SwiftTestRun(
            outcome: ProcessOutcome(termination: .exited(1), timedOut: timedOut, logPath: ""),
            reading: nil, console: "", warnings: [], unexplained: ["T.K/a", "T.K/c"]
        )
    }

    private static let tests = [
        result("a", CellResult(outcome: .fail(site: .outside))),
        result("b", crash("error: Process '/b/T-test-runner T.K/b' exited with unexpected signal code 5")),
        result("c", CellResult(outcome: .fail(site: .outside))),
        result("d", CellResult(outcome: .fail(site: .assertion))),
        result("hang", crash(XCTestResultReader.endedWithoutResult)),
        result("z", CellResult(outcome: .pass)),
    ]

    @Test("The test that hung is rerun before the failures the console does not explain")
    func order() {
        let settled = Self.run(timedOut: true).settled(Self.tests)
        #expect(settled.stopped.map(\.runnerID) == ["T.K/hang", "T.K/a", "T.K/c"])
        #expect(settled.results.map(\.runnerID) == ["T.K/b", "T.K/d", "T.K/z"])
    }

    @Test("A run that was not stopped keeps every result")
    func notStopped() {
        let settled = Self.run(timedOut: false).settled(Self.tests)
        #expect(settled.stopped.isEmpty)
        #expect(settled.results.map(\.runnerID) == Self.tests.map(\.runnerID))
    }

    @Test("A failure the console says nothing about is unexplained; one with a line, or a crash, is not")
    func unexplained() throws {
        let console = CorelibsConsoleText.crashLine("T.K/testC") + CorelibsConsoleText.start("K.testA")
            + CorelibsConsoleText.failed("K.testA") + CorelibsConsoleText.start("K.testB")
        let xml = ["A", "B", "C", "D"].map {
            #"<testcase classname="T.K" name="test\#($0)"><failure message="failure"></failure></testcase>"#
        }
        let read = try XCTestResultReader(packageRoot: "/w", locator: nil, dialect: .corelibs).readWithGaps(
            xunit: Data("<testsuites><testsuite>\(xml.joined())</testsuite></testsuites>".utf8), console: console
        )
        #expect(read.unexplained == ["T.K/testD"])
        #expect(read.reading.tests.first { $0.runnerID == "T.K/testB" }?.cell?.issues.first?.message
            == XCTestResultReader.endedWithoutResult)
    }
}

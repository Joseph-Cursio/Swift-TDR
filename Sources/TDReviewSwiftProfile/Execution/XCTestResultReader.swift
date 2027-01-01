import Foundation
import TDReviewCore

/// SW-3, E9: XCTest under SwiftPM, read from a `swift test --parallel --xunit-output F` run:
/// the xUnit file gives the tests and pass / fail; the console gives each failure's location
/// and message, thrown errors, unmatched strict expected failures and crashes.
///
/// The channel is lossy: an `XCTSkip` and a matched `XCTExpectFailure` both read PASS
/// ("passed-or-skipped", FI-10), so `reports_skipped` and `reports_expected_failure` are false.
///
/// SW-26, E112: Linux's XCTest (swift-corelibs-xctest) spells its lines differently and gives a thrown
/// error no location; ``dialect`` says which of the two wrote the console.
public struct XCTestResultReader: Sendable {
    public static let channel = "xctest-xunit"
    /// XCTest's message for an error thrown out of a test or its `setUp`.
    static let thrownPrefix = "failed: caught error:"
    /// The same on Linux, located at `<EXPR>:0` (E112).
    static let corelibsThrownPrefix = "threw error \""
    /// SW-1a: a strict `XCTExpectFailure` that nothing matched, with and without a reason.
    static let unmatchedExpectedFailure = (prefix: "Expected failure '", suffix: "' but none recorded")
    static let unmatchedExpectedFailureWithoutReason = "Expected failure but none recorded"
    /// What a process that ended without a test result gets as its crash message.
    static let endedWithoutResult = "the test's process ended without a test result"
    /// NO-2: the detail line of a failure located at the test's declaration.
    static let declarationDetail = IssueEvidence.declarationNote + "the console gave none (E9)"
    /// NO-2: the message of an xUnit failure whose `message` attribute is empty.
    static let unexplainedMessage = "xUnit reported a failure without a message, and the console gave none"

    public var locator: FailureSiteLocator?
    public var dialect: XCTestConsoleDialect
    /// E119: the runner's module names, back to their targets'.
    public var modules = TestModuleNames()
    private var paths: PackagePaths

    public init(packageRoot: String?, locator: FailureSiteLocator?, dialect: XCTestConsoleDialect = .host) {
        self.init(packageRoot: packageRoot, locator: locator, run: nil, dialect: dialect)
    }

    /// NFR-1, E89: `run` scrubs the run's scratch directory from a crash log before it is
    /// bounded (NO-2).
    init(
        packageRoot: String?, locator: FailureSiteLocator?, run: RunPathScrubber?, dialect: XCTestConsoleDialect = .host
    ) {
        self.dialect = dialect
        self.paths = PackagePaths(root: packageRoot, run: run)
        self.locator = locator
    }

    public func read(xunit: Data, console: String) throws -> RunReading {
        try readWithGaps(xunit: xunit, console: console).reading
    }

    /// The reading, and the runner IDs of the failures the console says nothing about: in a run the
    /// watchdog stopped, their processes may have been stopped too (E111).
    func readWithGaps(xunit: Data, console: String) throws -> (reading: RunReading, unexplained: Set<String>) {
        guard let cases = XUnitParser.testCases(in: xunit) else {
            throw XUnitFormatError()
        }
        let index = ConsoleIndex(console, dialect: dialect, cases: cases, root: paths.root)
        var tests: [TestRunResult] = []
        var warnings = index.warnings
        var seen: Set<String> = []
        var unexplained: Set<String> = []
        for testCase in cases {
            guard let key = RunnerTestID.key(from: testCase.keyedRunnerID).map(modules.key) else {
                warnings.append("xUnit test case without a module and class: \(testCase.runnerID)")
                continue
            }
            seen.insert(testCase.runnerID)
            if !testCase.failureMessages.isEmpty, !index.explains(testCase.runnerID) {
                unexplained.insert(testCase.runnerID)
            }
            var cell = cell(for: testCase, key: key, console: index)
            if testCase.isUnselectable, cell.outcome == .pass {
                // E9: `xctest -XCTest` cannot select a private or nested class, so it ran nothing.
                cell = CellResult(outcome: .notRun)
                warnings.append(
                    "\(key.description) is in a private or nested XCTest class, which --parallel cannot run"
                )
            }
            tests.append(TestRunResult(key: key, runnerID: testCase.runnerID, file: nil, cell: cell))
        }
        for id in index.reportedIDs.subtracting(seen).sorted() {
            warnings.append("console reports \(id), which the xUnit file does not list")
        }
        let reading = RunReading(
            channel: Self.channel,
            channelVersion: nil,
            capabilities: SwiftChannelCapabilities.xctestSwiftPM(assertionSite: locator != nil),
            tests: tests,
            processes: [],
            warnings: warnings
        )
        return (reading, unexplained)
    }

    private func cell(for testCase: XUnitTestCase, key: TestKey, console: ConsoleIndex) -> CellResult {
        let id = testCase.runnerID
        let ended = console.unfinished.contains(id) && !testCase.failureMessages.isEmpty
            ? Self.endedWithoutResult : nil
        if let crash = console.crashes[id] ?? ended {
            let printed = SwiftBacktraceTrimmer.trim(console.logs[id] ?? []) + [crash]
            let log = CellResult.boundedLog(paths.scrub(printed.joined(separator: "\n")))
            let evidence = IssueEvidence(location: nil, message: paths.scrub(crash))
            return CellResult(outcome: .crash, issues: [evidence], log: log)
        }
        guard !testCase.failureMessages.isEmpty else {
            return CellResult(outcome: testCase.skipped ? .skipped : .pass)
        }
        let issues = console.issues[id] ?? []
        guard !issues.isEmpty else {
            // E112: the lines that say so are lost, but XCTest counted every failure as unexpected.
            let isThrown = dialect == .corelibs && (console.unexpected[id] ?? 0) > 0
            return unexplainedFailure(testCase, key: key, isThrown: isThrown)
        }
        let unmatched = issues.filter(Self.isUnmatchedExpectedFailure)
        let red = issues.filter { !Self.isUnmatchedExpectedFailure($0) }
        if red.isEmpty {
            return CellResult(outcome: .xpass, issues: unmatched.map { evidence($0, key: key, site: nil) })
        }
        let hasUnexpected = (console.unexpected[id] ?? 0) > 0
        let thrown = red.filter { isThrown($0.message, unexpected: hasUnexpected) }
        let failures = red.filter { !isThrown($0.message, unexpected: hasUnexpected) }
        let failureEvidence = failures.map { issue in
            let site = locator?.site(of: location(issue, key: key), test: key, file: testFile(key, issue: issue))
            return evidence(issue, key: key, site: site ?? .outside)
        }
        let sites = failureEvidence.compactMap(\.site)
        // E3 as amended by E43: FAIL(setup), FAIL@A, ERROR, FAIL(outside).
        let outcome: Outcome = if sites.contains(.setup) {
            .fail(site: .setup)
        } else if sites.contains(.assertion) {
            .fail(site: .assertion)
        } else if !thrown.isEmpty {
            .error
        } else {
            .fail(site: .outside)
        }
        return CellResult(outcome: outcome, issues: failureEvidence + thrown.map { evidence($0, key: key, site: nil) })
    }

    /// E9: a failure the console did not explain reads FAIL(outside) with xUnit's message.
    /// NO-2: it is located at the test's declaration from the arm's inventory, with a detail line
    /// saying so; the site stays `outside`, since no failure line was reported.
    private func unexplainedFailure(_ testCase: XUnitTestCase, key: TestKey, isThrown: Bool) -> CellResult {
        let declaration = locator?.declaration(of: key, file: nil)
        let details = declaration == nil ? [] : [Self.declarationDetail]
        let evidence = testCase.failureMessages.map { message in
            IssueEvidence(
                location: declaration, message: message.isEmpty ? Self.unexplainedMessage : message,
                details: details, site: isThrown ? nil : .outside
            )
        }
        return CellResult(outcome: isThrown ? .error : .fail(site: .outside), issues: evidence)
    }

    /// XCTest's console names no declaring file; a failure in the test body is in it, so the
    /// failure's own file is tried as the test's file (a `#fileID` spelling resolved, E90).
    private func testFile(_ key: TestKey, issue: ConsoleIndex.Issue) -> String? {
        guard let path = location(issue, key: key)?.path, let locator, locator.knows(key, file: path) else {
            return nil
        }
        return path
    }

    /// Its reason can have more than one line, and the test may print after it (E113).
    private static func isUnmatchedExpectedFailure(_ issue: ConsoleIndex.Issue) -> Bool {
        let (prefix, suffix) = unmatchedExpectedFailure
        return issue.message == unmatchedExpectedFailureWithoutReason
            || issue.message.hasPrefix(prefix)
            && ([issue.message] + issue.continuation).contains { $0.hasSuffix(suffix) }
    }

    /// E9: an error thrown out of the test or its `setUp` (`failed: caught error: …`), or, when
    /// XCTest counted an unexpected failure for the test, any issue that is not an assertion's
    /// (`XCTAssert… failed`, `XCTFail`'s `failed - …`): an uncaught Objective-C exception reads
    /// `<reason> (<ExceptionName>)`.
    /// Linux has no such exceptions, and its thrown errors have a message of their own (E112).
    private func isThrown(_ message: String, unexpected: Bool) -> Bool {
        if dialect == .corelibs {
            return message.hasPrefix(Self.corelibsThrownPrefix)
        }
        if message.hasPrefix(Self.thrownPrefix) {
            return true
        }
        return unexpected && !message.hasPrefix("XCT") && !message.hasPrefix("failed")
    }

    /// NO-2: an issue's location relative to the package root; a `#fileID`-spelled path
    /// (`file: StaticString = #file` in Swift 6 mode) names the test file of `key`'s module
    /// it identifies, when the locator knows one (E90).
    private func location(_ issue: ConsoleIndex.Issue, key: TestKey) -> IssueLocation? {
        paths.relative(issue.path).map { path in
            let location = IssueLocation(path: path, line: issue.line)
            return locator?.resolved(location, test: key) ?? location
        }
    }

    private func evidence(_ issue: ConsoleIndex.Issue, key: TestKey, site: FailureSite?) -> IssueEvidence {
        var details = XCTestMessage.rest(of: issue)
        while details.last?.isEmpty == true {
            details.removeLast()
        }
        var place = location(issue, key: key)
        if dialect == .corelibs, issue.line == 0 {
            // `<EXPR>:0`: Linux says nowhere where an error was thrown (NO-2, E77, E112).
            place = locator?.declaration(of: key, file: nil)
            if place != nil { details.append(Self.declarationDetail) }
        }
        return IssueEvidence(location: place, message: issue.message, details: details, site: site)
    }
}

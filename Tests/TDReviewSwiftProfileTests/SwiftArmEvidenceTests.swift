import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// ID-3, EX-9, NO-2, NFR-1: exact rerun filters, build diagnostics and the run-path scrub.
@Suite("Swift arms: exact rerun filters, build diagnostics, run paths")
struct SwiftArmEvidenceTests {
    private static func pending(_ runnerID: String, file: String? = nil) -> PendingTest {
        let key = TestKey(module: "LibTests", suitePath: [], name: "check()")
        return PendingTest(TestRunResult(key: key, runnerID: runnerID, file: file, cell: CellResult(outcome: .pass)))
    }

    @Test("A test with a known runner ID is selected by the whole ID, so same-named tests in other files are not")
    func exactFilter() throws {
        let test = Self.pending("LibTests.check()/A.swift:2:2")
        #expect(SwiftTestFilter.swiftTesting(test) == #"^LibTests\.check\(\)/A\.swift:2:2$"#)
        let regex = try NSRegularExpression(pattern: SwiftTestFilter.swiftTesting(test))
        for (id, matches) in [
            ("LibTests.check()/A.swift:2:2", true),
            ("LibTests.check()/B.swift:2:2", false),
            ("LibTests.check()/A.swift:2:20", false),
        ] {
            #expect((regex.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil) == matches, "\(id)")
        }
        // A runner ID without a location (from the inventory) falls back to the key's prefix.
        #expect(SwiftTestFilter.swiftTesting(Self.pending("LibTests.check()")) == #"^LibTests\.check\(\)"#)
        #expect(!SwiftTestFilter.hasSourceLocation("LibTests.S/t()"))
        #expect(SwiftTestFilter.hasSourceLocation("LibTests.S/t()/S.swift:10:4"))
    }

    @Test("A run's result for a test is the one with its runner ID, else its file, else the only one")
    func resultForTest() {
        let key = TestKey(module: "LibTests", suitePath: [], name: "check()")
        let results = [("A", Outcome.pass), ("B", Outcome.error)].map { file, outcome in
            TestRunResult(
                key: key, runnerID: "LibTests.check()/\(file).swift:2:2", file: "\(file).swift",
                cell: CellResult(outcome: outcome)
            )
        }
        let capabilities = SwiftChannelCapabilities.xctestSwiftPM(assertionSite: false)
        let reading = RunReading(
            channel: "c", channelVersion: nil, capabilities: capabilities, tests: results, processes: [], warnings: []
        )
        let run = SwiftTestRun(
            outcome: ProcessOutcome(termination: .exited(0), timedOut: false, logPath: ""),
            reading: reading,
            console: "",
            warnings: []
        )
        #expect(run.result(for: Self.pending("LibTests.check()/B.swift:2:2"))?.outcome == .error)
        #expect(run.result(for: Self.pending("LibTests.check()", file: "A.swift"))?.outcome == .pass)
        #expect(run.result(for: Self.pending("LibTests.check()")) == nil)
    }

    @Test("NO-2: a failed build's diagnostics are read from the whole log, colours and links removed")
    func buildDiagnostics() {
        let log = """
            [1/3] Compiling Lib Lib.swift
            /ws/pkg/Sources/Lib/Lib.swift:1:30: \u{1B}[1;31merror: \u{1B}[1;39mcannot convert value\u{1B}[0;0m \
            \u{1B}]8;;https://example.invalid\u{1B}\\[#Doc]\u{1B}]8;;\u{1B}\\
              |  `- error: cannot convert value
            /ws/pkg/Sources/Lib/Lib.swift:1:30: error: cannot convert value [#Doc]
            error: SwiftCompile normal arm64 Lib.swift failed with a nonzero exit code. Command line: …
            error: the package manifest at 'deps/Util/Package.swift' cannot be accessed
            error: Build failed
            """
        let text = BuildDiagnostics.plain(log)
        let issues = BuildDiagnostics.errors(in: text, paths: PackagePaths(root: "/ws/pkg"))
        #expect(issues.map(\.message) == [
            "cannot convert value",
            "the package manifest at 'deps/Util/Package.swift' cannot be accessed",
        ])
        #expect(issues.first?.location == IssueLocation(path: "Sources/Lib/Lib.swift", line: 1, column: 30))
    }

    @Test("NFR-1: the run's scratch path, in either spelling, reads <run> in details, logs and evidence")
    func runPathScrub() {
        let scrubber = RunPathScrubber(scratch: "/var/T/td-review-arms/ABC")
        let cell = CellResult(
            outcome: .infra(raw: "git -C /private/var/T/td-review-arms/ABC/R00/workspace failed"),
            issues: [IssueEvidence(location: nil, message: "at /var/T/td-review-arms/ABC/R00")],
            log: "-working-directory /private/var/T/td-review-arms/ABC/R11"
        )
        let scrubbed = scrubber.scrub(cell)
        #expect(scrubbed.outcome == .infra(raw: "git -C <run>/R00/workspace failed"))
        #expect(scrubbed.issues.first?.message == "at <run>/R00")
        #expect(scrubbed.log == "-working-directory <run>/R11")
        let arm = scrubber.scrub(ArmResult(arm: .r00, status: .infra, statusDetail: "/var/T/td-review-arms/ABC/x"))
        #expect(arm.statusDetail == "<run>/x")
    }
}

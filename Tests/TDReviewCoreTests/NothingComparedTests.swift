import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// E153: a run in which no test could be compared for a reason outside the code says so first, and counts none as
/// changed.
@Suite("E153: nothing was compared")
struct NothingComparedTests {
    private static let missing = "the build failed and submodule(s) Dep could not be written"
    private static let both = "Nothing was compared: neither the old nor the new code could be run (\(missing))"

    private static func arm(_ arm: Arm, _ detail: String? = nil) -> ArmResult {
        ArmResult(arm: arm, status: detail == nil ? .ran : .infra, statusDetail: detail)
    }

    private static func infra(_ detail: String? = nil) -> Outcome { .infra(raw: detail) }

    private static func line(_ rows: [MatrixRow], _ arms: [ArmResult], tier: Tier = .two) -> String? {
        NothingCompared(rows: rows, arms: arms, tier: tier)?.line
    }

    static func report() throws -> MatrixReport {
        var context = Fixture.context()
        context.arms = [
            arm(.r00, missing), arm(.r01, "R00 is infra, and R01 uses its workspace"),
            arm(.r10, "R11 is infra, and R10 uses its workspace"), arm(.r11, missing),
        ].map { result in
            var keyed = result
            keyed.key = ArmKeyFixture.key(result.arm, fingerprint: result.fingerprint)
            return keyed
        }
        let rows = [
            Fixture.row(.unchanged, [.r00: infra(missing), .r11: infra(missing)]),
        ]
        return try ReportFixture.report(rows, context: context)
    }

    @Test("Both sides with one reason give one clause, and two reasons give two")
    func sides() {
        let row = Fixture.row(.unchanged, [.r00: Self.infra(), .r11: Self.infra()])
        #expect(Self.line([row], [Self.arm(.r00, Self.missing), Self.arm(.r11, Self.missing)]) == Self.both)
        #expect(
            Self.line([row], [Self.arm(.r00, "disk full"), Self.arm(.r11, Self.missing)])
                == "Nothing was compared: the old code could not be run (disk full); "
                + "the new code could not be run (\(Self.missing))"
        )
    }

    @Test("One side is enough: there is nothing to compare the other with")
    func oneSide() {
        let old = Fixture.row(.unchanged, [.r00: Self.infra(), .r11: .pass])
        #expect(
            Self.line([old], [Self.arm(.r00, "disk full"), Self.arm(.r11)])
                == "Nothing was compared: the old code could not be run (disk full)"
        )
        let new = Fixture.row(.unchanged, [.r00: .pass, .r11: Self.infra()])
        #expect(
            Self.line([new], [Self.arm(.r00), Self.arm(.r11, "disk full")])
                == "Nothing was compared: the new code could not be run (disk full)"
        )
    }

    @Test("Tests that ran, and whose results can't be read, are not said not to have run")
    func unreadable() {
        let unread = Self.infra("another swift-testing")
        let row = Fixture.row(.unchanged, [.r00: unread, .r11: unread])
        #expect(
            Self.line([row], [Self.arm(.r00), Self.arm(.r11)])
                == "Nothing was compared: the tests gave no result that can be compared, on the old code or on the new "
                + "(another swift-testing)"
        )
        // EX-10: an arm that ran somewhere else than the other.
        var differs = Self.arm(.r11, "fingerprint differs from R00: toolchain")
        differs.tests = [TestRunResult(key: row.key, runnerID: "s", file: nil, cell: CellResult(outcome: .pass))]
        let compared = Fixture.row(.unchanged, [.r00: .pass, .r11: Self.infra()])
        #expect(
            Self.line([compared], [Self.arm(.r00), differs])
                == "Nothing was compared: the tests gave no result on the new code that can be compared "
                + "(fingerprint differs from R00: toolchain)"
        )
    }

    @Test("One test's reason doesn't stand for another's, nor the old code's for the new")
    func differentReasons() {
        let arms = [Self.arm(.r00), Self.arm(.r11)]
        let rows = ["PASS", "FAIL@A"].map { result in
            Fixture.row(.unchanged, [.r00: Self.infra("one of two: PASS"), .r11: Self.infra("one of two: \(result)")])
        }
        #expect(
            Self.line(rows, arms)
                == "Nothing was compared: the tests gave no result on the old code that can be compared "
                + "(one of two: PASS); the tests gave no result on the new code that can be compared "
                + "(2 different reasons, given with the tests)"
        )
    }

    @Test("Where the tier has nothing to compare, a side that couldn't be run is said, and one that ran isn't")
    func noPairs() {
        let arms = [Self.arm(.r00, Self.missing), Self.arm(.r11, Self.missing)]
        let edited = Fixture.row(.modifiedAssertive, [.r00: Self.infra()])
        for rows in [[], [Fixture.row(.new, [.r11: Self.infra()])], [edited]] {
            #expect(Self.line(rows, arms, tier: .zero) == Self.both)
        }
        let ran = [Self.arm(.r00), Self.arm(.r11)]
        #expect(Self.line([Fixture.row(.modifiedAssertive, [.r00: .pass, .r11: .pass])], ran, tier: .zero) == nil)
    }

    @Test("One test that was compared is enough for a count, and a run without INFRA keeps it")
    func compared() {
        let arms = [Self.arm(.r00), Self.arm(.r11)]
        let lost = Fixture.row(.unchanged, [.r00: .pass, .r11: Self.infra("crashed")])
        let read = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])
        #expect(Self.line([lost, read], arms) == nil)
        #expect(Self.line([read], arms) == nil)
        #expect(Self.line([], arms) == nil)
        // At tier 0 a new test has no pair to compare, which is no failure of the run.
        #expect(Self.line([Fixture.row(.new, [.r11: .pass])], arms, tier: .zero) == nil)
    }

    @Test("The report opens with it, without a count, and the lead gives it as its reason")
    func text() throws {
        var report = try Self.report()
        let lines = HeadlineRenderer.lines(try #require(report.findings), baseBroken: nil)
        #expect(Array(lines.prefix(2)) == [
            Self.both, "1 indeterminate · held: 0; whether they execute the change: unknown",
        ])
        #expect(lines.last == "lead: nothing was compared: hunk view first")
        #expect(MatrixRenderer.text(report, all: false).hasPrefix(Self.both + "\n"))
        #expect(!MatrixRenderer.text(report, all: false).contains("change outcome"))
        for line in lines {
            #expect(DenyList.violations(in: line).isEmpty)
        }

        let headline = MatrixBuilder(tier: .two, arms: report.arms).headline(report.rows)
        #expect(headline.changed == nil)
        report.headline = headline
        report.findings = nil
        #expect(MatrixRenderer.text(report, all: false).hasPrefix(Self.both + "\nheld: 0; "))
    }

    @Test("The comment has the reason as code, as it can quote the repository (NFR-14)")
    func markdown() throws {
        var report = try Self.report()
        let line = "**Nothing was compared:** neither the old nor the new code could be run (`\(Self.missing)`)\\\n"
        #expect(MarkdownComment.render(report).contains(line))
        report.headline = MatrixBuilder(tier: .two, arms: report.arms).headline(report.rows)
        report.findings = nil
        #expect(MarkdownComment.render(report).contains(line))
    }

    @Test("RP-5 (1.13): the JSON has the line, no count, and a lead that says so")
    func document() throws {
        let data = try MatrixRenderer.json(try Self.report())
        #expect(try SchemaValidator.standard().errors(in: data).isEmpty)
        let json = try PRReportDocumentTests.json(data)
        let headline = try #require(json["headline"] as? [String: Any])
        #expect(headline["nothing_compared"] as? String == Self.both)
        #expect(headline["changed"] == nil)
        #expect((json["lead"] as? [String: Any])?["nothing_compared"] as? Bool == true)
    }

    @Test("A lead stored before 1.13 decodes")
    func leadDecoding() throws {
        let stored = """
            {"view":"hunks","discriminating":0,"discriminatingRules":[],"flipped":0,"flippedRules":[],"baseBroken":true}
            """
        #expect(try !JSONDecoder().decode(LeadOrder.self, from: Data(stored.utf8)).nothingCompared)
    }

    @Test("td-review pr stops before it builds when both sides are one commit, and says how to go on")
    func sameCommit() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        let first = try fixture.commit("init")
        try fixture.write("README.md", "x")
        try fixture.commit("second")

        let problem = "error: base and head are the same commit, so there is nothing to compare\n"
        let found = try CLIRun.tdReview(["pr", "--package-path", fixture.root.path, "--base", "HEAD"])
        #expect(found.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(found.stdout.isEmpty)
        #expect(found.stderr.hasPrefix(problem + "For a pull request, check it out first (gh pr checkout 12)"))
        #expect(found.stderr.contains("For your own work, commit it first"))

        // Whoever named both needs no advice on how to name them.
        let given = try CLIRun.tdReview([
            "pr", "--package-path", fixture.root.path, "--base", first, "--head", "HEAD~1",
        ])
        #expect(given.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(given.stderr == problem)
    }
}

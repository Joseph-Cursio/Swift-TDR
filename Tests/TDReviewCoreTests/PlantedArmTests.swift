import Foundation
import TDReviewCore
import Testing

/// §13.3's planted-defect arm and planted property-test fixtures (M0, E96): every committed
/// fixture under `docs/conformance/planted/`, per variant, committed into a temporary repository
/// and taken through the real `td-review pr --format json`, then compared with its `expect.json`.
/// Falsification, not estimation: no rates (§13.1). Runs only with `TD_REVIEW_E2E=1`; fixtures that
/// resolve a pinned package also need `TD_REVIEW_NETWORK=1`. `TD_REVIEW_BIN` picks the binary (default:
/// the one built next to the test bundle, as the other end-to-end suites use); `TD_REVIEW_PLANTED`
/// limits the run to the fixtures it names (comma-separated ids).
@Suite(
    "Planted-defect arm and property-test fixtures (TD_REVIEW_E2E=1, §13.3)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct PlantedArmTests {
    @Test("A planted fixture's variant matches its answer key", arguments: PlantedCase.all(network: false))
    func planted(_ plantedCase: PlantedCase) throws {
        try Self.run(plantedCase)
    }

    @Test(
        "A planted fixture that resolves a pinned package matches its answer key (TD_REVIEW_NETWORK=1)",
        .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_NETWORK"] == "1"),
        arguments: PlantedCase.all(network: true)
    )
    func plantedWithNetwork(_ plantedCase: PlantedCase) throws {
        try Self.run(plantedCase)
    }

    /// Builds the variant's repository, runs `td-review pr`, and checks the key. A known gap expects
    /// exactly the mismatches it lists as a known issue and checks the rest of the key as usual, so
    /// a build that starts matching fails until the gap is dropped.
    static func run(_ plantedCase: PlantedCase) throws {
        let git = try GitFixture()
        defer { git.remove() }
        let shas = try plantedCase.fixture.commit(plantedCase.variant, into: git)
        let arguments = [
            "pr", "--package-path", git.root.path, "--base", shas.base, "--head", shas.head, "--format", "json",
        ] + (plantedCase.fixture.expectation.arguments ?? [])
        let binary = ProcessInfo.processInfo.environment["TD_REVIEW_BIN"].map { URL(fileURLWithPath: $0) }
        let run = try CLIRun.tdReview(arguments, binary: binary)
        try #require(run.status == ExitStatus.completed.rawValue, "TD-Review exit \(run.status): \(run.stderr)")
        let report = try PlantedReport(run.stdout)
        let gap = plantedCase.variant.knownGap
        let triage = PlantedCheck.triage(PlantedCheck.problems(plantedCase.variant, report), gap)
        #expect(triage.unexpected.isEmpty, "\(triage.unexpected.joined(separator: "\n"))\n\(report.summary)")
        if let gap {
            withKnownIssue("\(gap.requirement): \(gap.reason)") {
                #expect(triage.expected.isEmpty, "\(triage.expected.joined(separator: "\n"))")
            }
        }
    }
}

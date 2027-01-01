import Gherkin
import TDReviewCore

/// Cells as a feature writes them: the label the report prints (§6.5, RP-3), such as `PASS`,
/// `FAIL@A` or `FLAKY(2/3)`.
enum OutcomeText {
    /// Every outcome a scenario can give a cell. HARNESS-INCOMPATIBLE's reason and FLAKY's counts are one
    /// example each: no rule reads them.
    static let outcomes: [Outcome] = [
        .pass, .xpass,
        .fail(site: .assertion), .fail(site: .setup), .fail(site: .outside), .error, .crash, .timeout,
        .skipped, .xfail,
        .dncUnit, .dncCollateral, .dncTarget,
        .harnessIncompatible(reason: "overlay"),
        .notRun, .unattributed, .cancelled, .infra(raw: nil),
        .flaky(failures: 2, runs: 3), .unconfirmed,
    ]

    /// The outcome whose label is `text`.
    static func outcome(_ text: String) throws -> Outcome {
        guard let outcome = outcomes.first(where: { $0.label == text }) else {
            let known = outcomes.map(\.label).joined(separator: ", ")
            throw StepFailure("\"\(text)\" is no outcome. A cell can be \(known).")
        }
        return outcome
    }
}

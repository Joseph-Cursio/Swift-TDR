import Foundation
import Gherkin
import TDReviewCore

/// A pull request judged by its own files and the results its tests gave, and what TD-Review writes about it (RP-1 to
/// RP-5). ``PullRequestJudge`` judges it.
struct ReviewWorld: JudgedRun {
    /// The parts of what TD-Review writes that a step can name.
    enum Part: String, CaseIterable {
        case headline, report, comment
        case json = "JSON"
        case timing
    }

    private var report: MatrixReport?
    /// Every test with its change class, as `td-review classify` lists it.
    private(set) var classes: [ClassifiedRow] = []
    /// ``PullRequestRepository/shown(_:)`` of the repository that was judged, which is gone by then.
    private var shown: (String) -> String = \.self

    var isJudged: Bool { report != nil }
    var linkage: LinkageReport? { report?.linkage }

    /// `When the pull request is judged`.
    mutating func judge(_ files: PullRequestFiles, results: GivenResults, config: ConfigWorld, run: RunWorld) throws {
        try expect(files.checkout.isEmpty, "Only commits are judged: run the command to show what the checkout has.")
        let options = try config.requireOptionsAlone()
        let tier = try run.requireTierAlone()
        try PullRequestRepository.with(files) { repository in
            let judge = PullRequestJudge(
                repository: repository, results: results, options: options, tier: tier, buildFailed: run.buildFailed
            )
            (report, classes) = try judge.judge()
            shown = repository.shown
        }
    }

    func requireReport() throws -> FindingsReport {
        guard let findings = try requireMatrix().findings else { throw StepFailure("Nothing was judged.") }
        return findings
    }

    func requireVerdicts() throws -> [(test: TestKey, verdict: RowVerdict)] {
        try requireMatrix().rows.compactMap { row in row.verdict.map { (row.key, $0) } }
    }

    func requireHeadline() throws -> [String] {
        HeadlineRenderer.lines(try requireReport(), baseBroken: try requireMatrix().headline.baseBroken)
    }

    /// The lines below `WHERE TO LOOK` in the terminal's report (WL-4).
    func whereToLook() throws -> [String] {
        Array(HunkViewRenderer.lines(try requireMatrix(), all: false).dropFirst())
    }

    /// The text of `part`, but the timing, which ``TimingWorld`` writes.
    func text(of part: Part) throws -> String {
        let judged = try requireMatrix()
        return switch part {
        case .headline: shown(try requireHeadline().joined(separator: "\n") + "\n")
        case .report: shown(MatrixRenderer.text(judged, all: false))
        case .comment: shown(MarkdownComment.render(judged))
        case .json: shown(String(bytes: try MatrixRenderer.json(judged), encoding: .utf8) ?? "")
        case .timing: throw StepFailure("No time was written down: \"When the time is written down\" does that.")
        }
    }

    /// The terminal's report with `--all`, which lists every test and leaves none out.
    func fullReport() throws -> String {
        shown(MatrixRenderer.text(try requireMatrix(), all: true))
    }

    private func requireMatrix() throws -> MatrixReport {
        guard let report else { throw StepFailure("Nothing was judged yet: a When step comes before this.") }
        return report
    }
}
